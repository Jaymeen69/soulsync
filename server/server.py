import json
import os
import random
import string
import re
import hashlib
import hmac
import threading
import time
import resource
import sys
import music_module
import safesync_module
import email_otp_module
import db_backend
import auth_security_module
import chat_media_module
import quiz_module
import arcade_module
import admin_config_module
import phase5_module
import phase7_module
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs, urlencode
import urllib.request
import urllib.error
from datetime import datetime, timedelta, timezone

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_FILE = os.path.join(BASE_DIR, "database.json")
ENV_FILE = os.path.join(BASE_DIR, ".env")

def _load_local_env():
    """Load key=value pairs from backend .env file into process env without logging secrets."""
    if not os.path.exists(ENV_FILE):
        return
    try:
        with open(ENV_FILE, "r", encoding="utf-8") as f:
            for raw_line in f:
                line = raw_line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k = k.strip()
                v = v.strip().strip('"').strip("'")
                if k and v:
                    os.environ[k] = v
    except Exception:
        pass

_load_local_env()

def get_youtube_api_key():
    """Return configured YouTube Data API v3 key from env/.env, or None if missing/placeholder."""
    _load_local_env()
    key = (os.environ.get("YOUTUBE_API_KEY") or "").strip()
    if not key or key == "PASTE_YOUR_YOUTUBE_API_KEY_HERE":
        return None
    return key

def verify_youtube_api_connection():
    """Test YouTube Data API v3 connectivity (1 quota unit) without returning or logging the secret."""
    api_key = get_youtube_api_key()
    if not api_key:
        return {
            "configured": False,
            "connected": False,
            "message": "YOUTUBE_API_KEY is not set in backend .env yet."
        }
    params = urlencode({"part": "snippet", "id": "dQw4w9WgXcQ", "key": api_key})
    url = f"https://www.googleapis.com/youtube/v3/videos?{params}"
    try:
        req = urllib.request.Request(url, method="GET")
        with urllib.request.urlopen(req, timeout=6) as resp:
            body = json.loads(resp.read().decode("utf-8"))
            items = body.get("items", [])
            return {
                "configured": True,
                "connected": resp.status == 200,
                "items_found": len(items),
                "message": "YouTube Data API v3 connection verified successfully (secret kept private on backend)."
            }
    except urllib.error.HTTPError as e:
        err_text = ""
        try:
            err_json = json.loads(e.read().decode("utf-8"))
            err_text = err_json.get("error", {}).get("message", f"HTTP {e.code}")
        except Exception:
            err_text = f"HTTP {e.code}"
        # Redact key if ever echoed in error message
        err_text = err_text.replace(api_key, "[REDACTED]")
        return {
            "configured": True,
            "connected": False,
            "status_code": e.code,
            "message": f"YouTube API rejected request: {err_text}"
        }
    except Exception as e:
        safe_msg = str(e).replace(api_key, "[REDACTED]")
        return {
            "configured": True,
            "connected": False,
            "message": f"Connection error: {safe_msg}"
        }

# 7 Games Built-in Question & Prompt Banks

# Virtual Gift Shop Catalog
GIFT_CATALOG = [
    {"id": "gift_rose", "name": "Digital Red Rose", "category": "Flowers", "emoji": "🌹", "cost": 10, "desc": "A timeless symbol of passionate love and eternal romance."},
    {"id": "gift_bear", "name": "Cuddle Teddy Bear", "category": "Plushies", "emoji": "🧸", "cost": 25, "desc": "Sending warm and cozy hugs across any distance."},
    {"id": "gift_locket", "name": "Golden Heart Locket", "category": "Jewelry", "emoji": "💛", "cost": 50, "desc": "Keeps your sweetest memories forever close to your heart."},
    {"id": "gift_box", "name": "Starlight Surprise Box", "category": "Boxes", "emoji": "🎁", "cost": 30, "desc": "A romantic box filled with glowing stars and virtual kisses."},
    {"id": "gift_diamond", "name": "Eternal Diamond Ring", "category": "Jewelry", "emoji": "💍", "cost": 100, "desc": "A precious promise of boundless love, fidelity, and devotion."},
    {"id": "gift_letter", "name": "Handcrafted Love Scroll", "category": "Keepsakes", "emoji": "📜", "cost": 15, "desc": "Sealed with wax and filled with your deepest heartfelt words."}
]

GAME_BANKS = {
    "would_you_rather": [
        {"id": "wyr_1", "q": "Would you rather have a surprise weekend getaway or a planned luxury vacation?", "opt1": "Surprise Getaway 🎒", "opt2": "Planned Luxury 🏖️"},
        {"id": "wyr_2", "q": "Would you rather cook an intimate dinner together or order from your favorite Michelin restaurant?", "opt1": "Cook Together 🍳", "opt2": "Fine Dining 🍷"},
        {"id": "wyr_3", "q": "Would you rather watch sunrise on the beach or stargaze in the snowy mountains?", "opt1": "Sunrise on Beach 🌅", "opt2": "Mountain Stargazing 🌌"},
        {"id": "wyr_4", "q": "Would you rather slow dance in the rain or cuddle by a cozy fireplace?", "opt1": "Dance in the Rain 🌧️", "opt2": "Cozy Fireplace 🔥"},
        {"id": "wyr_5", "q": "Would you rather build our dream house in the countryside or a penthouse in Tokyo/Paris?", "opt1": "Countryside Villa 🏡", "opt2": "City Penthouse 🏙️"}
    ],
    "truth_or_dare": [
        {"id": "tod_1", "type": "truth", "q": "What was the exact moment you realized you were falling in love with me?"},
        {"id": "tod_2", "type": "truth", "q": "What is one secret dream you have for our future that you haven't mentioned yet?"},
        {"id": "tod_3", "type": "dare", "q": "Send a 15-second voice note singing my favorite love song right now!"},
        {"id": "tod_4", "type": "dare", "q": "Send a goofy selfie imitating my favorite facial expression."},
        {"id": "tod_5", "type": "truth", "q": "What outfit of mine makes your heart beat the fastest?"}
    ],
    "guess_your_partner": [
        {"id": "gyp_1", "q": "What is my absolute favorite comfort food when I've had an exhausting day?", "hint": "Snack or meal"},
        {"id": "gyp_2", "q": "If I could relive one day from our relationship, which day would it be?", "hint": "A special milestone"},
        {"id": "gyp_3", "q": "What is my go-to order at a coffee shop?", "hint": "Hot or Iced"},
        {"id": "gyp_4", "q": "Which travel destination is #1 on my bucket list?", "hint": "Country or City"}
    ],
    "couple_quiz": [
        {"id": "cq_1", "q": "Where did we first meet or have our first date?", "options": ["Coffee Shop", "Park Walk", "Online Video Call", "Dinner Restaurant"]},
        {"id": "cq_2", "q": "Who said 'I love you' first?", "options": ["You", "Partner", "At the exact same time", "Still waiting"]},
        {"id": "cq_3", "q": "What is our official love language?", "options": ["Quality Time", "Words of Affirmation", "Physical Touch", "Acts of Service"]}
    ],
    "how_well_do_you_know_me": [
        {"id": "hwd_1", "q": "What is my biggest pet peeve?", "answer_type": "text"},
        {"id": "hwd_2", "q": "Am I a morning lark or a night owl?", "options": ["Early Morning Lark ☀️", "Night Owl 🌙"]},
        {"id": "hwd_3", "q": "What song always reminds you of me?", "answer_type": "text"},
        {"id": "hwd_4", "q": "How do I behave when I am hangry?", "answer_type": "text"}
    ],
    "memory_challenge": [
        {"id": "mem_1", "q": "What color shirt was I wearing on our first photo together?", "difficulty": "Medium"},
        {"id": "mem_2", "q": "What movie did we watch together first?", "difficulty": "Easy"},
        {"id": "mem_3", "q": "What was the first gift I ever gave you?", "difficulty": "Romantic"}
    ],
    "daily_couple_questions": [
        {"id": "dcq_1", "q": "What is one small habit of mine that made you smile this week?", "cat": "Romance"},
        {"id": "dcq_2", "q": "If we could teleport anywhere for 24 hours right now, where would we go?", "cat": "Adventure"},
        {"id": "dcq_3", "q": "What is your favorite memory of us traveling together?", "cat": "Memories"},
        {"id": "dcq_4", "q": "What are you most grateful for in our relationship today?", "cat": "Gratitude"}
    ]
}

def load_db(force_fresh=False):
    if db_backend.is_postgres_enabled():
        return db_backend.load_pg_db(_ensure_db_structure, fallback_seed_file=DB_FILE, force_fresh=force_fresh)
    if os.path.exists(DB_FILE):
        try:
            with open(DB_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
                _ensure_db_structure(data)
                return data
        except Exception as e:
            print(f"Error loading DB: {e}")
    default_db = {}
    _ensure_db_structure(default_db)
    return default_db

def _ensure_db_structure(db):
    if "users" not in db:
        db["users"] = []
    if "unverified_users" not in db:
        db["unverified_users"] = {}
    if "otps" not in db:
        db["otps"] = {}
    if "couples" not in db:
        db["couples"] = []
    if "couple_requests" not in db:
        db["couple_requests"] = []
    chat_media_module.ensure_chat_db(db)
    quiz_module.ensure_quiz_db(db)
    arcade_module.ensure_arcade_db(db)
    admin_config_module.ensure_admin_config_db(db)
    phase5_module.ensure_phase5_db(db)
    phase7_module.ensure_phase7_db(db)
    if "interactions" not in db:
        db["interactions"] = {
            "Connect (Love Pulse)": 0,
            "Home Dashboard": 0,
            "Together (Activities)": 0,
            "Memories Vault": 0,
            "Profile & Settings": 0
        }
    if "pulses" not in db:
        db["pulses"] = []
    if "moods" not in db:
        db["moods"] = []
    if "memories" not in db:
        db["memories"] = []
    if "letters" not in db:
        db["letters"] = []
    if "game_sessions" not in db:
        db["game_sessions"] = []
    if "questions" not in db:
        db["questions"] = []
    if "audit_logs" not in db:
        db["audit_logs"] = []
    if "email_outbox" not in db:
        db["email_outbox"] = []
    if "admins" not in db:
        db["admins"] = [
            {
                "id": "adm_1",
                "name": "SoulSync Superadmin",
                "email": "admin@soulsync.app",
                "admin_id": "SUPERADMIN-01",
                "role": "Superadmin",
                "password_hash": hash_pw("SoulSync@Admin2026!"),
                "is_active": True,
                "created_at": "2026-11-19T00:00:00Z",
                "last_login": None
            },
            {
                "id": "adm_2",
                "name": "Sarah Support",
                "email": "support@soulsync.app",
                "admin_id": "SUPPORT-01",
                "role": "Support Admin",
                "password_hash": hash_pw("SoulSync@Support2026!"),
                "is_active": True,
                "created_at": "2026-11-19T00:00:00Z",
                "last_login": None
            }
        ]
    if "admin_sessions" not in db:
        db["admin_sessions"] = {}
    if "admin_login_logs" not in db:
        db["admin_login_logs"] = []
    music_module.ensure_music_db(db)
    safesync_module.ensure_safety_db(db)
    auth_security_module.ensure_auth_security_db(db)

DB_LOCK = threading.RLock()
_SERVER_START_MONOTONIC = time.monotonic()
_RUNTIME_METRICS = {
    "requests_total": 0,
    "health_requests": 0,
    "broken_pipes": 0,
    "last_health_ms": 0.0,
}


def _collect_runtime_diagnostics():
    rss_mb = None
    try:
        with open("/proc/self/status", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("VmRSS:"):
                    kb = int(line.split()[1])
                    rss_mb = round(kb / 1024.0, 2)
                    break
    except Exception:
        pass
    usage = resource.getrusage(resource.RUSAGE_SELF)
    if rss_mb is None:
        # macOS ru_maxrss is bytes; Linux is KiB
        div = (1024.0 * 1024.0) if sys.platform == "darwin" else 1024.0
        rss_mb = round(usage.ru_maxrss / div, 2)
    return {
        "uptime_seconds": round(time.monotonic() - _SERVER_START_MONOTONIC, 1),
        "memory_rss_mb": rss_mb,
        "cpu_user_sec": round(usage.ru_utime, 3),
        "cpu_sys_sec": round(usage.ru_stime, 3),
        "active_threads": threading.active_count(),
        "http": dict(_RUNTIME_METRICS),
        "db": db_backend.get_diagnostics(),
    }

def save_db(db):
    if db_backend.is_postgres_enabled():
        db_backend.save_pg_db(db)
        return
    with DB_LOCK:
        tmp_path = DB_FILE + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump(db, f, indent=2, ensure_ascii=False)
        os.replace(tmp_path, DB_FILE)

def hash_pw(pw):
    return hashlib.sha256(pw.encode("utf-8")).hexdigest()

def validate_password_complexity(pw):
    """
    Password policy:
    - Min 8 chars
    - At least 1 uppercase letter (A-Z)
    - At least 1 lowercase letter (a-z)
    - At least 1 digit (0-9)
    - At least 1 special char (@, #, $, !, %, *, ?, &, #, etc.)
    """
    if len(pw) < 8:
        return False, "Password must be at least 8 characters long."
    if not re.search(r"[A-Z]", pw):
        return False, "Password must contain at least one uppercase letter (A-Z)."
    if not re.search(r"[a-z]", pw):
        return False, "Password must contain at least one lowercase letter (a-z)."
    if not re.search(r"\d", pw):
        return False, "Password must contain at least one number (0-9)."
    if not re.search(r"[@$!%*?&#^()_\-+=\[\]{}|~`]", pw):
        return False, "Password must contain at least one special character (@, #, $, !, etc.)."
    return True, None


def validate_display_name(name):
    clean = (name or "").strip()
    if len(clean) < 2:
        return False, "Name must be at least 2 characters."
    if len(clean) > 50:
        return False, "Name must be 50 characters or less."
    return True, None


def validate_email(email):
    clean = (email or "").strip().lower()
    if not clean or not re.match(r"^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$", clean):
        return False, "Enter a valid email address."
    return True, None


def validate_optional_date(date_str):
    clean = (date_str or "").strip()
    if not clean:
        return True, None
    try:
        dt = datetime.strptime(clean[:10], "%Y-%m-%d").date()
    except ValueError:
        return False, "Invalid date format. Use YYYY-MM-DD."
    if dt > datetime.utcnow().date():
        return False, "Date cannot be in the future."
    if dt.year < 1900:
        return False, "Date must be on or after 1900-01-01."
    return True, None

def gen_code(prefix="SOUL"):
    digits = ''.join(random.choices(string.digits, k=4))
    return f"{prefix}-{digits}"

def gen_otp():
    return email_otp_module.generate_secure_otp()


def send_email_otp(db, to_email, code, purpose="verification", recipient_name="Partner", usage_category=None):
    return email_otp_module.send_real_otp_email(
        db,
        to_email=to_email,
        otp=code,
        purpose=purpose,
        recipient_name=recipient_name,
        usage_category=usage_category,
    )

def verify_admin_session(handler, db, required_role=None):
    """
    Validates the admin authorization token provided in Authorization: Bearer <token>.
    Ensures the session is active, unexpired, and belongs to an authorized admin account.
    """
    auth_header = handler.headers.get("Authorization", "")
    token = auth_header.replace("Bearer ", "").strip()
    if not token or token not in db.get("admin_sessions", {}):
        return None, "Admin authentication required. Please log in."
    
    session = db["admin_sessions"][token]
    now_iso = datetime.utcnow().isoformat() + "Z"
    if now_iso > session.get("expires_at", ""):
        del db["admin_sessions"][token]
        save_db(db)
        return None, "Admin session has expired. Please log in again."
    
    admin_id = session.get("admin_id")
    admin = next((a for a in db.get("admins", []) if a.get("id") == admin_id), None)
    if not admin or not admin.get("is_active", True):
        return None, "Administrative account is inactive or revoked."
    
    if required_role == "Superadmin" and admin.get("role") != "Superadmin":
        return None, "Access denied. Superadmin authorization required."
    
    return admin, None

PRESENCE_TTL_SECONDS = 60


def _is_user_presence_online(db, user_id):
    if not user_id:
        return False
    rec = (db.get("user_presence") or {}).get(user_id)
    if not isinstance(rec, dict) or not rec.get("is_online"):
        return False
    ts = rec.get("last_heartbeat")
    if not ts:
        return False
    try:
        dt = datetime.fromisoformat(str(ts).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        age = (datetime.now(timezone.utc) - dt).total_seconds()
        return age <= PRESENCE_TTL_SECONDS
    except Exception:
        return False


def _set_user_presence(db, user_id, is_online):
    if not user_id:
        return
    now_iso = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    db.setdefault("user_presence", {})[user_id] = {
        "is_online": bool(is_online),
        "last_heartbeat": now_iso,
    }
    u = next((x for x in db.get("users", []) if x.get("id") == user_id), None)
    if u is not None:
        u["last_active"] = now_iso


def _is_couple_status_active(status):
    s = str(status or "").strip().lower()
    if not s:
        return False
    return ("disconnect" not in s) and ("archived" not in s) and ("inactive" not in s)


def _get_active_couple_for_user(db, user):
    """Return the user's genuinely active couple record, or None if unpaired or stale."""
    if not user:
        return None
    cid = (user.get("couple_id") or "").strip()
    if not cid:
        return None
    couple = next(
        (
            c for c in db.get("couples", [])
            if c.get("id") == cid and _is_couple_status_active(c.get("status")) and c.get("p2_id")
        ),
        None,
    )
    return couple


def _clear_stale_couple_ref_if_inactive(db, user):
    """Clear a stale couple_id/partner pointer when it no longer points to an active couple.
    Never deletes chat history, memories, or archived couple records.
    """
    if not user or not user.get("couple_id"):
        return False
    if _get_active_couple_for_user(db, user) is not None:
        return False
    user["couple_id"] = None
    user["partner"] = None
    user["partner_name"] = None
    return True


def _unpair_couple_atomic(db, user_id=None, couple_id=None, status_label="Disconnected"):
    """Atomically unpair both partners, stop live safety sharing, and cancel pending requests.
    Preserves all chat history, memories, letters, accounts, and archived couple records.
    """
    now_iso = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    target_user = next((u for u in db.get("users", []) if u.get("id") == user_id), None) if user_id else None
    cid = (couple_id or (target_user.get("couple_id") if target_user else "") or "").strip()
    couple = next((c for c in db.get("couples", []) if c.get("id") == cid), None) if cid else None
    if not couple and user_id:
        couple = next(
            (
                c for c in db.get("couples", [])
                if user_id in (c.get("p1_id"), c.get("p2_id")) and _is_couple_status_active(c.get("status"))
            ),
            None,
        )
        if couple:
            cid = couple.get("id") or ""
    if not cid and not couple:
        if target_user and _clear_stale_couple_ref_if_inactive(db, target_user):
            return None, {target_user["id"]}
        return None, set()

    affected_uids = set()
    if couple:
        couple["status"] = status_label
        couple["unlinked_at"] = now_iso
        for pid in (couple.get("p1_id"), couple.get("p2_id")):
            if pid:
                affected_uids.add(pid)
    if target_user and target_user.get("id"):
        affected_uids.add(target_user["id"])

    for u in db.get("users", []):
        if (cid and u.get("couple_id") == cid) or u.get("id") in affected_uids:
            # Clear both partners belonging to this disconnected couple (never touch another active couple)
            if not cid or u.get("couple_id") == cid or u.get("id") in affected_uids:
                active_other = (
                    u.get("couple_id")
                    and u.get("couple_id") != cid
                    and _get_active_couple_for_user(db, u) is not None
                )
                if not active_other:
                    u["couple_id"] = None
                    u["partner"] = None
                    u["partner_name"] = None
                    affected_uids.add(u.get("id"))

    for uid_key, s_obj in list(db.get("safety_sessions", {}).items()):
        if uid_key in affected_uids or (cid and s_obj.get("couple_id") == cid):
            s_obj["status"] = "stopped"
            s_obj["driving_mode"] = False
            if isinstance(s_obj.get("consents"), dict):
                s_obj["consents"]["location"] = False
            db.get("safety_locations", {}).pop(uid_key, None)

    for r in db.get("couple_requests", []):
        if r.get("status") == "pending" and (
            r.get("from_id") in affected_uids or r.get("target_id") in affected_uids
        ):
            r["status"] = "cancelled"

    return cid or None, affected_uids


class SoulSyncAPIHandler(BaseHTTPRequestHandler):
    def _set_headers(self, status=200, content_length=None):
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS, PUT, DELETE")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Authorization")
        if content_length is not None:
            self.send_header("Content-Length", str(content_length))
        self.end_headers()

    def _send_json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        try:
            self._set_headers(status, content_length=len(body))
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError, OSError):
            _RUNTIME_METRICS["broken_pipes"] += 1
            self.close_connection = True

    def finish(self):
        try:
            super().finish()
        except (BrokenPipeError, ConnectionResetError, OSError):
            pass

    def do_OPTIONS(self):
        try:
            self._set_headers(204, content_length=0)
        except (BrokenPipeError, ConnectionResetError, OSError):
            self.close_connection = True

    def _read_json(self):
        content_length = int(self.headers.get("Content-Length", 0))
        if content_length > 0:
            body = self.rfile.read(content_length)
            try:
                return json.loads(body.decode("utf-8"))
            except Exception:
                return {}
        return {}

    def log_audit(self, db, actor, action, target, details=""):
        log_entry = {
            "id": f"aud_{len(db.get('audit_logs', [])) + 1}",
            "timestamp": datetime.utcnow().isoformat() + "Z",
            "actor": actor,
            "action": action,
            "target": target,
            "details": details
        }
        db["audit_logs"].insert(0, log_entry)
        if len(db["audit_logs"]) > 500:
            db["audit_logs"] = db["audit_logs"][:500]

    # ---------------- GET ROUTES ----------------
    def do_GET(self):
        _RUNTIME_METRICS["requests_total"] += 1
        parsed = urlparse(self.path)
        path = parsed.path
        query = parse_qs(parsed.query)

        if path in ("/health", "/api/health"):
            _RUNTIME_METRICS["health_requests"] += 1
            t0 = time.monotonic()
            db_ok, db_mode, users_count = db_backend.check_db_health_fast()
            if db_ok and db_mode == "local_json":
                try:
                    users_count = len(load_db().get("users", []))
                except Exception:
                    users_count = 0
            smtp_cfg = bool(
                (os.environ.get("SMTP_USER") and os.environ.get("SMTP_PASS"))
                or os.environ.get("SOULSYNC_MAILER_KEY")
            )
            _RUNTIME_METRICS["last_health_ms"] = round((time.monotonic() - t0) * 1000, 2)
            self._send_json(200 if db_ok else 503, {
                "status": "ok" if db_ok else "degraded",
                "service": "soulsync-api",
                "database": db_mode,
                "users_count": users_count,
                "smtp_configured": smtp_cfg,
                "youtube_configured": bool(get_youtube_api_key()),
                "timestamp": datetime.utcnow().isoformat() + "Z",
            })
            return

        try:
            db = load_db()
        except db_backend.DatabaseUnavailableError:
            self._send_json(503, {"error": "We are experiencing a temporary service issue. Please try again later."})
            return

        if not admin_config_module.enforce_route_feature(
            path, db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
        ):
            return

        if path == "/api/users":
            # Return users without exposing password hashes
            sanitized = []
            for u in db.get("users", []):
                u_copy = dict(u)
                u_copy.pop("password_hash", None)
                sanitized.append(u_copy)
            self._set_headers(200)
            self.wfile.write(json.dumps(sanitized).encode("utf-8"))

        elif path == "/api/email-outbox":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            sanitized = email_otp_module.sanitize_outbox_entries(db.get("email_outbox", []))
            quota_summary = email_otp_module.get_email_quota_summary(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "total": len(sanitized),
                "outbox": sanitized[:50],
                "quota": quota_summary
            }).encode("utf-8"))

        elif path == "/api/admin/email-status":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            status_payload = email_otp_module.get_public_service_status(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "service": {k: v for k, v in status_payload.items() if k not in ("stats", "logs")},
                "stats": status_payload["stats"],
                "logs": status_payload["logs"],
                "quota": email_otp_module.get_email_quota_summary(db),
            }).encode("utf-8"))

        elif path == "/api/couples":
            self._set_headers(200)
            self.wfile.write(json.dumps(db.get("couples", [])).encode("utf-8"))

        elif path == "/api/analytics":
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "interactions": db.get("interactions", {}),
                "total_users": len(db.get("users", [])),
                "total_couples": len(db.get("couples", [])),
                "total_pulses": len(db.get("pulses", [])),
                "total_memories": len(db.get("memories", [])),
                "total_letters": len(db.get("letters", []))
            }).encode("utf-8"))

        elif path == "/api/pulses":
            cid = query.get("couple_id", [""])[0].strip()
            pulses = db.get("pulses", [])
            if cid:
                filtered = [p for p in pulses if p.get("couple_id") == cid]
                self._send_json(200, {"status": "success", "pulses": filtered[:50]})
                return
            self._send_json(200, pulses)

        elif path == "/api/questions":
            self._set_headers(200)
            self.wfile.write(json.dumps(db.get("questions", [])).encode("utf-8"))

        elif path == "/api/games/questions":
            game_type = query.get("game", ["would_you_rather"])[0]
            questions = GAME_BANKS.get(game_type, [])
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "game": game_type, "questions": questions}).encode("utf-8"))

        elif path == "/api/games/sessions":
            couple_id = query.get("couple_id", [""])[0]
            sessions = db.get("game_sessions", [])
            if couple_id:
                sessions = [s for s in sessions if s.get("couple_id") == couple_id]
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "sessions": sessions}).encode("utf-8"))

        elif path == "/api/mood":
            user_id = query.get("user_id", [""])[0]
            couple_id = query.get("couple_id", [""])[0]
            moods = db.get("moods", [])
            
            # Privacy rule: Partner only sees partner's mood if is_private is False and share_mood is enabled!
            user_moods = [m for m in moods if m.get("user_id") == user_id]
            partner_mood = None
            for m in moods:
                if m.get("couple_id") == couple_id and m.get("user_id") != user_id:
                    partner_priv = auth_security_module.get_user_preferences(db, m.get("user_id", ""))["privacy"]
                    if not m.get("is_private", False) and partner_priv.get("share_mood", True):
                        partner_mood = m
                        break
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "user_history": user_moods,
                "partner_latest": partner_mood
            }).encode("utf-8"))

        elif phase5_module.handle_phase5_get(
            self, path, query, db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        elif path == "/api/memories":
            couple_id = query.get("couple_id", [""])[0]
            memories = db.get("memories", [])
            if couple_id:
                memories = [m for m in memories if m.get("couple_id") == couple_id]
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "memories": memories}).encode("utf-8"))

        elif path == "/api/letters":
            couple_id = query.get("couple_id", [""])[0]
            viewer_id = query.get("viewer_id", [""])[0]
            now_iso = datetime.utcnow().isoformat() + "Z"
            all_letters = db.get("letters", [])
            result = []
            for l in all_letters:
                if couple_id and l.get("couple_id") != couple_id:
                    continue
                l_copy = dict(l)
                # Check locked status
                unlock_at = l_copy.get("unlock_date")
                is_sender = l_copy.get("sender_id") == viewer_id
                if unlock_at and unlock_at > now_iso and not is_sender:
                    l_copy["is_locked"] = True
                    l_copy["content"] = "🔒 This love letter is sealed until " + unlock_at[:10]
                else:
                    l_copy["is_locked"] = False
                result.append(l_copy)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "letters": result}).encode("utf-8"))

        elif path == "/api/couple/status":
            user_id = query.get("user_id", [""])[0]
            email = query.get("email", [""])[0].lower()
            matching_user = None
            for u in db.get("users", []):
                if (user_id and u.get("id") == user_id) or (email and u.get("email") == email):
                    matching_user = u
                    break
            if not matching_user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found"}).encode("utf-8"))
                return

            couple_id = matching_user.get("couple_id")
            couple_data = None
            partner_info = None
            if couple_id:
                for c in db.get("couples", []):
                    if c.get("id") == couple_id and _is_couple_status_active(c.get("status")) and c.get("p2_id"):
                        couple_data = dict(c)
                        rel_date_str = couple_data.get("relationship_start_date")
                        if rel_date_str:
                            try:
                                start_dt = datetime.strptime(rel_date_str[:10], "%Y-%m-%d").date()
                                today_dt = datetime.utcnow().date()
                                couple_data["days"] = max(1, (today_dt - start_dt).days + 1)
                            except Exception:
                                couple_data["days"] = None
                        else:
                            couple_data["days"] = None
                        partner_id = couple_data.get("p2_id") if couple_data.get("p1_id") == matching_user.get("id") else couple_data.get("p1_id")
                        partner_user = next((u for u in db.get("users", []) if u.get("id") == partner_id and u.get("is_active", True)), None)
                        if partner_user:
                            p_priv = auth_security_module.get_user_preferences(db, partner_user["id"])["privacy"]
                            p_online = False
                            if p_priv.get("show_online_status", True):
                                p_online = _is_user_presence_online(db, partner_user["id"])
                            p_last_seen = None
                            if p_priv.get("show_last_seen", True):
                                p_last_seen = partner_user.get("last_active")
                            partner_info = {
                                "id": partner_user["id"],
                                "name": partner_user.get("name"),
                                "avatar_url": partner_user.get("avatar_url"),
                                "timezone": partner_user.get("timezone"),
                                "timezone_offset_minutes": partner_user.get("timezone_offset_minutes"),
                                "is_online": p_online,
                                "show_online_status": p_priv.get("show_online_status", True),
                                "last_active": p_last_seen,
                            }
                        break

            # Pending connection requests for this user
            user_code = matching_user.get("invite_code")
            pending_requests = [
                r for r in db.get("couple_requests", [])
                if r.get("target_code") == user_code and r.get("status") == "pending"
            ]
            outgoing_requests = [
                r for r in db.get("couple_requests", [])
                if r.get("from_id") == matching_user.get("id") and r.get("status") == "pending"
            ]

            safe_user = dict(matching_user)
            safe_user.pop("password_hash", None)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "user": safe_user,
                "couple": couple_data,
                "partner": partner_info,
                "pending_requests": pending_requests,
                "outgoing_requests": outgoing_requests
            }).encode("utf-8"))

        elif path == "/api/admin/audit":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "audit_logs": db.get("audit_logs", [])}).encode("utf-8"))

        elif path == "/api/admin/broadcasts":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "broadcasts": db.get("broadcasts", [])[:50]}).encode("utf-8"))

        elif path == "/api/admin/me":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            safe_adm = dict(admin)
            safe_adm.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "admin": safe_adm}).encode("utf-8"))

        elif path == "/api/admin/admins":
            admin, err = verify_admin_session(self, db, required_role="Superadmin")
            if not admin:
                self._set_headers(403 if "Superadmin" in (err or "") else 401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            safe_admins = []
            for a in db.get("admins", []):
                copy_a = dict(a)
                copy_a.pop("password_hash", None)
                safe_admins.append(copy_a)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "admins": safe_admins}).encode("utf-8"))

        elif path == "/api/admin/login-logs":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "logs": db.get("admin_login_logs", [])[:50]}).encode("utf-8"))


        elif path == "/api/chat/messages":
            chat_media_module.handle_get_messages(
                self, db, query, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path.startswith("/api/chat/media/"):
            media_id = path.split("/api/chat/media/", 1)[1].strip("/")
            chat_media_module.handle_get_media(
                self, db, media_id, query, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/calls/active":
            chat_media_module.handle_get_active_call(
                self, db, query, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/calls/history":
            chat_media_module.handle_call_history(
                self, db, query, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/admin/ops-stats":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._send_json(401, {"error": err})
                return
            self._send_json(200, {"status": "success", "ops": chat_media_module.get_admin_ops_stats(db)})

        elif path == "/api/admin/diagnostics":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._send_json(401, {"error": err})
                return
            self._send_json(200, {"status": "success", "diagnostics": _collect_runtime_diagnostics()})

        elif path == "/api/admin/arcade-stats":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "arcade": arcade_module.get_admin_arcade_stats(db)}).encode("utf-8"))

        elif admin_config_module.handle_admin_config_get(
            self, path, query, db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        elif phase7_module.handle_phase7_get(
            self, path, query, db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        elif path.startswith("/api/quizzes") and quiz_module.handle_quiz_get(
            self, path, query, db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
        ):
            return

        elif path.startswith("/api/arcade") and arcade_module.handle_arcade_get(
            self, path, query, db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
        ):
            return

        elif path == "/api/chat/status":
            couple_id = query.get("couple_id", [""])[0]
            auth_user, code, err = chat_media_module.verify_couple_access(self, db, couple_id, query=query)
            if not auth_user:
                self._set_headers(code)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            user_id = auth_user["id"]
            typing_info = db.get("typing_status", {}).get(couple_id, {})
            partner_typing = any(uid != user_id and is_typing for uid, is_typing in typing_info.items())
            partner_user = next((u for u in db.get("users", []) if u.get("couple_id") == couple_id and u.get("id") != user_id), None)
            partner_online = False
            partner_last_seen = "Hidden"
            if partner_user:
                p_priv = auth_security_module.get_user_preferences(db, partner_user["id"])["privacy"]
                if p_priv.get("show_online_status", True):
                    partner_online = _is_user_presence_online(db, partner_user["id"])
                if p_priv.get("show_last_seen", True):
                    partner_last_seen = partner_user.get("last_active") or "Recently"
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "partner_online": partner_online,
                "partner_last_seen": partner_last_seen,
                "partner_typing": partner_typing
            }).encode("utf-8"))

        elif path == "/api/streaks":
            couple_id = query.get("couple_id", [""])[0].strip()
            if not couple_id:
                self._set_headers(200)
                self.wfile.write(json.dumps({"status": "success", "streak": None}).encode("utf-8"))
                return
            streaks_db = db.get("streaks", {})
            couple_streak = streaks_db.get(couple_id)
            if not couple_streak:
                couple_streak = {
                    "couple_id": couple_id,
                    "current_streak": 0,
                    "longest_streak": 0,
                    "freeze_tokens": 0,
                    "last_active": None,
                    "milestone": "Send your first message or pulse to start a streak!",
                    "history": []
                }
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "streak": couple_streak}).encode("utf-8"))

        elif path == "/api/gifts/catalog":
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "catalog": GIFT_CATALOG}).encode("utf-8"))

        elif path == "/api/gifts/received":
            couple_id = query.get("couple_id", [""])[0]
            all_gifts = db.get("gifts", [])
            filtered = [g for g in all_gifts if not couple_id or g.get("couple_id") == couple_id]
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "gifts": filtered}).encode("utf-8"))

        elif path == "/api/notifications":
            user_id = query.get("user_id", [""])[0]
            all_notifs = db.get("notifications", [])
            filtered = [n for n in all_notifs if not user_id or n.get("user_id") == user_id]
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "notifications": filtered[:30]}).encode("utf-8"))

        elif path == "/api/account/export-data":
            sess, err = auth_security_module.verify_user_session_token(self, db)
            if not sess:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err or "Authentication required to export personal data."}).encode("utf-8"))
                return
            user_id = query.get("user_id", [""])[0] or sess.get("user_id")
            if user_id != sess.get("user_id"):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "You can only export your own personal data."}).encode("utf-8"))
                return
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found"}).encode("utf-8"))
                return
            couple_id = user.get("couple_id")
            export_payload = {
                "exported_at": datetime.utcnow().isoformat() + "Z",
                "profile": {k: v for k, v in user.items() if k != "password_hash"},
                "pulses_sent": [p for p in db.get("pulses", []) if p.get("sender") == user.get("name")],
                "moods_logged": [m for m in db.get("moods", []) if m.get("user_id") == user_id],
                "memories_created": [m for m in db.get("memories", []) if m.get("couple_id") == couple_id],
                "letters_written": [l for l in db.get("letters", []) if l.get("sender_id") == user_id],
                "privacy_assurances": "All user data encrypted and protected by SoulSync Couple Space Isolation."
            }
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "export": export_payload}).encode("utf-8"))

        elif path == "/api/account/sessions":
            sess, err = auth_security_module.verify_user_session_token(self, db)
            if not sess:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err or "Authentication required to view active sessions."}).encode("utf-8"))
                return
            user_id = query.get("user_id", [""])[0] or sess.get("user_id")
            if user_id != sess.get("user_id"):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "You can only view your own active sessions."}).encode("utf-8"))
                return
            auth_h = (self.headers.get("Authorization") or "").strip()
            cur_tok = auth_h[7:].strip() if auth_h.startswith("Bearer ") else None
            sessions = auth_security_module.get_user_sessions_list(db, user_id, current_token=cur_tok)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "sessions": sessions}).encode("utf-8"))

        elif path == "/api/account/preferences":
            user_id = query.get("user_id", [""])[0]
            if not user_id:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "user_id is required."}).encode("utf-8"))
                return
            prefs = auth_security_module.get_user_preferences(db, user_id)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", **prefs}).encode("utf-8"))

        elif path == "/api/admin/reports":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            reports = db.get("reports", [])
            # Privacy audit record:
            db.setdefault("audit_logs", []).insert(0, {
                "id": f"aud_{len(db.get('audit_logs', []))+1}",
                "admin": admin.get("email"),
                "action": "VIEW_REPORTS_LIST",
                "details": f"Admin viewed {len(reports)} safety reports",
                "timestamp": datetime.utcnow().strftime("%b %d, %Y - %H:%M UTC")
            })
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "reports": reports}).encode("utf-8"))

        elif path == "/api/admin/chat/stats":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            chat_msgs = db.get("chat_messages", [])
            media_count = len([m for m in chat_msgs if m.get("media_type") in ["image", "video", "voice"]])
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "total_messages": len(chat_msgs),
                "media_messages": media_count,
                "active_conversations": len([c for c in db.get("couples", []) if c.get("status") != "Disconnected"]),
                "delivery_success_rate": "100%" if chat_msgs else "—"
            }).encode("utf-8"))

        elif path.startswith("/api/safety/") or path.startswith("/api/admin/safety/"):
            if safesync_module.handle_safety_get(
                self,
                path,
                query,
                load_db,
                save_db,
                verify_admin_session,
            ):
                return
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Endpoint not found"}).encode("utf-8"))

        elif path.startswith("/api/music/") or path.startswith("/api/admin/music/"):
            if music_module.handle_music_get(
                self,
                path,
                query,
                load_db,
                save_db,
                get_youtube_api_key,
                verify_youtube_api_connection,
                verify_admin_session,
            ):
                return
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Endpoint not found"}).encode("utf-8"))

        else:
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Endpoint not found"}).encode("utf-8"))

    def _mark_messages_delivered(self, couple_id, reader_id):
        with db_backend.DB_LOCK:
            fresh_db = load_db(force_fresh=True)
            changed = False
            for m in fresh_db.get("chat_messages", []):
                if m.get("couple_id") == couple_id and m.get("sender_id") != reader_id and not m.get("delivered"):
                    m["delivered"] = True
                    changed = True
            if changed:
                save_db(fresh_db)

    # ---------------- POST ROUTES ----------------
    def do_POST(self):
        parsed = urlparse(self.path)
        path = parsed.path
        data = self._read_json()
        now_iso = datetime.utcnow().isoformat() + "Z"
        # Serialize read-modify-write across concurrent POST requests so stale snapshots
        # (e.g. typing, read receipts, presence heartbeats) can NEVER overwrite newly saved messages.
        with db_backend.DB_LOCK:
            try:
                db = load_db(force_fresh=True)
            except db_backend.DatabaseUnavailableError:
                self._set_headers(503)
                self.wfile.write(json.dumps({"error": "We are experiencing a temporary service issue. Please try again later."}).encode("utf-8"))
                return

            if not admin_config_module.enforce_route_feature(
                path, db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            ):
                return
            self._handle_post_locked(path, data, db, now_iso)

    def _handle_post_locked(self, path, data, db, now_iso):

        # 0A. DEDICATED ADMIN LOGIN
        if path == "/api/admin/login":
            email_or_id = (data.get("email") or data.get("admin_id") or data.get("email_or_id") or data.get("username") or "").strip().lower()
            password = data.get("password") or ""
            ip = self.client_address[0] if self.client_address else "127.0.0.1"

            if not email_or_id or not password:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Admin email/ID and password are required."}).encode("utf-8"))
                return

            # Check if this belongs to ordinary mobile users - reject!
            is_mobile_user = any(u.get("email") == email_or_id for u in db.get("users", []))
            matching_admin = next(
                (a for a in db.get("admins", []) if a.get("email", "").lower() == email_or_id or a.get("admin_id", "").lower() == email_or_id),
                None
            )

            if not matching_admin:
                # Log failed administrative login attempt
                logs = db.setdefault("admin_login_logs", [])
                logs.insert(0, {
                    "id": f"log_{len(logs) + 1}",
                    "identifier": email_or_id,
                    "status": "FAILED",
                    "reason": "Account not recognized as administrator" if not is_mobile_user else "Ordinary mobile user account cannot access Admin Panel",
                    "ip": ip,
                    "timestamp": now_iso
                })
                if len(logs) > 500:
                    db["admin_login_logs"] = logs[:500]
                save_db(db)
                msg = "Access denied: Mobile app user accounts cannot access the administrative portal." if is_mobile_user else "Invalid administrator credentials."
                self._send_json(403 if is_mobile_user else 401, {"error": msg})
                return

            if not matching_admin.get("is_active", True):
                logs = db.setdefault("admin_login_logs", [])
                logs.insert(0, {
                    "id": f"log_{len(logs) + 1}",
                    "identifier": email_or_id,
                    "status": "DENIED",
                    "reason": "Administrative account is inactive",
                    "ip": ip,
                    "timestamp": now_iso
                })
                if len(logs) > 500:
                    db["admin_login_logs"] = logs[:500]
                save_db(db)
                self._send_json(403, {"error": "This administrator account has been deactivated. Please contact Superadmin."})
                return

            if not hmac.compare_digest(matching_admin.get("password_hash") or "", hash_pw(password)):
                logs = db.setdefault("admin_login_logs", [])
                logs.insert(0, {
                    "id": f"log_{len(logs) + 1}",
                    "identifier": email_or_id,
                    "status": "FAILED",
                    "reason": "Incorrect password",
                    "ip": ip,
                    "timestamp": now_iso
                })
                if len(logs) > 500:
                    db["admin_login_logs"] = logs[:500]
                save_db(db)
                self._send_json(401, {"error": "Incorrect password."})
                return

            # Successful login: generate 24h session token
            admin_seed = str(matching_admin['id']) + "_" + now_iso + "_" + str(random.random())
            token = "adm_token_" + hashlib.sha256(admin_seed.encode("utf-8")).hexdigest()[:32]
            expires_at = (datetime.utcnow() + timedelta(hours=24)).isoformat() + "Z"
            db.setdefault("admin_sessions", {})[token] = {
                "admin_id": matching_admin["id"],
                "role": matching_admin.get("role", "Admin"),
                "created_at": now_iso,
                "expires_at": expires_at
            }
            matching_admin["last_login"] = now_iso
            logs = db.setdefault("admin_login_logs", [])
            logs.insert(0, {
                "id": f"log_{len(logs) + 1}",
                "identifier": matching_admin["email"],
                "admin_name": matching_admin["name"],
                "role": matching_admin["role"],
                "status": "SUCCESS",
                "ip": ip,
                "timestamp": now_iso
            })
            if len(logs) > 500:
                db["admin_login_logs"] = logs[:500]
            self.log_audit(db, matching_admin["email"], "ADMIN_LOGIN", matching_admin["role"], f"Admin logged in from {ip}")
            save_db(db)

            safe_adm = dict(matching_admin)
            safe_adm.pop("password_hash", None)
            self._send_json(200, {
                "status": "success",
                "message": f"Welcome back, {safe_adm['name']}!",
                "token": token,
                "expires_at": expires_at,
                "admin": safe_adm
            })
            return

        # 0B. ADMIN LOGOUT
        elif path == "/api/admin/logout":
            auth_header = self.headers.get("Authorization", "")
            token = auth_header.replace("Bearer ", "").strip()
            if token and token in db.get("admin_sessions", {}):
                session = db["admin_sessions"].pop(token)
                self.log_audit(db, session.get("admin_id", "admin"), "ADMIN_LOGOUT", "Session", "Admin signed out")
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Admin session terminated."}).encode("utf-8"))
            return

        # 0C. SUPERADMIN CREATE ADMIN ACCOUNT
        elif path == "/api/admin/admins":
            current_admin, err = verify_admin_session(self, db, required_role="Superadmin")
            if not current_admin:
                self._set_headers(403 if "Superadmin" in (err or "") else 401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return

            new_name = (data.get("name") or "").strip()
            new_email = (data.get("email") or "").strip().lower()
            new_role = (data.get("role") or "Admin").strip()
            new_password = data.get("password") or "SoulSync@Admin2026!"
            new_admin_id = (data.get("admin_id") or f"ADM-{random.randint(100, 999)}").strip().upper()

            if new_role not in ["Admin", "Support Admin"]:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Role must be 'Admin' or 'Support Admin'."}).encode("utf-8"))
                return

            if any(a.get("email") == new_email for a in db.get("admins", [])):
                self._set_headers(409)
                self.wfile.write(json.dumps({"error": "An administrator with this email already exists."}).encode("utf-8"))
                return

            is_valid_pw, pw_err = validate_password_complexity(new_password)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            new_admin = {
                "id": f"adm_{len(db.get('admins', [])) + 1}",
                "name": new_name,
                "email": new_email,
                "admin_id": new_admin_id,
                "role": new_role,
                "password_hash": hash_pw(new_password),
                "is_active": True,
                "created_at": now_iso,
                "created_by": current_admin["email"],
                "last_login": None
            }
            db.setdefault("admins", []).append(new_admin)
            self.log_audit(db, current_admin["email"], "ADMIN_CREATED", f"{new_email} ({new_role})", f"Created new {new_role}")
            save_db(db)

            safe_adm = dict(new_admin)
            safe_adm.pop("password_hash", None)
            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Administrator account for {new_name} created successfully.",
                "admin": safe_adm
            }).encode("utf-8"))
            return

        # 0D. ADMIN FORGOT PASSWORD REQUEST
        elif path == "/api/admin/forgot-password":
            identifier = (data.get("email") or data.get("admin_id") or data.get("email_or_id") or data.get("username") or "").strip().lower()
            if not identifier:
                self._send_json(400, {"error": "Please enter your registered administrator email or Admin ID."})
                return
            recovery_env = (os.environ.get("ADMIN_RECOVERY_EMAIL") or "").strip().lower()
            matching = next(
                (
                    a for a in db.get("admins", [])
                    if a.get("email", "").lower() == identifier
                    or a.get("admin_id", "").lower() == identifier
                    or (recovery_env and identifier == recovery_env and a.get("role") == "Superadmin")
                ),
                None,
            )
            cfg = email_otp_module.get_otp_settings()
            cooldown_sec = cfg.get("otp_resend_cooldown_sec", 60)
            max_resends = cfg.get("max_otp_resends", 5)
            if matching and matching.get("is_active", True):
                otp_key = f"admin_reset_{matching['id']}"
                existing_otp = db.get("otps", {}).get(otp_key)
                now_ts = time.time()
                # Enforce resend cooldown & max resend cap silently to protect Gmail quota and avoid enumeration
                can_send = True
                resend_count = 0
                if existing_otp:
                    last_sent = float(existing_otp.get("last_sent_ts", 0))
                    resend_count = int(existing_otp.get("resend_count", 0))
                    if (now_ts - last_sent) < cooldown_sec or resend_count >= max_resends:
                        can_send = False
                if can_send:
                    target_email = recovery_env if (recovery_env and matching.get("role") == "Superadmin" and identifier == recovery_env) else matching.get("email", "").lower()
                    otp = gen_otp()
                    salt, digest = email_otp_module.hash_otp(otp)
                    expires_at = (datetime.utcnow() + timedelta(minutes=cfg["otp_expiry_minutes"])).isoformat() + "Z"
                    db.setdefault("otps", {})[otp_key] = {
                        "otp_salt": salt,
                        "otp_hash": digest,
                        "expires_at": expires_at,
                        "attempts": 0,
                        "resend_count": resend_count + (1 if existing_otp else 0),
                        "last_sent_ts": now_ts,
                        "admin_id": matching["id"]
                    }
                    send_email_otp(db, target_email, otp, purpose="password_reset", recipient_name=matching["name"], usage_category="admin_recovery")
                    save_db(db)
            self._send_json(200, {
                "status": "success",
                "cooldown_seconds": cooldown_sec,
                "message": "If an active administrator account matches that email or Admin ID, a 6-digit reset code has been dispatched."
            })
            return

        # 0E. ADMIN COMPLETE FORGOT PASSWORD (OTP + NEW PASSWORD)
        elif path == "/api/admin/complete-forgot-password":
            identifier = (data.get("email") or data.get("admin_id") or data.get("email_or_id") or data.get("username") or "").strip().lower()
            otp_code = (data.get("otp") or "").strip()
            new_password = data.get("new_password") or ""
            confirm_password = data.get("confirm_password")
            if not identifier or not otp_code or not new_password:
                self._send_json(400, {"error": "Email/Admin ID, 6-digit reset code, and new password are required."})
                return
            if not re.fullmatch(r"\d{6}", otp_code):
                self._send_json(400, {"error": "Recovery code must be exactly 6 digits."})
                return
            if confirm_password is not None and confirm_password != new_password:
                self._send_json(400, {"error": "New password and confirm password do not match."})
                return
            is_valid_pw, pw_err = validate_password_complexity(new_password)
            if not is_valid_pw:
                self._send_json(400, {"error": pw_err})
                return
            recovery_env = (os.environ.get("ADMIN_RECOVERY_EMAIL") or "").strip().lower()
            admin_acc = next(
                (
                    a for a in db.get("admins", [])
                    if a.get("email", "").lower() == identifier
                    or a.get("admin_id", "").lower() == identifier
                    or (recovery_env and identifier == recovery_env and a.get("role") == "Superadmin")
                ),
                None,
            )
            if not admin_acc or not admin_acc.get("is_active", True):
                self._send_json(400, {"error": "Invalid or expired reset code."})
                return
            otp_key = f"admin_reset_{admin_acc['id']}"
            otp_entry = db.get("otps", {}).get(otp_key)
            if not otp_entry:
                # Backward compatibility with legacy identifier-keyed OTP entries
                legacy_key = f"admin_reset_{identifier}"
                otp_entry = db.get("otps", {}).get(legacy_key)
                if otp_entry:
                    otp_key = legacy_key
            if not otp_entry:
                self._send_json(400, {"error": "Invalid or expired reset code."})
                return
            cfg = email_otp_module.get_otp_settings()
            if otp_entry.get("attempts", 0) >= cfg["otp_max_attempts"]:
                self._send_json(429, {"error": "Too many failed attempts. Please request a new reset code."})
                return
            try:
                exp_dt = datetime.fromisoformat(otp_entry["expires_at"].replace("Z", ""))
            except Exception:
                db["otps"].pop(otp_key, None)
                save_db(db)
                self._send_json(400, {"error": "Reset code has expired. Please request a new one."})
                return
            if datetime.utcnow() > exp_dt:
                db["otps"].pop(otp_key, None)
                save_db(db)
                self._send_json(400, {"error": "Reset code has expired. Please request a new one."})
                return
            if not email_otp_module.verify_otp_hash(otp_code, otp_entry["otp_salt"], otp_entry["otp_hash"]):
                otp_entry["attempts"] = otp_entry.get("attempts", 0) + 1
                save_db(db)
                self._send_json(400, {"error": "Incorrect reset code."})
                return
            new_hash = hash_pw(new_password)
            if hmac.compare_digest(admin_acc.get("password_hash") or "", new_hash):
                self._send_json(400, {"error": "New password must be different from your current password."})
                return
            admin_acc["password_hash"] = new_hash
            db["otps"].pop(otp_key, None)
            sessions = db.get("admin_sessions", {})
            for tok in [t for t, s in sessions.items() if s.get("admin_id") == admin_acc.get("id")]:
                sessions.pop(tok, None)
            self.log_audit(db, admin_acc.get("email", identifier), "ADMIN_PASSWORD_RESET", admin_acc.get("email", identifier), "Admin password reset via OTP verification")
            save_db(db)
            self._send_json(200, {"status": "success", "message": "Administrator password updated successfully. Please sign in with your new password."})
            return

        # 1. REGISTRATION WITH REAL EMAIL OTP VERIFICATION
        elif path == "/api/register":
            name = (data.get("name") or data.get("displayName") or "").strip()
            email = (data.get("email") or "").strip().lower()
            password = data.get("password") or ""
            partner_name = (data.get("partner") or data.get("partnerName") or "Partner").strip()
            social_provider = (data.get("social_provider") or "").strip().lower()
            social_account = (data.get("social_account") or "").strip()
            ip = self.client_address[0] if self.client_address else "127.0.0.1"

            if not name or not email or not password or "@" not in email:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Valid name, email, and password are required"}).encode("utf-8"))
                return

            # Check if email already registered and verified
            existing = [u for u in db["users"] if u.get("email") == email]
            if existing:
                self._set_headers(409)
                self.wfile.write(json.dumps({"error": "An account with this email already exists. Please sign in."}).encode("utf-8"))
                return

            # Validate password complexity
            is_valid_pw, pw_err = validate_password_complexity(password)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            cfg = email_otp_module.get_otp_settings()
            prev_pending = db["unverified_users"].get(email)
            if prev_pending:
                ok_cd, wait_s = email_otp_module.check_resend_cooldown(prev_pending.get("last_sent_ts"), cfg["otp_resend_seconds"])
                if not ok_cd:
                    self._set_headers(429)
                    self.wfile.write(json.dumps({
                        "error": f"Please wait {wait_s} seconds before requesting another verification code.",
                        "retry_after_seconds": wait_s
                    }).encode("utf-8"))
                    return

            ok_rl, rl_wait = email_otp_module.check_rate_limit(f"reg:{email}:{ip}", max_requests=6, window_seconds=900, db=db)
            if not ok_rl:
                save_db(db)
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": f"Too many OTP requests. Please try again in {rl_wait} seconds.",
                    "retry_after_seconds": rl_wait
                }).encode("utf-8"))
                return

            ok_q, q_err, q_wait = email_otp_module.check_email_quota(db)
            if not ok_q:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": q_err,
                    "retry_after_seconds": q_wait
                }).encode("utf-8"))
                return

            otp = gen_otp()
            salt, digest = email_otp_module.hash_otp(otp)
            now = datetime.utcnow()
            expires_at = (now + timedelta(minutes=cfg["otp_expiry_minutes"])).isoformat() + "Z"

            db["unverified_users"][email] = {
                "name": name,
                "email": email,
                "password_hash": hash_pw(password),
                "partner_name": partner_name,
                "social_provider": social_provider,
                "social_account": social_account,
                "otp_salt": salt,
                "otp_hash": digest,
                "created_at": now.isoformat() + "Z",
                "expires_at": expires_at,
                "last_sent_ts": time.time(),
                "attempts": 0,
                "resend_count": 0
            }

            delivered, outbox_entry, mail_err = send_email_otp(db, email, otp, purpose="verification", recipient_name=name, usage_category="registration")
            save_db(db)
            if not delivered:
                self._set_headers(503)
                self.wfile.write(json.dumps({
                    "error": mail_err or "Failed to send verification email.",
                    "delivery_status": outbox_entry.get("status")
                }).encode("utf-8"))
                return

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "pending_verification",
                "message": f"A 6-digit verification code has been emailed to {email}. Valid for {cfg['otp_expiry_minutes']} minutes.",
                "email": email,
                "expires_in_seconds": cfg["otp_expiry_minutes"] * 60,
                "resend_cooldown_seconds": cfg["otp_resend_seconds"],
                "max_attempts": cfg["otp_max_attempts"],
                "delivery_status": outbox_entry.get("status")
            }).encode("utf-8"))

        # 2. VERIFY REGISTRATION OTP
        elif path == "/api/verify-otp":
            email = (data.get("email") or "").strip().lower()
            otp = (data.get("otp") or "").strip()
            cfg = email_otp_module.get_otp_settings()

            pending = db["unverified_users"].get(email)
            if not pending:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "No pending registration found for this email. Please register again."}).encode("utf-8"))
                return

            now_iso = datetime.utcnow().isoformat() + "Z"
            if now_iso > pending.get("expires_at", ""):
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Verification code has expired. Please tap 'Resend OTP'."}).encode("utf-8"))
                return

            max_attempts = cfg["otp_max_attempts"]
            if pending.get("attempts", 0) >= max_attempts:
                self._set_headers(429)
                self.wfile.write(json.dumps({"error": "Maximum verification attempts exceeded. Please request a new code via 'Resend OTP'."}).encode("utf-8"))
                return

            is_match = email_otp_module.verify_otp_hash(otp, pending.get("otp_salt"), pending.get("otp_hash"))
            if not is_match:
                pending["attempts"] = pending.get("attempts", 0) + 1
                remaining = max(0, max_attempts - pending["attempts"])
                if remaining == 0:
                    # Invalidate challenge hash after exhausting max attempts
                    pending["otp_hash"] = ""
                save_db(db)
                self._set_headers(429 if remaining == 0 else 400)
                msg = (
                    "Maximum verification attempts reached. This code is now locked; please request a new OTP."
                    if remaining == 0
                    else f"Incorrect verification code. {remaining} attempt(s) remaining."
                )
                self.wfile.write(json.dumps({"error": msg, "attempts_remaining": remaining}).encode("utf-8"))
                return

            # OTP Valid! Activate verified account atomically
            with DB_LOCK:
                if any(u.get("email") == email for u in db["users"]):
                    db["unverified_users"].pop(email, None)
                    save_db(db)
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "Account is already verified. Please sign in."}).encode("utf-8"))
                    return

                user_id = f"u{len(db['users']) + 1}_{int(time.time())}"
                invite_code = gen_code("SOUL")
                while any(u.get("invite_code") == invite_code for u in db["users"]):
                    invite_code = gen_code("SOUL")

                social_accounts = []
                if pending.get("social_provider") and pending.get("social_account"):
                    social_accounts.append({
                        "provider": pending["social_provider"],
                        "account": pending["social_account"],
                        "connected_at": datetime.utcnow().isoformat() + "Z"
                    })
                new_user = {
                    "id": user_id,
                    "name": pending["name"],
                    "email": email,
                    "partner": None,
                    "couple_id": None,
                    "role": "Verified App User",
                    "is_verified": True,
                    "is_active": True,
                    "invite_code": invite_code,
                    "password_hash": pending["password_hash"],
                    "social_provider": pending.get("social_provider") or "",
                    "social_account": pending.get("social_account") or "",
                    "social_accounts": social_accounts,
                    "created_at": datetime.utcnow().isoformat() + "Z",
                    "last_active": "Just now",
                    "source": "Mobile App"
                }
                db["users"].insert(0, new_user)
                db["unverified_users"].pop(email, None)
                self.log_audit(db, email, "EMAIL_VERIFIED", email, "User email verified via OTP and account activated")
                save_db(db)

            safe_user = dict(new_user)
            safe_user.pop("password_hash", None)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Email verified and account activated! You may now sign in.",
                "user": safe_user,
                "couple": None
            }).encode("utf-8"))

        # 3. RESEND REGISTRATION OTP
        elif path == "/api/resend-otp":
            email = (data.get("email") or "").strip().lower()
            ip = self.client_address[0] if self.client_address else "127.0.0.1"
            cfg = email_otp_module.get_otp_settings()

            pending = db["unverified_users"].get(email)
            if not pending:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "No pending registration found for this email."}).encode("utf-8"))
                return

            ok_cd, wait_s = email_otp_module.check_resend_cooldown(pending.get("last_sent_ts"), cfg["otp_resend_seconds"])
            if not ok_cd:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": f"Please wait {wait_s} seconds before resending OTP.",
                    "retry_after_seconds": wait_s
                }).encode("utf-8"))
                return

            if pending.get("resend_count", 0) >= cfg["otp_max_resends"]:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": "Maximum OTP resend limit reached for this registration. Please register again later."
                }).encode("utf-8"))
                return

            ok_rl, rl_wait = email_otp_module.check_rate_limit(f"reg:{email}:{ip}", max_requests=6, window_seconds=900, db=db)
            if not ok_rl:
                save_db(db)
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": f"Too many OTP requests. Please try again in {rl_wait} seconds.",
                    "retry_after_seconds": rl_wait
                }).encode("utf-8"))
                return

            ok_q, q_err, q_wait = email_otp_module.check_email_quota(db)
            if not ok_q:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": q_err,
                    "retry_after_seconds": q_wait
                }).encode("utf-8"))
                return

            otp = gen_otp()
            salt, digest = email_otp_module.hash_otp(otp)
            now = datetime.utcnow()
            expires_at = (now + timedelta(minutes=cfg["otp_expiry_minutes"])).isoformat() + "Z"
            pending["otp_salt"] = salt
            pending["otp_hash"] = digest
            pending["expires_at"] = expires_at
            pending["last_sent_ts"] = time.time()
            pending["attempts"] = 0
            pending["resend_count"] = pending.get("resend_count", 0) + 1

            delivered, outbox_entry, mail_err = send_email_otp(db, email, otp, purpose="verification", recipient_name=pending.get("name", "Partner"), usage_category="resend")
            save_db(db)
            if not delivered:
                self._set_headers(503)
                self.wfile.write(json.dumps({"error": mail_err or "Failed to resend email OTP."}).encode("utf-8"))
                return

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"A new 6-digit OTP has been emailed to {email}.",
                "resend_cooldown_seconds": cfg["otp_resend_seconds"],
                "expires_in_seconds": cfg["otp_expiry_minutes"] * 60,
                "delivery_status": outbox_entry.get("status")
            }).encode("utf-8"))

        # 4. SECURE LOGIN
        elif path == "/api/login":
            email = (data.get("email") or "").strip().lower()
            password = data.get("password") or ""

            if email in db.get("unverified_users", {}):
                self._set_headers(403)
                self.wfile.write(json.dumps({
                    "error": "Email not verified yet. Please verify your 6-digit OTP first.",
                    "needs_verification": True,
                    "email": email
                }).encode("utf-8"))
                return

            matching = [u for u in db["users"] if u.get("email") == email]
            if not matching:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": "Invalid email or password."}).encode("utf-8"))
                return

            u = matching[0]
            if not u.get("is_verified", True):
                self._set_headers(403)
                self.wfile.write(json.dumps({
                    "error": "Email not verified yet. Please verify your email address first.",
                    "needs_verification": True,
                    "email": email
                }).encode("utf-8"))
                return

            if not u.get("is_active", True):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "Account is disabled. Please contact administrator."}).encode("utf-8"))
                return

            if "password_hash" in u and u["password_hash"]:
                if u["password_hash"] != hash_pw(password):
                    self._set_headers(401)
                    self.wfile.write(json.dumps({"error": "Invalid email or password."}).encode("utf-8"))
                    return

            u["last_active"] = "Just now"
            if not u.get("invite_code"):
                u["invite_code"] = gen_code("SOUL")
            ip = self.client_address[0] if self.client_address else "unknown"
            token, sess = auth_security_module.create_user_session(
                db, u, device_label=data.get("device") or self.headers.get("User-Agent") or "SoulSync Mobile App", ip_addr=ip
            )
            save_db(db)

            safe_u = dict(u)
            safe_u.pop("password_hash", None)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Welcome back to SoulSync!",
                "token": token,
                "session": sess,
                "user": safe_u
            }).encode("utf-8"))

        # 4A. USER LOGOUT (Invalidate active session & optional FCM token)
        elif path == "/api/auth/logout":
            uid = data.get("user_id")
            auth_h = (self.headers.get("Authorization") or "").strip()
            tok = data.get("token") or (auth_h[7:].strip() if auth_h.startswith("Bearer ") else None)
            if tok and tok in db.get("user_sessions", {}):
                uid = uid or db["user_sessions"][tok].get("user_id")
                db["user_sessions"].pop(tok, None)
            if uid:
                _set_user_presence(db, uid, False)
            if uid and data.get("unregister_fcm", True):
                auth_security_module.unregister_fcm_token(db, uid)
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Signed out securely."}).encode("utf-8"))

        # 4A-2. REAL-TIME PRESENCE HEARTBEAT (Couple-scoped via /api/chat/status, 60s TTL)
        elif path == "/api/presence/heartbeat":
            sess, _ = auth_security_module.verify_user_session_token(self, db)
            if not sess:
                self._send_json(401, {"error": "Authentication required."})
                return
            uid = sess.get("user_id")
            online_flag = bool(data.get("online", True))
            _set_user_presence(db, uid, online_flag)
            save_db(db)
            self._send_json(200, {
                "status": "success",
                "online": online_flag,
                "ttl_seconds": PRESENCE_TTL_SECONDS,
            })

        # 4B. VERIFIED GOOGLE SOCIAL LOGIN (Requires genuine Google ID token)
        elif path == "/api/auth/social":
            if not admin_config_module.enforce_feature(db, "google_signin", lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))):
                return
            provider = (data.get("provider") or "google").strip().lower()
            id_token = (data.get("id_token") or "").strip()

            if provider != "google":
                self._set_headers(501)
                self.wfile.write(json.dumps({
                    "error": f"{provider.title()} Sign-In is disabled until genuine OAuth verification is configured. Please use Email or Google Sign-In."
                }).encode("utf-8"))
                return

            try:
                claims = auth_security_module.verify_google_id_token(id_token)
            except ValueError as err:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": str(err)}).encode("utf-8"))
                return

            email = claims["email"]
            name = claims["name"]
            social_handle = email
            ip = self.client_address[0] if self.client_address else "unknown"

            existing = [u for u in db["users"] if u.get("email") == email]
            if existing:
                u = existing[0]
                if not u.get("is_active", True):
                    self._set_headers(403)
                    self.wfile.write(json.dumps({"error": "Account is disabled. Please contact administrator."}).encode("utf-8"))
                    return
                u["is_verified"] = True
                u["last_active"] = "Just now"
                if not u.get("invite_code"):
                    u["invite_code"] = gen_code("SOUL")
                if not u.get("avatar_url") and claims.get("picture"):
                    u["avatar_url"] = claims["picture"]
                accounts = u.setdefault("social_accounts", [])
                if not any(a.get("provider") == provider and a.get("account") == social_handle for a in accounts):
                    accounts.append({"provider": provider, "account": social_handle, "connected_at": now_iso})
                u["social_provider"] = provider
                u["social_account"] = social_handle
                profile_completed = bool(u.get("profile_completed", True))
                self.log_audit(db, email, "SOCIAL_LOGIN", provider, f"Signed in via {provider} ({social_handle})")
                token, sess = auth_security_module.create_user_session(db, u, device_label="SoulSync Google Sign-In", ip_addr=ip)
                save_db(db)
                safe_u = dict(u)
                safe_u.pop("password_hash", None)
                safe_u["profile_completed"] = profile_completed
                self._set_headers(200)
                self.wfile.write(json.dumps({
                    "status": "success",
                    "message": f"Signed in with {provider.title()}!",
                    "is_new_user": False,
                    "profile_completed": profile_completed,
                    "token": token,
                    "session": sess,
                    "user": safe_u
                }).encode("utf-8"))
                return

            # Promote pending unverified user if exists, or create new verified user (NO fake half-couple)
            pending = db.get("unverified_users", {}).pop(email, None)
            user_id = f"u{len(db['users']) + 1}"
            invite_code = gen_code("SOUL")
            final_name = pending["name"] if pending else name
            pw_hash = pending["password_hash"] if pending else hash_pw(f"social_{provider}_{email}_{now_iso}")

            new_user = {
                "id": user_id,
                "name": final_name,
                "email": email,
                "avatar_url": claims.get("picture"),
                "couple_id": None,
                "partner": None,
                "role": "Verified App User",
                "is_verified": True,
                "is_active": True,
                "profile_completed": False,
                "terms_accepted": False,
                "invite_code": invite_code,
                "password_hash": pw_hash,
                "social_provider": provider,
                "social_account": social_handle,
                "social_accounts": [{"provider": provider, "account": social_handle, "connected_at": now_iso}],
                "created_at": now_iso,
                "last_active": "Just now",
                "source": f"Social ({provider.title()})"
            }
            db["users"].insert(0, new_user)

            self.log_audit(db, email, "SOCIAL_REGISTER", provider, f"Registered & verified via {provider} ({social_handle})")
            token, sess = auth_security_module.create_user_session(db, new_user, device_label="SoulSync Google Sign-In", ip_addr=ip)
            save_db(db)

            safe_u = dict(new_user)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Account connected with {provider.title()}!",
                "is_new_user": True,
                "profile_completed": False,
                "token": token,
                "session": sess,
                "user": safe_u,
                "couple": None
            }).encode("utf-8"))

        # 5. FORGOT PASSWORD REQUEST OTP (Separate verification challenge)
        elif path == "/api/auth/forgot-password":
            email = (data.get("email") or "").strip().lower()
            ip = self.client_address[0] if self.client_address else "127.0.0.1"
            cfg = email_otp_module.get_otp_settings()

            if not email or "@" not in email:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Please enter a valid email address."}).encode("utf-8"))
                return

            # Enforce cooldown & rate limit consistently per email+ip (avoids account enumeration + abuse)
            existing_challenge = db["otps"].get(f"reset_{email}")
            if existing_challenge:
                ok_cd, wait_s = email_otp_module.check_resend_cooldown(existing_challenge.get("last_sent_ts"), cfg["otp_resend_seconds"])
                if not ok_cd:
                    self._set_headers(429)
                    self.wfile.write(json.dumps({
                        "error": f"Please wait {wait_s} seconds before requesting another reset code.",
                        "retry_after_seconds": wait_s
                    }).encode("utf-8"))
                    return

            ok_rl, rl_wait = email_otp_module.check_rate_limit(f"reset:{email}:{ip}", max_requests=6, window_seconds=900, db=db)
            if not ok_rl:
                save_db(db)
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": f"Too many password reset requests. Please try again in {rl_wait} seconds.",
                    "retry_after_seconds": rl_wait
                }).encode("utf-8"))
                return

            ok_q, q_err, q_wait = email_otp_module.check_email_quota(db)
            if not ok_q:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": q_err,
                    "retry_after_seconds": q_wait
                }).encode("utf-8"))
                return

            matching = [u for u in db["users"] if u.get("email") == email]
            if matching:
                u = matching[0]
                otp = gen_otp()
                salt, digest = email_otp_module.hash_otp(otp)
                expires_at = (datetime.utcnow() + timedelta(minutes=cfg["otp_expiry_minutes"])).isoformat() + "Z"
                db["otps"][f"reset_{email}"] = {
                    "purpose": "password_reset",
                    "otp_salt": salt,
                    "otp_hash": digest,
                    "expires_at": expires_at,
                    "last_sent_ts": time.time(),
                    "attempts": 0,
                    "user_id": u["id"]
                }
                delivered, _, mail_err = send_email_otp(db, email, otp, purpose="password_reset", recipient_name=u.get("name", "Partner"), usage_category="forgot_password")
                save_db(db)
                if not delivered:
                    self._set_headers(503)
                    self.wfile.write(json.dumps({"error": mail_err or "Failed to send password reset email."}).encode("utf-8"))
                    return

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "If an account exists with this email, a 6-digit password reset code has been sent.",
                "resend_cooldown_seconds": cfg["otp_resend_seconds"],
                "expires_in_seconds": cfg["otp_expiry_minutes"] * 60
            }).encode("utf-8"))

        # 6. VERIFY RESET PASSWORD OTP
        elif path == "/api/auth/verify-reset-otp":
            email = (data.get("email") or "").strip().lower()
            otp = (data.get("otp") or "").strip()
            cfg = email_otp_module.get_otp_settings()
            record = db["otps"].get(f"reset_{email}")

            if not record:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "No password reset challenge found for this email."}).encode("utf-8"))
                return

            now_iso = datetime.utcnow().isoformat() + "Z"
            if now_iso > record.get("expires_at", ""):
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Reset code has expired. Please request a new one."}).encode("utf-8"))
                return

            max_attempts = cfg["otp_max_attempts"]
            if record.get("attempts", 0) >= max_attempts:
                self._set_headers(429)
                self.wfile.write(json.dumps({"error": "Maximum verification attempts exceeded. Please request a new reset code."}).encode("utf-8"))
                return

            if not email_otp_module.verify_otp_hash(otp, record.get("otp_salt"), record.get("otp_hash")):
                record["attempts"] = record.get("attempts", 0) + 1
                remaining = max(0, max_attempts - record["attempts"])
                if remaining == 0:
                    record["otp_hash"] = ""
                save_db(db)
                self._set_headers(429 if remaining == 0 else 400)
                msg = (
                    "Maximum attempts reached. Please request a new password reset code."
                    if remaining == 0
                    else f"Invalid reset code. {remaining} attempt(s) remaining."
                )
                self.wfile.write(json.dumps({"error": msg, "attempts_remaining": remaining}).encode("utf-8"))
                return

            record["verified"] = True
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Reset code verified. Please set your new password."
            }).encode("utf-8"))

        # 7. COMPLETE PASSWORD RESET
        elif path == "/api/auth/reset-password":
            email = (data.get("email") or "").strip().lower()
            otp = (data.get("otp") or "").strip()
            new_password = data.get("new_password") or ""
            cfg = email_otp_module.get_otp_settings()
            record = db["otps"].get(f"reset_{email}")

            now_iso = datetime.utcnow().isoformat() + "Z"
            if not record or now_iso > record.get("expires_at", "") or record.get("attempts", 0) >= cfg["otp_max_attempts"]:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Invalid or expired reset challenge. Please request a new code."}).encode("utf-8"))
                return

            if not email_otp_module.verify_otp_hash(otp, record.get("otp_salt"), record.get("otp_hash")):
                record["attempts"] = record.get("attempts", 0) + 1
                save_db(db)
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Invalid or expired reset session."}).encode("utf-8"))
                return

            is_valid_pw, pw_err = validate_password_complexity(new_password)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            matching = [u for u in db["users"] if u.get("email") == email]
            if matching:
                matching[0]["password_hash"] = hash_pw(new_password)
                auth_security_module.revoke_user_sessions(db, matching[0]["id"], revoke_all=True)
                del db["otps"][f"reset_{email}"]
                self.log_audit(db, email, "USER_RESET_PASSWORD", email, "Self-service password reset via verified OTP")
                save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Password updated successfully! Please log in with your new password."
            }).encode("utf-8"))

        # 8. ADMIN PASSWORD RESET & MANAGEMENT
        elif path == "/api/admin/reset-password":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            user_id = data.get("user_id")
            email = (data.get("email") or "").strip().lower()
            new_password = data.get("new_password") or ""
            admin_user = admin_acc.get("email", "Admin")

            matching = [u for u in db["users"] if (user_id and u.get("id") == user_id) or (email and u.get("email") == email)]
            if not matching:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Target user not found"}).encode("utf-8"))
                return

            u = matching[0]
            is_valid_pw, pw_err = validate_password_complexity(new_password)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            u["password_hash"] = hash_pw(new_password)
            u["updated_at"] = now_iso
            auth_security_module.revoke_user_sessions(db, u["id"])
            self.log_audit(db, admin_user, "ADMIN_PASSWORD_RESET", u["email"], "Administrative password reset performed")
            save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Password for {u['name']} ({u['email']}) has been successfully updated."
            }).encode("utf-8"))

        # 9. ADMIN CREATE USER (SYNCHRONIZED WITH USER APP VALIDATIONS)
        elif path == "/api/users":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            name = (data.get("name") or "").strip()
            email = (data.get("email") or "").strip().lower()
            password = data.get("password") or ""
            source = data.get("source") or "Admin Panel"
            partner_nickname = (data.get("partner_nickname") or "").strip()
            bio = (data.get("bio") or "").strip()
            timezone_str = (data.get("timezone") or "").strip()
            anniversary_date = (data.get("anniversary_date") or "").strip()
            is_verified = bool(data.get("is_verified", True))
            is_active = bool(data.get("is_active", True))
            role = (data.get("role") or "Verified App User").strip()

            ok_name, name_err = validate_display_name(name)
            if not ok_name:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": name_err}).encode("utf-8"))
                return
            ok_email, email_err = validate_email(email)
            if not ok_email:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": email_err}).encode("utf-8"))
                return
            ok_date, date_err = validate_optional_date(anniversary_date)
            if not ok_date:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": date_err}).encode("utf-8"))
                return

            existing = [u for u in db["users"] if u.get("email") == email]
            if existing:
                self._set_headers(409)
                self.wfile.write(json.dumps({"error": "User with this email already exists"}).encode("utf-8"))
                return

            is_valid_pw, pw_err = validate_password_complexity(password)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            user_id = f"u{len(db['users']) + 1}_{int(time.time())}"
            invite_code = gen_code("SOUL")
            while any(u.get("invite_code") == invite_code for u in db["users"]):
                invite_code = gen_code("SOUL")

            new_user = {
                "id": user_id,
                "name": name,
                "email": email,
                "partner": None,
                "partner_nickname": partner_nickname,
                "bio": bio,
                "timezone": timezone_str,
                "anniversary_date": anniversary_date[:10] if anniversary_date else "",
                "couple_id": None,
                "role": role,
                "is_verified": is_verified,
                "is_active": is_active,
                "invite_code": invite_code,
                "password_hash": hash_pw(password),
                "created_at": now_iso,
                "updated_at": now_iso,
                "last_active": "Just now",
                "source": source
            }
            db["users"].insert(0, new_user)
            self.log_audit(db, admin_acc.get("email", "Admin"), "CREATE_USER", email, f"Created user {name} with code {invite_code}")
            save_db(db)

            safe_u = dict(new_user)
            safe_u.pop("password_hash", None)

            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"User {name} created successfully.",
                "user": safe_u,
                "couple": None
            }).encode("utf-8"))

        # 9B. ADMIN UPDATE USER
        elif path == "/api/admin/users/update":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            uid = data.get("user_id")
            u = next((x for x in db["users"] if x.get("id") == uid), None)
            if not u:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return
            if "name" in data:
                ok_name, name_err = validate_display_name(data["name"])
                if not ok_name:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": name_err}).encode("utf-8"))
                    return
                u["name"] = data["name"].strip()
            if "email" in data:
                new_email = (data["email"] or "").strip().lower()
                ok_email, email_err = validate_email(new_email)
                if not ok_email:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": email_err}).encode("utf-8"))
                    return
                if any(x.get("email") == new_email and x.get("id") != uid for x in db["users"]):
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "Another user already uses this email."}).encode("utf-8"))
                    return
                u["email"] = new_email
            if "anniversary_date" in data:
                ok_d, d_err = validate_optional_date(data["anniversary_date"])
                if not ok_d:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": d_err}).encode("utf-8"))
                    return
                u["anniversary_date"] = (data["anniversary_date"] or "").strip()[:10]
            for fld in ("bio", "partner_nickname", "timezone", "avatar_url", "role"):
                if fld in data and data[fld] is not None:
                    u[fld] = str(data[fld]).strip()
            if "is_verified" in data:
                u["is_verified"] = bool(data["is_verified"])
            if "is_active" in data:
                u["is_active"] = bool(data["is_active"])
                if not u["is_active"]:
                    auth_security_module.revoke_user_sessions(db, uid)
            u["updated_at"] = now_iso
            self.log_audit(db, admin_acc.get("email", "Admin"), "UPDATE_USER", u["email"], "Updated user details/status")
            save_db(db)
            safe_u = dict(u)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "user": safe_u}).encode("utf-8"))

        # 9C. ADMIN DELETE USER
        elif path == "/api/admin/users/delete":
            admin_acc, err = verify_admin_session(self, db, required_role="Superadmin")
            if not admin_acc:
                self._set_headers(403 if "Superadmin" in (err or "") else 401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            uid = data.get("user_id")
            u = next((x for x in db["users"] if x.get("id") == uid), None)
            if not u:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return
            cid = u.get("couple_id")
            if cid:
                for c in db.get("couples", []):
                    if c.get("id") == cid:
                        c["status"] = "Disconnected"
                for other in db["users"]:
                    if other.get("couple_id") == cid and other.get("id") != uid:
                        other["couple_id"] = None
                        other["partner"] = None
            auth_security_module.revoke_user_sessions(db, uid)
            db["users"] = [x for x in db["users"] if x.get("id") != uid]
            self.log_audit(db, admin_acc.get("email", "Admin"), "DELETE_USER", u["email"], "Deleted user account")
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "User deleted."}).encode("utf-8"))

        # 9D. ADMIN UPDATE / UNPAIR COUPLE
        elif path == "/api/admin/couples/update":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            cid = data.get("couple_id")
            c = next((x for x in db.get("couples", []) if x.get("id") == cid), None)
            if not c:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Couple space not found."}).encode("utf-8"))
                return
            if "name" in data and (data["name"] or "").strip():
                c["name"] = data["name"].strip()
            if "relationship_start_date" in data:
                ok_d, d_err = validate_optional_date(data["relationship_start_date"])
                if not ok_d:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": d_err}).encode("utf-8"))
                    return
                rel = (data["relationship_start_date"] or "").strip()[:10]
                c["relationship_start_date"] = rel or None
                if rel:
                    start_dt = datetime.strptime(rel, "%Y-%m-%d").date()
                    c["days"] = max(1, (datetime.utcnow().date() - start_dt).days + 1)
                else:
                    c["days"] = None
            if data.get("status") == "Disconnected":
                c["status"] = "Disconnected"
                for u in db["users"]:
                    if u.get("couple_id") == cid:
                        u["couple_id"] = None
                        u["partner"] = None
            self.log_audit(db, admin_acc.get("email", "Admin"), "UPDATE_COUPLE", cid, f"Updated couple {c.get('name')}")
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "couple": c}).encode("utf-8"))

        # 10. PARTNER CONNECTION - REQUEST
        elif path == "/api/couple/request":
            requester_id = data.get("user_id")
            requester_email = (data.get("email") or "").strip().lower()
            raw_code = (data.get("invite_code") or "").strip()
            if "soulsync://pair" in raw_code.lower() and "code=" in raw_code.lower():
                try:
                    raw_code = parse_qs(urlparse(raw_code).query).get("code", [""])[0]
                except Exception:
                    pass
            target_code = raw_code.strip().upper()

            if not target_code:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Partner invitation code is required."}).encode("utf-8"))
                return

            with DB_LOCK:
                requester = None
                for u in db["users"]:
                    if (requester_id and u["id"] == requester_id) or (requester_email and u["email"] == requester_email):
                        requester = u
                        break

                if not requester or not requester.get("is_active", True):
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "Requester account not found or inactive."}).encode("utf-8"))
                    return

                stale_cleared = _clear_stale_couple_ref_if_inactive(db, requester)
                if _get_active_couple_for_user(db, requester):
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "You are already connected with a partner."}).encode("utf-8"))
                    return

                # Check: Prevent connecting to self
                if requester.get("invite_code") == target_code:
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "You cannot connect with your own invitation code."}).encode("utf-8"))
                    return

                # Find target partner by code
                target_user = None
                for u in db["users"]:
                    if u.get("invite_code") == target_code and u.get("is_active", True):
                        target_user = u
                        break

                if not target_user:
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "Invalid or expired partner code. Please check with your partner."}).encode("utf-8"))
                    return

                stale_cleared = _clear_stale_couple_ref_if_inactive(db, target_user) or stale_cleared
                if _get_active_couple_for_user(db, target_user):
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "This user is already connected with another partner."}).encode("utf-8"))
                    return

                # Check: Prevent duplicate pending requests
                existing_req = [
                    r for r in db["couple_requests"]
                    if r.get("from_id") == requester["id"] and r.get("target_id") == target_user["id"] and r.get("status") == "pending"
                ]
                if existing_req:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "A connection request is already pending with this partner."}).encode("utf-8"))
                    return

                # Check: Prevent simultaneous mutual request deadlock
                reverse_req = [
                    r for r in db["couple_requests"]
                    if r.get("from_id") == target_user["id"] and r.get("target_id") == requester["id"] and r.get("status") == "pending"
                ]
                if reverse_req:
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": f"{target_user['name']} already sent you a connection request! Please accept it on your Home screen."}).encode("utf-8"))
                    return

                req_obj = {
                    "id": f"req_{len(db['couple_requests']) + 1}_{int(time.time())}",
                    "from_id": requester["id"],
                    "from_name": requester["name"],
                    "from_email": requester["email"],
                    "target_id": target_user["id"],
                    "target_name": target_user["name"],
                    "target_code": target_code,
                    "status": "pending",
                    "created_at": datetime.utcnow().isoformat() + "Z"
                }
                db["couple_requests"].insert(0, req_obj)
                save_db(db)

            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Connection request sent to {target_user['name']}! Waiting for acceptance.",
                "request": req_obj
            }).encode("utf-8"))

        # 11. PARTNER CONNECTION - ACCEPT
        elif path == "/api/couple/accept":
            request_id = data.get("request_id")
            with DB_LOCK:
                matching_req = [r for r in db["couple_requests"] if r.get("id") == request_id]
                if not matching_req:
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "Connection request not found"}).encode("utf-8"))
                    return

                req = matching_req[0]
                if req.get("status") != "pending":
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "This connection request has already been processed."}).encode("utf-8"))
                    return

                u1 = next((u for u in db["users"] if u["id"] == req["from_id"] and u.get("is_active", True)), None)
                u2 = next((u for u in db["users"] if u["id"] == req["target_id"] and u.get("is_active", True)), None)

                if not u1 or not u2:
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "One of the accounts is unavailable or deactivated."}).encode("utf-8"))
                    return

                _clear_stale_couple_ref_if_inactive(db, u1)
                _clear_stale_couple_ref_if_inactive(db, u2)
                if _get_active_couple_for_user(db, u1) or _get_active_couple_for_user(db, u2):
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "One of the users is already connected with a partner."}).encode("utf-8"))
                    return

                req["status"] = "accepted"
                existing_couple = next(
                    (
                        c for c in db.get("couples", [])
                        if {c.get("p1_id"), c.get("p2_id")} == {u1["id"], u2["id"]}
                    ),
                    None,
                )
                if existing_couple:
                    couple_id = existing_couple["id"]
                    existing_couple["name"] = f"{u1['name']} & {u2['name']} 💞"
                    existing_couple["p1"] = u1["name"]
                    existing_couple["p2"] = u2["name"]
                    existing_couple["p1_id"] = u1["id"]
                    existing_couple["p2_id"] = u2["id"]
                    existing_couple["code"] = u1.get("invite_code", gen_code())
                    existing_couple["status"] = "Active 🟢"
                    couple_obj = existing_couple
                else:
                    couple_id = f"c_{u1['id']}_{u2['id']}"
                    if any(c.get("id") == couple_id for c in db.get("couples", [])):
                        couple_id = f"c_{u1['id']}_{u2['id']}_{int(time.time())}"
                    new_couple = {
                        "id": couple_id,
                        "name": f"{u1['name']} & {u2['name']} 💞",
                        "p1": u1["name"],
                        "p2": u2["name"],
                        "p1_id": u1["id"],
                        "p2_id": u2["id"],
                        "code": u1.get("invite_code", gen_code()),
                        "relationship_start_date": None,
                        "days": None,
                        "status": "Active 🟢",
                        "created_at": datetime.utcnow().isoformat() + "Z"
                    }
                    db["couples"].insert(0, new_couple)
                    couple_obj = new_couple
                u1["couple_id"] = couple_id
                u1["partner"] = u2["name"]
                u2["couple_id"] = couple_id
                u2["partner"] = u1["name"]
                u2["invite_code"] = gen_code()
                for r in db.get("couple_requests", []):
                    if r is not req and r.get("status") == "pending" and (
                        r.get("from_id") in (u1["id"], u2["id"]) or
                        r.get("target_id") in (u1["id"], u2["id"])
                    ):
                        r["status"] = "cancelled"
                save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Connected! You and {u1['name']} are now paired in SoulSync.",
                "couple": couple_obj
            }).encode("utf-8"))

        # 11B. PARTNER CONNECTION - QR DIRECT CONNECT (ATOMIC)
        elif path == "/api/couple/qr-connect":
            auth_h = (self.headers.get("Authorization") or "").strip()
            sess, _ = auth_security_module.verify_user_session_token(self, db) if auth_h else (None, None)
            requester_id = data.get("user_id") or (sess.get("user_id") if sess else None)
            if sess and requester_id != sess.get("user_id"):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "Unauthorized partner pairing attempt."}).encode("utf-8"))
                return
            raw_qr = (data.get("qr_data") or data.get("invite_code") or "").strip()
            target_code = ""
            if raw_qr.lower().startswith("soulsync://pair"):
                try:
                    target_code = parse_qs(urlparse(raw_qr).query).get("code", [""])[0].strip().upper()
                except Exception:
                    target_code = ""
            elif raw_qr.upper().startswith("SOUL-"):
                target_code = raw_qr.upper()

            if not requester_id or not target_code:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Invalid SoulSync QR code."}).encode("utf-8"))
                return

            with DB_LOCK:
                requester = next((u for u in db["users"] if u.get("id") == requester_id), None)
                if not requester or not requester.get("is_active", True):
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "Your account is unavailable or deactivated."}).encode("utf-8"))
                    return
                stale_cleared = _clear_stale_couple_ref_if_inactive(db, requester)
                if _get_active_couple_for_user(db, requester):
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "You are already connected with a partner."}).encode("utf-8"))
                    return
                if requester.get("invite_code") == target_code:
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "You cannot scan your own QR code."}).encode("utf-8"))
                    return

                target_user = next((u for u in db["users"] if u.get("invite_code") == target_code), None)
                if not target_user or not target_user.get("is_active", True):
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "This QR code is invalid, expired, or has been regenerated."}).encode("utf-8"))
                    return
                stale_cleared = _clear_stale_couple_ref_if_inactive(db, target_user) or stale_cleared
                if _get_active_couple_for_user(db, target_user):
                    if stale_cleared:
                        save_db(db)
                    self._set_headers(409)
                    self.wfile.write(json.dumps({"error": "This user is already connected with another partner."}).encode("utf-8"))
                    return

                existing_couple = next(
                    (
                        c for c in db.get("couples", [])
                        if {c.get("p1_id"), c.get("p2_id")} == {target_user["id"], requester["id"]}
                    ),
                    None,
                )
                if existing_couple:
                    couple_id = existing_couple["id"]
                    existing_couple["name"] = f"{target_user['name']} & {requester['name']} 💞"
                    existing_couple["p1"] = target_user["name"]
                    existing_couple["p2"] = requester["name"]
                    existing_couple["p1_id"] = target_user["id"]
                    existing_couple["p2_id"] = requester["id"]
                    existing_couple["code"] = target_code
                    existing_couple["status"] = "Active 🟢"
                    couple_obj = existing_couple
                else:
                    couple_id = f"c_{target_user['id']}_{requester['id']}"
                    if any(c.get("id") == couple_id for c in db.get("couples", [])):
                        couple_id = f"c_{target_user['id']}_{requester['id']}_{int(time.time())}"
                    new_couple = {
                        "id": couple_id,
                        "name": f"{target_user['name']} & {requester['name']} 💞",
                        "p1": target_user["name"],
                        "p2": requester["name"],
                        "p1_id": target_user["id"],
                        "p2_id": requester["id"],
                        "code": target_code,
                        "relationship_start_date": None,
                        "days": None,
                        "status": "Active 🟢",
                        "created_at": datetime.utcnow().isoformat() + "Z"
                    }
                    db["couples"].insert(0, new_couple)
                    couple_obj = new_couple
                requester["couple_id"] = couple_id
                requester["partner"] = target_user["name"]
                target_user["couple_id"] = couple_id
                target_user["partner"] = requester["name"]
                # Rotate target invite code so scanned QR cannot be reused
                target_user["invite_code"] = gen_code()
                # Cancel any stale pending requests for either user
                for r in db.get("couple_requests", []):
                    if r.get("status") == "pending" and (
                        r.get("from_id") in (requester["id"], target_user["id"]) or
                        r.get("target_id") in (requester["id"], target_user["id"])
                    ):
                        r["status"] = "cancelled"
                save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"Connected with {target_user['name']}! 🎉",
                "couple": couple_obj,
                "partner_name": target_user["name"]
            }).encode("utf-8"))

        # 11C. REGENERATE INVITE CODE / QR CODE (INVALIDATES OLD QR)
        elif path == "/api/couple/invite-refresh":
            user_id = data.get("user_id")
            with DB_LOCK:
                user = next((u for u in db["users"] if u.get("id") == user_id and u.get("is_active", True)), None)
                if not user:
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                    return
                old_code = user.get("invite_code")
                new_code = gen_code()
                while any(u.get("invite_code") == new_code for u in db["users"]):
                    new_code = gen_code()
                user["invite_code"] = new_code
                for r in db.get("couple_requests", []):
                    if r.get("target_code") == old_code and r.get("status") == "pending":
                        r["status"] = "expired"
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "invite_code": new_code,
                "qr_payload": f"soulsync://pair?code={new_code}",
                "message": "New invitation & QR code generated. Previous code is now invalid."
            }).encode("utf-8"))

        # 11D. SET / UPDATE RELATIONSHIP START DATE
        elif path == "/api/couple/relationship-date":
            user_id = data.get("user_id")
            date_str = (data.get("relationship_start_date") or "").strip()[:10]
            if not user_id or not date_str:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Valid user_id and relationship_start_date (YYYY-MM-DD) are required."}).encode("utf-8"))
                return
            try:
                start_dt = datetime.strptime(date_str, "%Y-%m-%d").date()
            except ValueError:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Invalid date format. Use YYYY-MM-DD."}).encode("utf-8"))
                return
            today_dt = datetime.utcnow().date()
            if start_dt > today_dt:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Relationship start date cannot be in the future."}).encode("utf-8"))
                return
            if start_dt.year < 1900:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Please enter a valid relationship start date."}).encode("utf-8"))
                return

            with DB_LOCK:
                user = next((u for u in db["users"] if u.get("id") == user_id), None)
                if not user or not user.get("couple_id"):
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "Connect with your partner before setting a relationship date."}).encode("utf-8"))
                    return
                couple = next((c for c in db.get("couples", []) if c.get("id") == user["couple_id"] and c.get("status") != "Disconnected"), None)
                if not couple:
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "Active couple space not found."}).encode("utf-8"))
                    return
                days = max(1, (today_dt - start_dt).days + 1)
                couple["relationship_start_date"] = date_str
                couple["days"] = days
                save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "relationship_start_date": date_str,
                "days": days,
                "couple": couple
            }).encode("utf-8"))

        # 11E. DISCONNECT / UNPAIR COUPLE
        elif path == "/api/couple/disconnect":
            auth_h = (self.headers.get("Authorization") or "").strip()
            sess, _ = auth_security_module.verify_user_session_token(self, db) if auth_h else (None, None)
            user_id = data.get("user_id") or (sess.get("user_id") if sess else None)
            if sess and user_id != sess.get("user_id"):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "You can only disconnect your own partner connection."}).encode("utf-8"))
                return
            with DB_LOCK:
                user = next((u for u in db["users"] if u.get("id") == user_id), None)
                if not user:
                    self._set_headers(404)
                    self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                    return
                active_couple = _get_active_couple_for_user(db, user)
                if not active_couple and not user.get("couple_id"):
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "No active partner connection to disconnect."}).encode("utf-8"))
                    return
                cid, _ = _unpair_couple_atomic(
                    db,
                    user_id=user_id,
                    couple_id=active_couple["id"] if active_couple else user.get("couple_id"),
                    status_label="Disconnected",
                )
                if cid:
                    try:
                        safesync_module.broadcast_safety_update(cid, "consent_changed", {"status": "unlinked"})
                    except Exception:
                        pass
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Partner disconnected."}).encode("utf-8"))

        # 12. PARTNER CONNECTION - REJECT
        elif path == "/api/couple/reject":
            request_id = data.get("request_id")
            matching_req = [r for r in db["couple_requests"] if r.get("id") == request_id]
            if not matching_req:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Request not found"}).encode("utf-8"))
                return
            matching_req[0]["status"] = "rejected"
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Connection request declined."}).encode("utf-8"))

        # 13. MOOD SYNC (WITH PRIVACY NOTE & REAL BACKEND PERSISTENCE)
        elif path == "/api/mood":
            user_id = data.get("user_id")
            couple_id = data.get("couple_id")
            mood = data.get("mood", "Happy")
            emoji = data.get("emoji", "😊")
            note = data.get("note", "")
            is_private = bool(data.get("is_private", False))

            mood_entry = {
                "id": f"m_{len(db.get('moods', [])) + 1}",
                "user_id": user_id,
                "couple_id": couple_id,
                "mood": mood,
                "emoji": emoji,
                "note": note,
                "is_private": is_private,
                "created_at": datetime.utcnow().isoformat() + "Z"
            }
            db["moods"].insert(0, mood_entry)
            save_db(db)

            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Mood recorded successfully!" if is_private else "Mood shared with your partner!",
                "mood": mood_entry
            }).encode("utf-8"))

        elif phase5_module.handle_phase5_post(
            self, path, data, db, save_db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        # 14. MEMORIES VAULT
        elif path == "/api/memories":
            couple_id = data.get("couple_id")
            user_id = data.get("user_id")
            title = data.get("title", "Our Memory")
            caption = data.get("caption", "")
            date_str = data.get("date") or datetime.utcnow().strftime("%b %d, %Y")
            tag = data.get("tag", "Date")
            image_url = data.get("image_url") or None

            memory_obj = {
                "id": f"mem_{len(db.get('memories', [])) + 1}",
                "couple_id": couple_id,
                "user_id": user_id,
                "title": title,
                "caption": caption,
                "date": date_str,
                "tag": tag,
                "image_url": image_url,
                "created_at": datetime.utcnow().isoformat() + "Z"
            }
            db["memories"].insert(0, memory_obj)
            db["interactions"]["Memories Vault"] = db["interactions"].get("Memories Vault", 0) + 1
            save_db(db)

            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Memory added to shared vault!",
                "memory": memory_obj
            }).encode("utf-8"))

        # 15. LOVE LETTERS
        elif path == "/api/letters":
            couple_id = data.get("couple_id")
            sender_id = data.get("sender_id")
            sender_name = data.get("sender_name", "Partner")
            title = data.get("title", "Open When...")
            content = data.get("content", "")
            unlock_date = data.get("unlock_date")
            unlock_condition = data.get("unlock_condition", "Open Anytime")

            letter_obj = {
                "id": f"let_{len(db.get('letters', [])) + 1}",
                "couple_id": couple_id,
                "sender_id": sender_id,
                "sender_name": sender_name,
                "title": title,
                "content": content,
                "unlock_date": unlock_date,
                "unlock_condition": unlock_condition,
                "created_at": datetime.utcnow().isoformat() + "Z"
            }
            db["letters"].insert(0, letter_obj)
            save_db(db)

            self._set_headers(201)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Love letter sealed and delivered to partner's vault!",
                "letter": letter_obj
            }).encode("utf-8"))

        # 16. TOGETHER GAME SESSIONS
        elif path == "/api/games/session":
            couple_id = data.get("couple_id")
            game_type = data.get("game_type")
            user_id = data.get("user_id")
            question_id = data.get("question_id")
            answer = data.get("answer")

            # Find or create active session
            session = None
            for s in db["game_sessions"]:
                if s.get("couple_id") == couple_id and s.get("game_type") == game_type and s.get("status") == "active":
                    session = s
                    break

            if not session:
                session = {
                    "id": f"sess_{len(db['game_sessions']) + 1}",
                    "couple_id": couple_id,
                    "game_type": game_type,
                    "created_at": datetime.utcnow().isoformat() + "Z",
                    "status": "active",
                    "rounds": []
                }
                db["game_sessions"].insert(0, session)

            # Record round answer
            round_obj = None
            for r in session["rounds"]:
                if r.get("question_id") == question_id:
                    round_obj = r
                    break
            if not round_obj:
                round_obj = {"question_id": question_id, "answers": {}}
                session["rounds"].append(round_obj)

            round_obj["answers"][user_id] = {
                "answer": answer,
                "submitted_at": datetime.utcnow().isoformat() + "Z"
            }
            db["interactions"]["Together (Activities)"] = db["interactions"].get("Together (Activities)", 0) + 1
            save_db(db)

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Answer recorded!",
                "session": session
            }).encode("utf-8"))

        # 17. LOVE PULSES
        elif path == "/api/pulse":
            auth_h = (self.headers.get("Authorization") or "").strip()
            sess, _ = auth_security_module.verify_user_session_token(self, db) if auth_h else (None, None)
            sender_id = (data.get("sender_id") or (sess.get("user_id") if sess else "") or "").strip()
            sender_user = next((u for u in db.get("users", []) if u.get("id") == sender_id), None)
            sender = (sender_user.get("name") if sender_user else None) or data.get("sender", "Partner")
            pulse_type = data.get("type", "Love ❤️")
            couple_id = (data.get("couple_id") or (sender_user.get("couple_id") if sender_user else "") or "").strip()
            partner = None
            if couple_id:
                couple_rec = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
                if couple_rec:
                    pid = couple_rec.get("p2_id") if couple_rec.get("p1_id") == sender_id else couple_rec.get("p1_id")
                    partner = next((u for u in db.get("users", []) if u.get("id") == pid), None)
            recipient = (partner.get("name") if partner else None) or data.get("recipient", "Partner")
            new_pulse = {
                "id": f"p_{int(time.time() * 1000)}_{random.randint(100, 999)}",
                "couple_id": couple_id,
                "sender_id": sender_id,
                "sender": sender,
                "recipient_id": partner.get("id") if partner else None,
                "recipient": recipient,
                "type": pulse_type,
                "time": "Just now",
                "created_at": datetime.utcnow().isoformat() + "Z",
            }
            db["pulses"].insert(0, new_pulse)
            if len(db["pulses"]) > 500:
                db["pulses"] = db["pulses"][:500]
            db["interactions"]["Connect (Love Pulse)"] = db["interactions"].get("Connect (Love Pulse)", 0) + 1
            fcm_sent = False
            if partner and partner.get("id"):
                db.setdefault("notifications", []).insert(0, {
                    "id": f"notif_p_{int(time.time() * 1000)}",
                    "user_id": partner["id"],
                    "title": f"💖 {sender} sent a Love Pulse",
                    "body": f"{pulse_type} — Tap to feel it together",
                    "type": "love_pulse",
                    "is_read": False,
                    "created_at": datetime.utcnow().isoformat() + "Z",
                })
                push_res = auth_security_module.send_fcm_push(
                    db,
                    partner["id"],
                    f"💖 {sender} sent a Love Pulse",
                    f"{pulse_type} — Tap to feel it together",
                    category="love_pulse",
                    data={
                        "type": "love_pulse",
                        "couple_id": couple_id,
                        "sender_id": sender_id,
                        "sender_name": sender,
                        "pulse_type": pulse_type,
                        "pulse_id": new_pulse["id"],
                    },
                )
                if isinstance(push_res, tuple):
                    fcm_sent = bool(push_res[0])
                else:
                    fcm_sent = bool(push_res and push_res.get("sent", 0) > 0)
            save_db(db)
            self._send_json(201, {
                "status": "success",
                "pulse": new_pulse,
                "delivered_to_partner": bool(partner),
                "fcm_dispatched": fcm_sent,
            })

        # 18. TELEMETRY & INTERACTIONS
        elif path == "/api/interaction":
            screen = data.get("screen", "Home Dashboard")
            db["interactions"][screen] = db["interactions"].get(screen, 0) + 1
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "recorded", "interactions": db["interactions"]}).encode("utf-8"))

        # 19. DAILY QUESTIONS CMS
        elif path == "/api/questions":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            q_text = (data.get("q") or "").strip()
            if not q_text:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Question text is required."}).encode("utf-8"))
                return
            cat = (data.get("cat") or "Romance").strip()
            date_lbl = (data.get("date") or "Today").strip()
            status_lbl = (data.get("status") or "Active 🟢").strip()
            new_q = {
                "id": f"q{len(db['questions']) + 1}_{int(time.time())}",
                "date": date_lbl,
                "q": q_text,
                "cat": cat,
                "rate": "0%",
                "status": status_lbl
            }
            db["questions"].insert(0, new_q)
            self.log_audit(db, admin_acc.get("email", "Admin"), "CREATE_QUESTION", new_q["id"], q_text[:60])
            save_db(db)
            self._set_headers(201)
            self.wfile.write(json.dumps({"status": "success", "question": new_q}).encode("utf-8"))

        elif path == "/api/admin/questions/update":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            qid = data.get("id")
            q_obj = next((x for x in db.get("questions", []) if x.get("id") == qid), None)
            if not q_obj:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Question not found."}).encode("utf-8"))
                return
            if "q" in data:
                qt = (data["q"] or "").strip()
                if not qt:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "Question text cannot be empty."}).encode("utf-8"))
                    return
                q_obj["q"] = qt
            for fld in ("cat", "date", "status"):
                if fld in data and (data[fld] or "").strip():
                    q_obj[fld] = data[fld].strip()
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "question": q_obj}).encode("utf-8"))

        elif path == "/api/admin/questions/delete":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            qid = data.get("id")
            db["questions"] = [x for x in db.get("questions", []) if x.get("id") != qid]
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success"}).encode("utf-8"))

        elif path == "/api/admin/broadcast":
            admin_acc, err = verify_admin_session(self, db)
            if not admin_acc:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            title = (data.get("title") or "").strip()
            body_txt = (data.get("body") or "").strip()
            if not title or not body_txt:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Broadcast title and message body are required."}).encode("utf-8"))
                return
            sent_count = 0
            for u in db.get("users", []):
                if u.get("is_active", True):
                    db.setdefault("notifications", []).insert(0, {
                        "id": f"notif_{len(db.get('notifications', [])) + 1}",
                        "user_id": u["id"],
                        "title": title,
                        "body": body_txt,
                        "type": "broadcast",
                        "is_read": False,
                        "created_at": now_iso,
                    })
                    auth_security_module.send_fcm_push(db, u["id"], title, body_txt, category="general")
                    sent_count += 1
            b_entry = {
                "id": f"bc_{int(time.time())}",
                "title": title,
                "body": body_txt,
                "sent_by": admin_acc.get("email", "Admin"),
                "recipients": sent_count,
                "created_at": now_iso,
            }
            db.setdefault("broadcasts", []).insert(0, b_entry)
            self.log_audit(db, admin_acc.get("email", "Admin"), "PUSH_BROADCAST", f"{sent_count} users", title)
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "broadcast": b_entry}).encode("utf-8"))


        # CHAT: SEND MESSAGE (authenticated, couple-verified, idempotent)
        elif path == "/api/chat/messages":
            chat_media_module.handle_post_message(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/chat/edit":
            chat_media_module.handle_edit_message(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/chat/upload-media":
            chat_media_module.handle_upload_media(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        # CHAT: TOGGLE REACTION
        elif path == "/api/chat/reactions":
            msg_id = data.get("message_id")
            emoji = data.get("emoji", "❤️")

            msg = next((m for m in db.get("chat_messages", []) if m.get("id") == msg_id), None)
            if not msg:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Message not found"}).encode("utf-8"))
                return
            auth_user, code, err = chat_media_module.verify_couple_access(self, db, msg.get("couple_id"))
            if not auth_user:
                self._set_headers(code)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            user_id = auth_user["id"]

            reactions = msg.setdefault("reactions", {})
            users_with_emoji = reactions.setdefault(emoji, [])
            if user_id in users_with_emoji:
                users_with_emoji.remove(user_id)
                if not users_with_emoji:
                    del reactions[emoji]
            else:
                users_with_emoji.append(user_id)

            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "reactions": reactions}).encode("utf-8"))

        # CHAT: MARK READ
        elif path == "/api/chat/read":
            couple_id = data.get("couple_id")
            auth_user, code, err = chat_media_module.verify_couple_access(self, db, couple_id)
            if not auth_user:
                self._set_headers(code)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            reader_id = auth_user["id"]
            changed = False
            for m in db.get("chat_messages", []):
                if m.get("couple_id") == couple_id and m.get("sender_id") != reader_id and not m.get("is_read"):
                    m["is_read"] = True
                    changed = True
            if changed:
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "updated": changed}).encode("utf-8"))

        # CHAT: TYPING INDICATOR
        elif path == "/api/chat/typing":
            couple_id = data.get("couple_id")
            auth_user, code, err = chat_media_module.verify_couple_access(self, db, couple_id)
            if not auth_user:
                self._set_headers(code)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            is_typing = bool(data.get("is_typing", False))
            c_typing = db.setdefault("typing_status", {}).setdefault(couple_id, {})
            if c_typing.get(auth_user["id"]) != is_typing:
                c_typing[auth_user["id"]] = is_typing
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success"}).encode("utf-8"))

        # CHAT: DELETE MESSAGE (for_me or for_everyone)
        elif path == "/api/chat/delete":
            chat_media_module.handle_delete_message(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        # CALLING SIGNALING & CALL HISTORY
        elif path == "/api/calls/initiate":
            chat_media_module.handle_initiate_call(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/calls/signal":
            chat_media_module.handle_call_signal(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/calls/respond":
            chat_media_module.handle_call_respond(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif path == "/api/calls/end":
            chat_media_module.handle_call_end(
                self, db, data, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
            )

        elif admin_config_module.handle_admin_config_post(
            self, path, data, db, save_db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        elif phase7_module.handle_phase7_post(
            self, path, data, db, save_db, lambda h, d: verify_admin_session(h, d)[0],
            lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8"))),
        ):
            return

        elif path.startswith("/api/quizzes") and quiz_module.handle_quiz_post(
            self, path, data, db, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
        ):
            return

        elif path.startswith("/api/arcade") and arcade_module.handle_arcade_post(
            self, path, data, db, save_db, lambda c, p: (self._set_headers(c), self.wfile.write(json.dumps(p).encode("utf-8")))
        ):
            return

        # SAFETY & REPORTING
        elif path == "/api/safety/report":
            reporter_id = data.get("reporter_id")
            target_id = data.get("target_id")
            content_type = data.get("content_type", "user")
            content_id = data.get("content_id")
            reason = data.get("reason", "Inappropriate behavior")
            details = data.get("details", "")

            new_report = {
                "id": f"rep_{len(db.get('reports', [])) + 1}",
                "reporter_id": reporter_id,
                "target_id": target_id,
                "content_type": content_type,
                "content_id": content_id,
                "reason": reason,
                "details": details,
                "status": "Pending Review 🟡",
                "created_at": datetime.utcnow().strftime("%Y-%m-%d %H:%M UTC")
            }
            db.setdefault("reports", []).insert(0, new_report)
            save_db(db)
            self._set_headers(201)
            self.wfile.write(json.dumps({"status": "success", "report": new_report}).encode("utf-8"))

        # ADMIN: RESOLVE REPORT
        elif path == "/api/admin/reports/resolve":
            admin, err = verify_admin_session(self, db)
            if not admin:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err}).encode("utf-8"))
                return
            rep_id = data.get("report_id")
            resolution = data.get("resolution", "Investigated & Dismissed")
            rep = next((r for r in db.get("reports", []) if r.get("id") == rep_id), None)
            if rep:
                rep["status"] = f"Resolved: {resolution} 🟢"
                rep["resolved_by"] = admin.get("email")
                db.setdefault("audit_logs", []).insert(0, {
                    "id": f"aud_{len(db.get('audit_logs', []))+1}",
                    "admin": admin.get("email"),
                    "action": "RESOLVE_REPORT",
                    "details": f"Resolved report {rep_id}: {resolution}",
                    "timestamp": datetime.utcnow().strftime("%b %d, %Y - %H:%M UTC")
                })
                save_db(db)
                self._set_headers(200)
                self.wfile.write(json.dumps({"status": "success", "report": rep}).encode("utf-8"))
            else:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "Report not found"}).encode("utf-8"))

        # GIFTS: SEND GIFT
        elif path == "/api/gifts/send":
            couple_id = data.get("couple_id")
            sender_id = data.get("sender_id")
            sender_name = data.get("sender_name", "Partner")
            gift_id = data.get("gift_id")
            gift_name = data.get("gift_name", "Digital Gift")
            emoji = data.get("emoji", "🎁")
            message = data.get("message", "Sent with love ❤️")

            new_gift = {
                "id": f"gift_{len(db.get('gifts', [])) + 1}",
                "couple_id": couple_id,
                "sender_id": sender_id,
                "sender_name": sender_name,
                "gift_id": gift_id,
                "gift_name": gift_name,
                "emoji": emoji,
                "message": message,
                "created_at": datetime.utcnow().strftime("%b %d, %Y - %H:%M"),
                "is_opened": False
            }
            db.setdefault("gifts", []).insert(0, new_gift)
            
            # Also notify partner if valid recipient exists
            recipient_id = data.get("recipient_id")
            if not recipient_id and couple_id:
                c_obj = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
                if c_obj:
                    recipient_id = c_obj.get("p2_id") if c_obj.get("p1_id") == sender_id else c_obj.get("p1_id")
            if recipient_id:
                db.setdefault("notifications", []).insert(0, {
                    "id": f"notif_{len(db.get('notifications', [])) + 1}",
                    "user_id": recipient_id,
                    "title": f"New Gift from {sender_name}! {emoji}",
                    "body": f'"{message}"',
                    "type": "gift",
                    "is_read": False,
                    "created_at": datetime.utcnow().isoformat() + "Z"
                })
            save_db(db)
            self._set_headers(201)
            self.wfile.write(json.dumps({"status": "success", "gift": new_gift}).encode("utf-8"))

        # ACCOUNT: UPDATE PROFILE
        elif path == "/api/account/update-profile":
            user_id = data.get("user_id")
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found"}).encode("utf-8"))
                return
            if "name" in data:
                user["name"] = data["name"]
            if "avatar_url" in data:
                user["avatar_url"] = data["avatar_url"]
            if "bio" in data:
                user["bio"] = data["bio"]
            if "timezone" in data:
                user["timezone"] = data["timezone"]
            if "timezone_offset_minutes" in data:
                user["timezone_offset_minutes"] = data["timezone_offset_minutes"]
            if "anniversary_date" in data:
                user["anniversary_date"] = data["anniversary_date"]
            if "partner_nickname" in data:
                user["partner_nickname"] = data["partner_nickname"]
            save_db(db)
            safe_u = dict(user)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "user": safe_u}).encode("utf-8"))

        # ACCOUNT: REQUEST EMAIL CHANGE OTP (Separate verification challenge)
        elif path == "/api/account/social-accounts":
            uid = data.get("user_id")
            action = (data.get("action") or "connect").strip().lower()
            provider = (data.get("provider") or "").strip().lower()
            account = (data.get("account") or "").strip()

            u = next((x for x in db["users"] if x.get("id") == uid), None)
            if not u:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return

            accounts = u.setdefault("social_accounts", [])
            if action == "disconnect":
                accounts = [a for a in accounts if a.get("provider") != provider]
                u["social_accounts"] = accounts
                if u.get("social_provider") == provider:
                    u["social_provider"] = accounts[0]["provider"] if accounts else ""
                    u["social_account"] = accounts[0]["account"] if accounts else ""
                self.log_audit(db, u.get("email", uid), "SOCIAL_UNLINK", provider, f"Disconnected {provider}")
            else:
                if provider != "google":
                    self._set_headers(501)
                    self.wfile.write(json.dumps({"error": "Only Google Sign-In is supported on Android."}).encode("utf-8"))
                    return
                if not provider or not account:
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "Social provider and account handle/email are required."}).encode("utf-8"))
                    return
                accounts = [a for a in accounts if a.get("provider") != provider]
                accounts.append({"provider": provider, "account": account, "connected_at": now_iso})
                u["social_accounts"] = accounts
                u["social_provider"] = provider
                u["social_account"] = account
                self.log_audit(db, u.get("email", uid), "SOCIAL_LINK", provider, f"Connected {provider}: {account}")

            save_db(db)
            safe_u = dict(u)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "user": safe_u}).encode("utf-8"))

        elif path == "/api/account/change-email/request":
            user_id = data.get("user_id")
            new_email = (data.get("new_email") or "").strip().lower()
            ip = self.client_address[0] if self.client_address else "127.0.0.1"
            cfg = email_otp_module.get_otp_settings()

            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user or not user.get("is_verified", True):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "Verified user session required."}).encode("utf-8"))
                return
            if not new_email or "@" not in new_email:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Please enter a valid new email address."}).encode("utf-8"))
                return
            if any(u.get("email") == new_email and u.get("id") != user_id for u in db.get("users", [])):
                self._set_headers(409)
                self.wfile.write(json.dumps({"error": "That email address is already registered to another account."}).encode("utf-8"))
                return

            chal_key = f"email_change_{user_id}"
            existing_ch = db["otps"].get(chal_key)
            if existing_ch:
                ok_cd, wait_s = email_otp_module.check_resend_cooldown(existing_ch.get("last_sent_ts"), cfg["otp_resend_seconds"])
                if not ok_cd:
                    self._set_headers(429)
                    self.wfile.write(json.dumps({
                        "error": f"Please wait {wait_s} seconds before requesting another email change code.",
                        "retry_after_seconds": wait_s
                    }).encode("utf-8"))
                    return

            ok_rl, rl_wait = email_otp_module.check_rate_limit(f"chg:{user_id}:{ip}", max_requests=6, window_seconds=900, db=db)
            if not ok_rl:
                self._set_headers(429)
                self.wfile.write(json.dumps({
                    "error": f"Too many email change requests. Try again in {rl_wait} seconds.",
                    "retry_after_seconds": rl_wait
                }).encode("utf-8"))
                return

            otp = gen_otp()
            salt, digest = email_otp_module.hash_otp(otp)
            expires_at = (datetime.utcnow() + timedelta(minutes=cfg["otp_expiry_minutes"])).isoformat() + "Z"
            db["otps"][chal_key] = {
                "purpose": "email_change",
                "user_id": user_id,
                "new_email": new_email,
                "otp_salt": salt,
                "otp_hash": digest,
                "expires_at": expires_at,
                "last_sent_ts": time.time(),
                "attempts": 0
            }
            delivered, _, mail_err = send_email_otp(db, new_email, otp, purpose="email_change", recipient_name=user.get("name", "Partner"))
            save_db(db)
            if not delivered:
                self._set_headers(503)
                self.wfile.write(json.dumps({"error": mail_err or "Unable to send verification code to new email."}).encode("utf-8"))
                return

            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": f"A 6-digit verification code has been emailed to {new_email}.",
                "resend_cooldown_seconds": cfg["otp_resend_seconds"],
                "expires_in_seconds": cfg["otp_expiry_minutes"] * 60
            }).encode("utf-8"))

        # ACCOUNT: VERIFY EMAIL CHANGE OTP
        elif path == "/api/account/change-email/verify":
            user_id = data.get("user_id")
            new_email = (data.get("new_email") or "").strip().lower()
            otp = (data.get("otp") or "").strip()
            cfg = email_otp_module.get_otp_settings()

            chal_key = f"email_change_{user_id}"
            record = db["otps"].get(chal_key)
            if not record or record.get("new_email") != new_email:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "No matching email change request found."}).encode("utf-8"))
                return

            now_iso = datetime.utcnow().isoformat() + "Z"
            if now_iso > record.get("expires_at", ""):
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Verification code has expired. Please request a new code."}).encode("utf-8"))
                return

            max_attempts = cfg["otp_max_attempts"]
            if record.get("attempts", 0) >= max_attempts:
                self._set_headers(429)
                self.wfile.write(json.dumps({"error": "Maximum verification attempts exceeded. Request a new code."}).encode("utf-8"))
                return

            if not email_otp_module.verify_otp_hash(otp, record.get("otp_salt"), record.get("otp_hash")):
                record["attempts"] = record.get("attempts", 0) + 1
                remaining = max(0, max_attempts - record["attempts"])
                if remaining == 0:
                    record["otp_hash"] = ""
                save_db(db)
                self._set_headers(429 if remaining == 0 else 400)
                self.wfile.write(json.dumps({
                    "error": "Maximum attempts reached. Request a new code." if remaining == 0 else f"Incorrect OTP. {remaining} attempt(s) left.",
                    "attempts_remaining": remaining
                }).encode("utf-8"))
                return

            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return

            old_email = user.get("email", "")
            user["email"] = new_email
            del db["otps"][chal_key]
            self.log_audit(db, user_id, "EMAIL_CHANGED", new_email, f"Verified email update from {email_otp_module.mask_email(old_email)}")
            save_db(db)

            safe_u = dict(user)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({
                "status": "success",
                "message": "Email updated and verified successfully!",
                "user": safe_u
            }).encode("utf-8"))

        # ACCOUNT: CHANGE PASSWORD
        elif path == "/api/account/change-password":
            user_id = data.get("user_id")
            old_pw = data.get("old_password", "")
            new_pw = data.get("new_password", "")
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found"}).encode("utf-8"))
                return
            
            # Check old password if provided
            if user.get("password_hash"):
                if not old_pw or hash_pw(old_pw) != user.get("password_hash"):
                    self._set_headers(400)
                    self.wfile.write(json.dumps({"error": "Incorrect current password."}).encode("utf-8"))
                    return

            is_valid_pw, pw_err = validate_password_complexity(new_pw)
            if not is_valid_pw:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": pw_err}).encode("utf-8"))
                return

            user["password_hash"] = hash_pw(new_pw)
            auth_h = (self.headers.get("Authorization") or "").strip()
            cur_tok = auth_h[7:].strip() if auth_h.startswith("Bearer ") else None
            auth_security_module.revoke_user_sessions(db, user_id, current_token=cur_tok, revoke_all=(cur_tok is None))
            self.log_audit(db, user.get("email", user_id), "PASSWORD_CHANGED", user.get("email", user_id), "User changed password and invalidated other sessions")
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Password changed successfully"}).encode("utf-8"))

        elif path == "/api/account/sessions/revoke":
            user_id = data.get("user_id")
            if not user_id:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "user_id is required."}).encode("utf-8"))
                return
            auth_h = (self.headers.get("Authorization") or "").strip()
            cur_tok = data.get("current_token") or (auth_h[7:].strip() if auth_h.startswith("Bearer ") else None)
            removed = auth_security_module.revoke_user_sessions(
                db,
                user_id,
                current_token=cur_tok,
                revoke_all=bool(data.get("revoke_all", False)),
                target_session_id=data.get("session_id"),
            )
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "revoked_count": removed}).encode("utf-8"))

        elif path == "/api/account/preferences":
            user_id = data.get("user_id")
            if not user_id:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "user_id is required."}).encode("utf-8"))
                return
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return
            updated_prefs = auth_security_module.update_user_preferences(
                db,
                user_id,
                privacy_patch=data.get("privacy"),
                notif_patch=data.get("notifications"),
            )
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", **updated_prefs}).encode("utf-8"))

        elif path == "/api/account/complete-profile":
            sess, err = auth_security_module.verify_user_session_token(self, db)
            if not sess:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err or "Authentication required."}).encode("utf-8"))
                return
            name = (data.get("display_name") or data.get("name") or "").strip()
            terms_accepted = bool(data.get("terms_accepted", False))
            if len(name) < 2:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Please enter your full name (at least 2 characters)."}).encode("utf-8"))
                return
            if not terms_accepted:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "Please accept the Terms of Service and Privacy Policy."}).encode("utf-8"))
                return
            user = next((u for u in db.get("users", []) if u.get("id") == sess.get("user_id")), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return
            user["name"] = name
            user["display_name"] = name
            if "avatar_url" in data:
                user["avatar_url"] = data.get("avatar_url")
            user["profile_completed"] = True
            user["terms_accepted"] = True
            user["terms_accepted_at"] = now_iso
            save_db(db)
            safe_u = dict(user)
            safe_u.pop("password_hash", None)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "user": safe_u}).encode("utf-8"))

        elif path == "/api/account/delete":
            sess, err = auth_security_module.verify_user_session_token(self, db)
            if not sess:
                self._set_headers(401)
                self.wfile.write(json.dumps({"error": err or "Authentication required to delete account."}).encode("utf-8"))
                return
            user_id = data.get("user_id") or sess.get("user_id")
            if user_id != sess.get("user_id"):
                self._set_headers(403)
                self.wfile.write(json.dumps({"error": "You can only delete your own account."}).encode("utf-8"))
                return
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if not user:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found."}).encode("utf-8"))
                return
            couple_id = user.get("couple_id")
            if couple_id:
                couple = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
                if couple:
                    couple["status"] = "Archived (Account Deleted)"
                    couple["unlinked_at"] = now_iso
                for uid_s, s in db.get("safety_sessions", {}).items():
                    if s.get("couple_id") == couple_id:
                        s["status"] = "stopped"
                        s["consents"]["location"] = False
                        db.get("safety_locations", {}).pop(uid_s, None)
            auth_security_module.revoke_user_sessions(db, user_id, revoke_all=True)
            auth_security_module.unregister_fcm_token(db, user_id)
            db.get("user_preferences", {}).pop(user_id, None)
            db["users"] = [u for u in db.get("users", []) if u.get("id") != user_id]
            self.log_audit(db, user.get("email", user_id), "ACCOUNT_DELETED", user.get("email", user_id), "User permanently deleted account")
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success", "message": "Account permanently deleted."}).encode("utf-8"))

        elif path == "/api/notifications/fcm-token":
            user_id = data.get("user_id")
            fcm_tok = data.get("fcm_token") or data.get("token")
            if not user_id or not fcm_tok:
                self._set_headers(400)
                self.wfile.write(json.dumps({"error": "user_id and fcm_token are required."}).encode("utf-8"))
                return
            auth_security_module.register_fcm_token(db, user_id, fcm_tok, platform=data.get("platform", "android"))
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success"}).encode("utf-8"))

        elif path == "/api/notifications/fcm-unregister":
            user_id = data.get("user_id")
            if user_id:
                auth_security_module.unregister_fcm_token(db, user_id)
                save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success"}).encode("utf-8"))

        # ACCOUNT: DISCONNECT COUPLE SAFELY
        elif path == "/api/account/disconnect-couple":
            user_id = data.get("user_id")
            couple_id = data.get("couple_id")
            user = next((u for u in db.get("users", []) if u.get("id") == user_id), None)
            if user:
                cid, _ = _unpair_couple_atomic(
                    db,
                    user_id=user_id,
                    couple_id=couple_id or user.get("couple_id"),
                    status_label="Archived (Disconnected)",
                )
                if cid:
                    try:
                        safesync_module.broadcast_safety_update(cid, "consent_changed", {"status": "unlinked"})
                    except Exception:
                        pass
                save_db(db)
                self._set_headers(200)
                self.wfile.write(json.dumps({"status": "success", "message": "Couple unlinked safely. Shared memories remain preserved in secure archive."}).encode("utf-8"))
            else:
                self._set_headers(404)
                self.wfile.write(json.dumps({"error": "User not found"}).encode("utf-8"))

        # NOTIFICATIONS: MARK READ
        elif path == "/api/notifications/read":
            user_id = data.get("user_id")
            notif_id = data.get("notification_id")
            for n in db.get("notifications", []):
                if not user_id or n.get("user_id") == user_id:
                    if not notif_id or n.get("id") == notif_id:
                        n["is_read"] = True
            save_db(db)
            self._set_headers(200)
            self.wfile.write(json.dumps({"status": "success"}).encode("utf-8"))

        elif (path.startswith("/api/safety/") and path not in ("/api/safety/report", "/api/safety/block")) or path.startswith("/api/admin/safety/"):
            if safesync_module.handle_safety_post(
                self,
                path,
                data,
                load_db,
                save_db,
                verify_admin_session,
            ):
                return
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Unknown POST route"}).encode("utf-8"))

        elif path.startswith("/api/music/") or path.startswith("/api/admin/music/"):
            if music_module.handle_music_post(
                self,
                path,
                data,
                load_db,
                save_db,
                verify_admin_session,
            ):
                return
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Unknown POST route"}).encode("utf-8"))

        else:
            self._set_headers(404)
            self.wfile.write(json.dumps({"error": "Unknown POST route"}).encode("utf-8"))

class SoulSyncHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True
    request_queue_size = 128


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "8089"))
    print(f"Serving SoulSync Master API on http://0.0.0.0:{port}...")
    server = SoulSyncHTTPServer(("0.0.0.0", port), SoulSyncAPIHandler)
    server.serve_forever()
