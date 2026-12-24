"""
SoulSync Phase 1 — Authentication, Session Management, Google OAuth Verification,
Privacy/Notification Preferences, Account Deletion & FCM Push Dispatch.
"""

import json
import os
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone

try:
    from google.oauth2 import service_account
    from google.auth.transport.requests import Request as GoogleAuthRequest
    HAS_GOOGLE_AUTH = True
except ImportError:
    HAS_GOOGLE_AUTH = False


DEFAULT_PRIVACY_PREFS = {
    "show_online_status": True,
    "show_last_seen": True,
    "read_receipts": True,
    "share_mood": True,
    "share_location": True,
    "hide_notification_preview": False,
}

DEFAULT_NOTIF_PREFS = {
    "chat": True,
    "voice_messages": True,
    "calls": True,
    "love_pulse": True,
    "mood_sync": True,
    "daily_questions": True,
    "gifts": True,
    "letters": True,
    "reunion_anniversary": True,
    "safety_alerts": True,
    "sound": True,
    "vibration": True,
    "quiet_hours_enabled": False,
    "quiet_start": "23:00",
    "quiet_end": "07:00",
}


def _now_iso():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def ensure_auth_security_db(db):
    if "user_sessions" not in db or not isinstance(db["user_sessions"], dict):
        db["user_sessions"] = {}
    if "user_preferences" not in db or not isinstance(db["user_preferences"], dict):
        db["user_preferences"] = {}
    if "fcm_tokens" not in db or not isinstance(db["fcm_tokens"], dict):
        db["fcm_tokens"] = {}


def create_user_session(db, user, device_label="SoulSync Mobile App", ip_addr="unknown"):
    ensure_auth_security_db(db)
    token = "usr_tok_" + secrets.token_urlsafe(32)
    sess_id = "sess_" + secrets.token_hex(6)
    now = _now_iso()
    db["user_sessions"][token] = {
        "id": sess_id,
        "token": token,
        "user_id": user["id"],
        "device": (device_label or "SoulSync Mobile App")[:100],
        "ip": ip_addr,
        "is_active": True,
        "created_at": now,
        "last_seen": now,
    }
    # Keep at most 20 sessions per user
    user_tokens = [
        (t, s.get("created_at", ""))
        for t, s in db["user_sessions"].items()
        if s.get("user_id") == user["id"]
    ]
    if len(user_tokens) > 20:
        user_tokens.sort(key=lambda x: x[1])
        for old_tok, _ in user_tokens[: len(user_tokens) - 20]:
            db["user_sessions"].pop(old_tok, None)
    return token, db["user_sessions"][token]


def verify_user_session_token(handler, db, expected_user_id=None):
    ensure_auth_security_db(db)
    auth = (handler.headers.get("Authorization") or "").strip()
    token = auth[7:].strip() if auth.startswith("Bearer ") else ""
    if not token:
        return None, "Missing session token."
    sess = db["user_sessions"].get(token)
    if not sess or not sess.get("is_active", False):
        return None, "Your session has expired. Please sign in again."
    if expected_user_id and sess.get("user_id") != expected_user_id:
        return None, "Unauthorized session for this account."
    sess["last_seen"] = _now_iso()
    return sess, None


def get_user_sessions_list(db, user_id, current_token=None):
    ensure_auth_security_db(db)
    out = []
    for tok, s in db["user_sessions"].items():
        if s.get("user_id") == user_id and s.get("is_active", False):
            out.append({
                "id": s.get("id"),
                "device": s.get("device", "SoulSync Device"),
                "ip": s.get("ip", "unknown"),
                "is_current": bool(current_token and tok == current_token),
                "created_at": s.get("created_at"),
                "last_seen": s.get("last_seen"),
            })
    out.sort(key=lambda x: (not x["is_current"], x.get("last_seen") or ""), reverse=False)
    return out


def revoke_user_sessions(db, user_id, current_token=None, revoke_all=False, target_session_id=None):
    ensure_auth_security_db(db)
    removed = 0
    for tok in list(db["user_sessions"].keys()):
        s = db["user_sessions"][tok]
        if s.get("user_id") != user_id:
            continue
        if target_session_id and s.get("id") != target_session_id:
            continue
        if not revoke_all and not target_session_id and current_token and tok == current_token:
            continue
        db["user_sessions"].pop(tok, None)
        removed += 1
    return removed


def verify_google_id_token(id_token):
    """
    Validate a Google Sign-In ID token via Google's tokeninfo endpoint.
    Checks issuer, expiration, email_verified, and optional GOOGLE_OAUTH_CLIENT_ID audience.
    """
    tok = (id_token or "").strip()
    if not tok:
        raise ValueError("Genuine Google ID token is required.")

    url = "https://oauth2.googleapis.com/tokeninfo?id_token=" + urllib.parse.quote(tok, safe="")
    try:
        with urllib.request.urlopen(url, timeout=12) as resp:
            claims = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise ValueError("Invalid or expired Google credential.") from e
    except Exception as e:
        raise ValueError("Unable to verify Google credential right now.") from e

    iss = claims.get("iss", "")
    if iss not in ("accounts.google.com", "https://accounts.google.com"):
        raise ValueError("Untrusted Google token issuer.")

    exp = int(claims.get("exp") or 0)
    if exp <= int(time.time()):
        raise ValueError("Google credential has expired.")

    email_verified = str(claims.get("email_verified", "")).lower() == "true"
    email = (claims.get("email") or "").strip().lower()
    if not email or not email_verified:
        raise ValueError("Google account email is not verified.")

    allowed_aud = (
        os.environ.get("GOOGLE_OAUTH_CLIENT_ID")
        or "115913032385-sq6pok10g5nrojg7vdbkfthhfk2bh2e7.apps.googleusercontent.com"
    ).strip()
    if not allowed_aud or claims.get("aud") != allowed_aud:
        raise ValueError("Google token audience mismatch.")

    name = (claims.get("name") or email.split("@")[0]).strip()
    return {"email": email, "name": name, "sub": claims.get("sub", ""), "picture": claims.get("picture")}


def get_user_preferences(db, user_id):
    ensure_auth_security_db(db)
    raw = db["user_preferences"].get(user_id, {})
    privacy = dict(DEFAULT_PRIVACY_PREFS)
    privacy.update(raw.get("privacy") or {})
    notifications = dict(DEFAULT_NOTIF_PREFS)
    notifications.update(raw.get("notifications") or {})
    return {"privacy": privacy, "notifications": notifications}


def update_user_preferences(db, user_id, privacy_patch=None, notif_patch=None):
    ensure_auth_security_db(db)
    cur = get_user_preferences(db, user_id)
    if isinstance(privacy_patch, dict):
        for k in DEFAULT_PRIVACY_PREFS:
            if k in privacy_patch:
                cur["privacy"][k] = bool(privacy_patch[k])
    if isinstance(notif_patch, dict):
        for k, default_v in DEFAULT_NOTIF_PREFS.items():
            if k in notif_patch:
                cur["notifications"][k] = (
                    str(notif_patch[k])[:10] if isinstance(default_v, str) else bool(notif_patch[k])
                )
    cur["updated_at"] = _now_iso()
    db["user_preferences"][user_id] = cur
    return cur


def register_fcm_token(db, user_id, token, platform="android"):
    ensure_auth_security_db(db)
    clean_tok = (token or "").strip()
    if not clean_tok:
        return False
    db["fcm_tokens"][user_id] = {
        "user_id": user_id,
        "token": clean_tok,
        "platform": platform,
        "updated_at": _now_iso(),
    }
    return True


def unregister_fcm_token(db, user_id):
    ensure_auth_security_db(db)
    return db["fcm_tokens"].pop(user_id, None) is not None


def _is_quiet_hours_active(notif_prefs):
    if not notif_prefs.get("quiet_hours_enabled"):
        return False
    try:
        now_hhmm = datetime.now(timezone.utc).strftime("%H:%M")
        start = notif_prefs.get("quiet_start", "23:00")
        end = notif_prefs.get("quiet_end", "07:00")
        if start <= end:
            return start <= now_hhmm <= end
        return now_hhmm >= start or now_hhmm <= end
    except Exception:
        return False


def send_fcm_push(db, target_user_id, title, body, category="chat", data=None, is_emergency=False):
    """
    Dispatch a real FCM HTTP v1 notification on Firebase Spark (free) plan when
    FCM_SERVICE_ACCOUNT_JSON is configured. Respects user category & quiet hours preferences.
    """
    ensure_auth_security_db(db)
    tok_rec = db["fcm_tokens"].get(target_user_id)
    if not tok_rec or not tok_rec.get("token"):
        return False, "no_device_token"

    prefs = get_user_preferences(db, target_user_id)
    notif_prefs = prefs["notifications"]
    priv_prefs = prefs["privacy"]

    if not is_emergency:
        if category in notif_prefs and not notif_prefs.get(category, True):
            return False, "disabled_by_user_preference"
        if _is_quiet_hours_active(notif_prefs):
            return False, "suppressed_quiet_hours"

    display_body = "New private notification" if (priv_prefs.get("hide_notification_preview") and not is_emergency) else body

    sa_raw = (os.environ.get("FCM_SERVICE_ACCOUNT_JSON") or "").strip()
    if not sa_raw or not HAS_GOOGLE_AUTH:
        return False, "fcm_server_unconfigured"

    try:
        sa_info = json.loads(sa_raw)
        project_id = sa_info.get("project_id") or os.environ.get("FCM_PROJECT_ID", "")
        if not project_id:
            return False, "fcm_project_id_missing"
        creds = service_account.Credentials.from_service_account_info(
            sa_info,
            scopes=["https://www.googleapis.com/auth/firebase.messaging"],
        )
        creds.refresh(GoogleAuthRequest())
        fcm_url = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
        is_high_priority = is_emergency or category in ("love_pulse", "call", "incoming_call", "chat", "chat_message")
        channel_id = "soulsync_love_pulse" if category == "love_pulse" else "soulsync_alerts"
        payload = {
            "message": {
                "token": tok_rec["token"],
                "notification": {"title": title, "body": display_body},
                "data": {str(k): str(v) for k, v in (data or {}).items()},
                "android": {
                    "priority": "HIGH" if is_high_priority else "NORMAL",
                    "notification": {
                        "channel_id": channel_id,
                        "default_sound": bool(notif_prefs.get("sound", True)),
                        "default_vibrate_timings": bool(notif_prefs.get("vibration", True)),
                    },
                },
            }
        }
        req = urllib.request.Request(
            fcm_url,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {creds.token}",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            return resp.status == 200, "sent"
    except Exception as err:
        return False, f"fcm_error:{str(err)[:80]}"
