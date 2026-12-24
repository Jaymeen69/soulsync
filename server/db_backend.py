"""
SoulSync Persistent PostgreSQL Backend (Supabase / Neon / Render Postgres).
Provides transactional load_db(), save_db(), relational mirror tables, and health checks.
Fails closed in production if DATABASE_URL is missing or unreachable (never silently falls back to ephemeral JSON).
"""

import copy
import json
import os
import threading
import time
from contextlib import contextmanager
from datetime import datetime, timezone

try:
    import psycopg2
    import psycopg2.extras
    import psycopg2.pool
    HAS_PSYCOPG2 = True
except ImportError:
    HAS_PSYCOPG2 = False


class DatabaseUnavailableError(RuntimeError):
    """Raised when the production PostgreSQL database is unconfigured or unreachable."""


DB_LOCK = threading.RLock()
_POOL_LOCK = threading.Lock()
_POOL = None
_SCHEMA_READY = False
_PG_CACHE_DATA = None
_PG_CACHE_TS = 0.0
_PG_CACHE_TTL_SECONDS = 2.0
_DB_METRICS = {
    "health_calls": 0,
    "health_last_ms": 0.0,
    "load_calls": 0,
    "load_cache_hits": 0,
    "load_last_ms": 0.0,
    "save_calls": 0,
    "save_last_ms": 0.0,
}


def get_diagnostics():
    pool_info = {"enabled": is_postgres_enabled(), "in_use": 0, "idle": 0, "max": 10}
    if _POOL is not None:
        try:
            pool_info["in_use"] = len(getattr(_POOL, "_used", {}))
            pool_info["idle"] = len(getattr(_POOL, "_pool", []))
            pool_info["max"] = getattr(_POOL, "maxconn", 10)
        except Exception:
            pass
    return {**pool_info, **_DB_METRICS}


def get_database_url():
    return (os.environ.get("DATABASE_URL") or os.environ.get("SUPABASE_DB_URL") or "").strip()


def is_postgres_enabled():
    return bool(get_database_url())


def is_production_runtime():
    return bool(os.environ.get("RENDER") or os.environ.get("SOULSYNC_PROD"))


def _get_dsn():
    if not HAS_PSYCOPG2:
        raise DatabaseUnavailableError("psycopg2-binary is not installed on the server.")
    url = get_database_url()
    if not url:
        raise DatabaseUnavailableError("DATABASE_URL is not configured.")
    if "sslmode=" not in url and "localhost" not in url and "127.0.0.1" not in url:
        sep = "&" if "?" in url else "?"
        url = f"{url}{sep}sslmode=require"
    return url


def _get_pool():
    global _POOL
    with _POOL_LOCK:
        if _POOL is None:
            _POOL = psycopg2.pool.ThreadedConnectionPool(
                minconn=1,
                maxconn=10,
                dsn=_get_dsn(),
                connect_timeout=4,
                options="-c statement_timeout=4000",
            )
        return _POOL


@contextmanager
def _pooled_conn():
    """Borrow a pooled PostgreSQL connection, evicting stale connections on failure."""
    pool = _get_pool()
    conn = pool.getconn()
    try:
        if conn.closed:
            pool.putconn(conn, close=True)
            conn = pool.getconn()
        yield conn
    except Exception:
        try:
            if not conn.closed:
                conn.rollback()
        except Exception:
            pass
        pool.putconn(conn, close=True)
        raise
    else:
        pool.putconn(conn)


def _connect():
    return psycopg2.connect(_get_dsn(), connect_timeout=4, options="-c statement_timeout=4000")


def init_postgres_schema():
    """Idempotently create SoulSync PostgreSQL tables, constraints, and indexes once per process."""
    global _SCHEMA_READY
    if _SCHEMA_READY:
        return
    with _pooled_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                CREATE TABLE IF NOT EXISTS soulsync_collections (
                    collection_key TEXT PRIMARY KEY,
                    payload JSONB NOT NULL,
                    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );

                CREATE TABLE IF NOT EXISTS soulsync_users (
                    id TEXT PRIMARY KEY,
                    email TEXT UNIQUE NOT NULL,
                    name TEXT NOT NULL,
                    couple_id TEXT,
                    is_verified BOOLEAN NOT NULL DEFAULT FALSE,
                    is_active BOOLEAN NOT NULL DEFAULT TRUE,
                    password_hash TEXT,
                    invite_code TEXT,
                    social_provider TEXT,
                    social_account TEXT,
                    created_at TEXT,
                    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE INDEX IF NOT EXISTS idx_soulsync_users_couple ON soulsync_users(couple_id);

                CREATE TABLE IF NOT EXISTS soulsync_couples (
                    id TEXT PRIMARY KEY,
                    code TEXT,
                    p1_id TEXT,
                    p2_id TEXT,
                    status TEXT,
                    created_at TEXT,
                    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
                CREATE INDEX IF NOT EXISTS idx_soulsync_couples_code ON soulsync_couples(code);

                CREATE TABLE IF NOT EXISTS soulsync_admins (
                    id TEXT PRIMARY KEY,
                    email TEXT UNIQUE NOT NULL,
                    role TEXT NOT NULL,
                    is_active BOOLEAN NOT NULL DEFAULT TRUE,
                    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                );
            """)
        conn.commit()
    _SCHEMA_READY = True


def check_db_health():
    """Verify live PostgreSQL connectivity via SELECT 1."""
    ok, mode, _ = check_db_health_fast()
    return ok, mode


def check_db_health_fast():
    """Verify live PostgreSQL connectivity & user count in one pooled roundtrip (<50ms)."""
    if not is_postgres_enabled():
        if is_production_runtime():
            return False, "postgresql_unconfigured", 0
        return True, "local_json", 0
    for attempt in range(2):
        t0 = time.monotonic()
        try:
            with _pooled_conn() as conn:
                with conn.cursor() as cur:
                    cur.execute("SELECT 1;")
                    cur.fetchone()
                    users_count = 0
                    try:
                        cur.execute("SELECT COUNT(*) FROM soulsync_users;")
                        users_count = int(cur.fetchone()[0])
                    except Exception:
                        conn.rollback()
                _DB_METRICS["health_calls"] += 1
                _DB_METRICS["health_last_ms"] = round((time.monotonic() - t0) * 1000, 2)
                return True, "postgresql_connected", users_count
        except Exception:
            if attempt == 0:
                continue
            return False, "postgresql_unavailable", 0
    return False, "postgresql_unavailable", 0


def load_pg_db(ensure_fn, fallback_seed_file=None, force_fresh=False):
    """Load all collections from PostgreSQL with short-TTL write-through cache."""
    global _PG_CACHE_DATA, _PG_CACHE_TS
    with DB_LOCK:
        now = time.monotonic()
        if (
            not force_fresh
            and _PG_CACHE_DATA is not None
            and (now - _PG_CACHE_TS) < _PG_CACHE_TTL_SECONDS
        ):
            _DB_METRICS["load_cache_hits"] += 1
            return copy.deepcopy(_PG_CACHE_DATA)
        t0 = time.monotonic()
        try:
            init_postgres_schema()
            rows = None
            for attempt in range(2):
                try:
                    with _pooled_conn() as conn:
                        with conn.cursor() as cur:
                            cur.execute("SELECT collection_key, payload FROM soulsync_collections;")
                            rows = cur.fetchall()
                    break
                except Exception:
                    if attempt == 0:
                        continue
                    raise
            if not rows and fallback_seed_file and os.path.exists(fallback_seed_file):
                with open(fallback_seed_file, "r", encoding="utf-8") as f:
                    seed_data = json.load(f)
                ensure_fn(seed_data)
                save_pg_db(seed_data)
                return seed_data
            db = {}
            for key, payload in rows:
                db[key] = payload
            ensure_fn(db)
            _PG_CACHE_DATA = copy.deepcopy(db)
            _PG_CACHE_TS = time.monotonic()
            _DB_METRICS["load_calls"] += 1
            _DB_METRICS["load_last_ms"] = round((time.monotonic() - t0) * 1000, 2)
            return db
        except DatabaseUnavailableError:
            raise
        except Exception as err:
            raise DatabaseUnavailableError(f"PostgreSQL read error: {str(err)[:120]}") from err


def save_pg_db(db):
    """Atomically persist all collections and relational mirror tables inside one fast batch transaction."""
    global _PG_CACHE_DATA, _PG_CACHE_TS
    with DB_LOCK:
        t0 = time.monotonic()
        try:
            with _pooled_conn() as conn:
                with conn.cursor() as cur:
                    col_rows = [
                        (key, json.dumps(val, ensure_ascii=False))
                        for key, val in db.items()
                    ]
                    if col_rows:
                        psycopg2.extras.execute_values(
                            cur,
                            """
                            INSERT INTO soulsync_collections (collection_key, payload, updated_at)
                            VALUES %s
                            ON CONFLICT (collection_key)
                            DO UPDATE SET payload = EXCLUDED.payload, updated_at = NOW();
                            """,
                            col_rows,
                            template="(%s, %s::jsonb, NOW())",
                        )

                    user_rows = []
                    for u in db.get("users", []):
                        uid = str(u.get("id") or "")
                        email = str(u.get("email") or "").strip().lower()
                        if uid and email:
                            user_rows.append((
                                uid,
                                email,
                                str(u.get("name") or "Partner"),
                                u.get("couple_id"),
                                bool(u.get("is_verified", False)),
                                bool(u.get("is_active", True)),
                                u.get("password_hash"),
                                u.get("invite_code"),
                                u.get("social_provider"),
                                u.get("social_account"),
                                u.get("created_at") or datetime.now(timezone.utc).isoformat(),
                            ))
                    if user_rows:
                        psycopg2.extras.execute_values(
                            cur,
                            """
                            INSERT INTO soulsync_users
                                (id, email, name, couple_id, is_verified, is_active, password_hash, invite_code, social_provider, social_account, created_at, updated_at)
                            VALUES %s
                            ON CONFLICT (id) DO UPDATE SET
                                email = EXCLUDED.email,
                                name = EXCLUDED.name,
                                couple_id = EXCLUDED.couple_id,
                                is_verified = EXCLUDED.is_verified,
                                is_active = EXCLUDED.is_active,
                                password_hash = EXCLUDED.password_hash,
                                invite_code = EXCLUDED.invite_code,
                                social_provider = EXCLUDED.social_provider,
                                social_account = EXCLUDED.social_account,
                                updated_at = NOW();
                            """,
                            user_rows,
                            template="(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, NOW())",
                        )
                    active_ids = [r[0] for r in user_rows]
                    if active_ids:
                        cur.execute("DELETE FROM soulsync_users WHERE NOT (id = ANY(%s));", (active_ids,))
                    else:
                        cur.execute("DELETE FROM soulsync_users;")

                    couple_rows = [
                        (
                            str(c.get("id")),
                            c.get("code"),
                            c.get("p1_id"),
                            c.get("p2_id"),
                            c.get("status"),
                            c.get("created_at") or datetime.now(timezone.utc).isoformat(),
                        )
                        for c in db.get("couples", [])
                        if c.get("id")
                    ]
                    if couple_rows:
                        psycopg2.extras.execute_values(
                            cur,
                            """
                            INSERT INTO soulsync_couples (id, code, p1_id, p2_id, status, created_at, updated_at)
                            VALUES %s
                            ON CONFLICT (id) DO UPDATE SET
                                code = EXCLUDED.code,
                                p1_id = EXCLUDED.p1_id,
                                p2_id = EXCLUDED.p2_id,
                                status = EXCLUDED.status,
                                updated_at = NOW();
                            """,
                            couple_rows,
                            template="(%s, %s, %s, %s, %s, %s, NOW())",
                        )

                    admin_rows = [
                        (
                            str(a.get("id")),
                            str(a.get("email") or "").strip().lower(),
                            str(a.get("role") or "Admin"),
                            bool(a.get("is_active", True)),
                        )
                        for a in db.get("admins", [])
                        if a.get("id") and a.get("email")
                    ]
                    if admin_rows:
                        psycopg2.extras.execute_values(
                            cur,
                            """
                            INSERT INTO soulsync_admins (id, email, role, is_active, updated_at)
                            VALUES %s
                            ON CONFLICT (id) DO UPDATE SET
                                email = EXCLUDED.email,
                                role = EXCLUDED.role,
                                is_active = EXCLUDED.is_active,
                                updated_at = NOW();
                            """,
                            admin_rows,
                            template="(%s, %s, %s, %s, NOW())",
                        )
                conn.commit()
            _PG_CACHE_DATA = copy.deepcopy(db)
            _PG_CACHE_TS = time.monotonic()
            _DB_METRICS["save_calls"] += 1
            _DB_METRICS["save_last_ms"] = round((time.monotonic() - t0) * 1000, 2)
        except DatabaseUnavailableError:
            raise
        except Exception as err:
            raise DatabaseUnavailableError(f"PostgreSQL write error: {str(err)[:120]}") from err
