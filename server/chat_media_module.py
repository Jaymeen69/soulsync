import base64
import json
import random
import uuid
from datetime import datetime, timezone

import admin_config_module
import auth_security_module
import email_otp_module

MAX_IMAGE_BYTES = 650 * 1024  # 650 KB compressed image cap (₹0 storage protection)
MAX_AUDIO_BYTES = 1536 * 1024  # 1.5 MB voice note cap (₹0 storage protection)

ALLOWED_IMAGE_MIMES = {"image/jpeg", "image/jpg", "image/png", "image/webp"}
ALLOWED_AUDIO_MIMES = {
    "audio/m4a",
    "audio/x-m4a",
    "audio/mp4",
    "audio/aac",
    "audio/mpeg",
    "audio/mp3",
    "audio/webm",
    "audio/ogg",
}


def ensure_chat_db(db):
    db.setdefault("chat_messages", [])
    db.setdefault("chat_media", {})
    db.setdefault("calls", [])
    db.setdefault("typing_status", {})
    stats = db.setdefault("ops_stats", {})
    for k in (
        "total_messages",
        "image_messages",
        "voice_messages",
        "total_calls",
        "missed_calls",
        "failed_calls",
        "failed_uploads",
        "notifications_sent",
        "notifications_failed",
        "api_errors",
    ):
        stats.setdefault(k, 0)


def _now_iso():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def _extract_token(handler, query=None):
    auth_hdr = (handler.headers.get("Authorization") or "").strip()
    if auth_hdr.lower().startswith("bearer "):
        return auth_hdr[7:].strip()
    if query and "token" in query and query["token"]:
        return query["token"][0].strip()
    return ""


def verify_couple_access(handler, db, couple_id, query=None):
    """Strict token + active-session + active-user + couple-membership verification."""
    ensure_chat_db(db)
    auth_security_module.ensure_auth_security_db(db)
    token = _extract_token(handler, query=query)
    if not token:
        return None, 401, "Authentication required."
    sess = db.get("user_sessions", {}).get(token)
    if not sess or not sess.get("is_active", False):
        return None, 401, "Invalid or expired session."
    user = next((u for u in db.get("users", []) if u.get("id") == sess.get("user_id")), None)
    if not user:
        return None, 401, "User account not found."
    if user.get("is_deleted") or user.get("account_status") == "deleted":
        return None, 403, "Account is deactivated."
    user_couple = (user.get("couple_id") or "").strip()
    target_couple = (couple_id or "").strip()
    if not target_couple or not user_couple or user_couple != target_couple:
        return None, 403, "Unauthorized access to this conversation."
    sess["last_seen"] = _now_iso()
    return user, 200, None


def _partner_for(db, couple_id, user_id):
    return next(
        (
            u
            for u in db.get("users", [])
            if u.get("couple_id") == couple_id
            and u.get("id") != user_id
            and not u.get("is_deleted")
        ),
        None,
    )


def _send_partner_push(db, couple_id, sender, title, preview_body, data_payload):
    partner = _partner_for(db, couple_id, sender["id"])
    if not partner:
        return
    prefs = auth_security_module.get_user_preferences(db, partner["id"])
    show_preview = prefs.get("privacy", {}).get("show_message_preview", True)
    body = preview_body if show_preview else "You have a new private update in SoulSync."
    ok, _ = auth_security_module.send_fcm_push(
        db,
        partner["id"],
        title,
        body,
        category="chat",
        data=data_payload,
    )
    stats = db.setdefault("ops_stats", {})
    if ok:
        stats["notifications_sent"] = stats.get("notifications_sent", 0) + 1
    else:
        stats["notifications_failed"] = stats.get("notifications_failed", 0) + 1


def handle_get_messages(handler, db, query, send_json):
    couple_id = (query.get("couple_id", [""])[0] or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id, query=query)
    if not user:
        send_json(code, {"error": err})
        return

    search_query = (query.get("query", [""])[0] or "").strip().lower()
    before_id = (query.get("before", [""])[0] or "").strip()
    after_ts = (query.get("after", [""])[0] or "").strip()
    try:
        limit = max(1, min(100, int(query.get("limit", [50])[0])))
    except Exception:
        limit = 50

    uid = user["id"]
    msgs = [
        m
        for m in db.get("chat_messages", [])
        if m.get("couple_id") == couple_id and uid not in (m.get("deleted_for") or [])
    ]
    if search_query:
        msgs = [m for m in msgs if search_query in (m.get("content") or "").lower()]

    msgs.sort(key=lambda x: (x.get("created_at", ""), x.get("id", "")))

    # Mark partner's messages as delivered once partner fetches them
    delivered_changed = False
    for m in msgs:
        if m.get("sender_id") != uid and not m.get("delivered"):
            m["delivered"] = True
            delivered_changed = True
    if delivered_changed and callable(getattr(handler, "_mark_messages_delivered", None)):
        try:
            handler._mark_messages_delivered(couple_id, uid)
        except Exception:
            pass

    if after_ts:
        msgs = [m for m in msgs if (m.get("created_at") or "") > after_ts]
        has_more = False
        page = msgs[-limit:]
    elif before_id:
        idx = next((i for i, m in enumerate(msgs) if m.get("id") == before_id), None)
        slice_msgs = msgs[:idx] if idx is not None else msgs
        has_more = len(slice_msgs) > limit
        page = slice_msgs[-limit:]
    else:
        has_more = len(msgs) > limit
        page = msgs[-limit:]

    unread_count = sum(
        1 for m in msgs if m.get("sender_id") != uid and not m.get("is_read")
    )
    send_json(
        200,
        {
            "status": "success",
            "messages": page,
            "has_more": has_more,
            "unread_count": unread_count,
        },
    )


def handle_post_message(handler, db, data, save_db_fn, send_json):
    couple_id = (data.get("couple_id") or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id)
    if not user:
        send_json(code, {"error": err})
        return

    allowed, wait_s = email_otp_module.check_rate_limit(
        f"chat:{user['id']}", max_requests=45, window_seconds=60, db=db
    )
    if not allowed:
        send_json(429, {"error": f"Slow down a little. Try again in {wait_s}s."})
        return

    client_msg_id = (data.get("client_msg_id") or "").strip()
    if client_msg_id:
        existing = next(
            (
                m
                for m in db.get("chat_messages", [])
                if m.get("couple_id") == couple_id
                and m.get("sender_id") == user["id"]
                and m.get("client_msg_id") == client_msg_id
            ),
            None,
        )
        if existing:
            send_json(200, {"status": "success", "message": existing, "deduplicated": True})
            return

    content = (data.get("content") or "").strip()
    media_type = (data.get("media_type") or "text").strip()
    media_url = data.get("media_url")
    effect_id = (data.get("effect_id") or "").strip() or None
    voice_duration = data.get("voice_duration")

    if len(content) > 4000:
        send_json(400, {"error": "Message cannot exceed 4000 characters."})
        return
    if not content and not media_url and not effect_id:
        send_json(400, {"error": "Message content or media required."})
        return

    new_msg = {
        "id": f"msg_{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}_{uuid.uuid4().hex[:8]}",
        "client_msg_id": client_msg_id or None,
        "couple_id": couple_id,
        "sender_id": user["id"],
        "sender_name": user.get("display_name") or user.get("name") or "Partner",
        "content": content,
        "media_type": media_type,
        "media_url": media_url,
        "effect_id": effect_id,
        "voice_duration": voice_duration,
        "reply_to_id": data.get("reply_to_id"),
        "reply_preview": data.get("reply_preview"),
        "reactions": {},
        "is_read": False,
        "delivered": False,
        "deleted_for": [],
        "deleted_for_everyone": False,
        "edited_at": None,
        "created_at": _now_iso(),
    }
    db.setdefault("chat_messages", []).append(new_msg)

    stats = db.setdefault("ops_stats", {})
    stats["total_messages"] = stats.get("total_messages", 0) + 1
    if media_type == "image":
        stats["image_messages"] = stats.get("image_messages", 0) + 1
    elif media_type == "voice":
        stats["voice_messages"] = stats.get("voice_messages", 0) + 1

    # Record streak activity
    s_dict = db.setdefault("streaks", {}).setdefault(
        couple_id,
        {
            "couple_id": couple_id,
            "current_streak": 0,
            "longest_streak": 0,
            "freeze_tokens": 0,
            "last_active": datetime.now(timezone.utc).strftime("%Y-%m-%d"),
            "milestone": "Day 1 Spark ✨",
            "history": [],
        },
    )
    today_str = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    if today_str not in s_dict["history"]:
        s_dict["history"].append(today_str)
        s_dict["current_streak"] = s_dict.get("current_streak", 0) + 1
        if s_dict["current_streak"] > s_dict.get("longest_streak", 0):
            s_dict["longest_streak"] = s_dict["current_streak"]

    # Persist message FIRST — push notification failure must NEVER lose the message
    try:
        save_db_fn(db)
    except Exception:
        send_json(503, {"error": "Message could not be saved right now. Please retry."})
        return

    # Send single privacy-aware push notification (best-effort, non-blocking for persistence)
    try:
        sender_name = new_msg["sender_name"]
        if media_type == "image":
            preview = f"{sender_name} sent a photo"
        elif media_type == "voice":
            preview = f"{sender_name} sent a voice message"
        elif effect_id and not content:
            preview = f"{sender_name} sent a Love Effect ✨"
        else:
            preview = content[:100]
        _send_partner_push(
            db,
            couple_id,
            user,
            sender_name,
            preview,
            {
                "type": "chat_message",
                "couple_id": couple_id,
                "message_id": new_msg["id"],
                "effect_id": effect_id or "",
            },
        )
    except Exception:
        pass

    send_json(201, {"status": "success", "message": new_msg})


def handle_edit_message(handler, db, data, save_db_fn, send_json):
    msg_id = (data.get("message_id") or "").strip()
    new_content = (data.get("content") or "").strip()
    msg = next((m for m in db.get("chat_messages", []) if m.get("id") == msg_id), None)
    if not msg:
        send_json(404, {"error": "Message not found."})
        return
    user, code, err = verify_couple_access(handler, db, msg.get("couple_id"))
    if not user:
        send_json(code, {"error": err})
        return
    if msg.get("sender_id") != user["id"]:
        send_json(403, {"error": "You can only edit your own messages."})
        return
    if msg.get("deleted_for_everyone"):
        send_json(400, {"error": "Deleted messages cannot be edited."})
        return
    if not new_content or len(new_content) > 4000:
        send_json(400, {"error": "Valid message text (1-4000 chars) is required."})
        return

    msg["content"] = new_content
    msg["edited_at"] = _now_iso()
    save_db_fn(db)
    send_json(200, {"status": "success", "message": msg})


def handle_delete_message(handler, db, data, save_db_fn, send_json):
    msg_id = (data.get("message_id") or "").strip()
    mode = (data.get("mode") or "for_everyone").strip()
    msg = next((m for m in db.get("chat_messages", []) if m.get("id") == msg_id), None)
    if not msg:
        send_json(404, {"error": "Message not found."})
        return
    user, code, err = verify_couple_access(handler, db, msg.get("couple_id"))
    if not user:
        send_json(code, {"error": err})
        return

    if mode == "for_me":
        deleted_for = msg.setdefault("deleted_for", [])
        if user["id"] not in deleted_for:
            deleted_for.append(user["id"])
        save_db_fn(db)
        send_json(200, {"status": "success", "mode": "for_me", "message_id": msg_id})
        return

    if msg.get("sender_id") != user["id"]:
        send_json(403, {"error": "Only the sender can delete for everyone."})
        return

    media_url = msg.get("media_url") or ""
    if media_url.startswith("/api/chat/media/"):
        media_id = media_url.rsplit("/", 1)[-1]
        db.get("chat_media", {}).pop(media_id, None)

    msg["content"] = "This message was deleted"
    msg["media_type"] = "text"
    msg["media_url"] = None
    msg["voice_duration"] = None
    msg["deleted_for_everyone"] = True
    save_db_fn(db)
    send_json(200, {"status": "success", "mode": "for_everyone", "message": msg})


def handle_upload_media(handler, db, data, save_db_fn, send_json):
    couple_id = (data.get("couple_id") or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id)
    if not user:
        send_json(code, {"error": err})
        return

    stats = db.setdefault("ops_stats", {})
    media_type = (data.get("media_type") or "").strip().lower()
    mime_type = (data.get("mime_type") or "").strip().lower()
    raw_b64 = (data.get("data_base64") or "").strip()
    if "," in raw_b64 and raw_b64.startswith("data:"):
        raw_b64 = raw_b64.split(",", 1)[1].strip()

    if media_type == "image":
        if mime_type not in ALLOWED_IMAGE_MIMES:
            stats["failed_uploads"] = stats.get("failed_uploads", 0) + 1
            save_db_fn(db)
            send_json(400, {"error": "Unsupported image format. Use JPEG, PNG, or WebP."})
            return
        max_bytes = MAX_IMAGE_BYTES
    elif media_type == "voice":
        if mime_type not in ALLOWED_AUDIO_MIMES:
            stats["failed_uploads"] = stats.get("failed_uploads", 0) + 1
            save_db_fn(db)
            send_json(400, {"error": "Unsupported audio format."})
            return
        max_bytes = MAX_AUDIO_BYTES
    else:
        stats["failed_uploads"] = stats.get("failed_uploads", 0) + 1
        save_db_fn(db)
        send_json(400, {"error": "media_type must be 'image' or 'voice'."})
        return

    try:
        decoded = base64.b64decode(raw_b64, validate=True)
    except Exception:
        stats["failed_uploads"] = stats.get("failed_uploads", 0) + 1
        save_db_fn(db)
        send_json(400, {"error": "Invalid base64 media payload."})
        return

    if not decoded or len(decoded) > max_bytes:
        stats["failed_uploads"] = stats.get("failed_uploads", 0) + 1
        save_db_fn(db)
        limit_kb = max_bytes // 1024
        send_json(413, {"error": f"File too large. Maximum allowed is {limit_kb} KB."})
        return

    media_id = f"med_{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}_{random.randint(1000, 9999)}"
    db.setdefault("chat_media", {})[media_id] = {
        "id": media_id,
        "couple_id": couple_id,
        "uploader_id": user["id"],
        "media_type": media_type,
        "mime_type": mime_type,
        "size_bytes": len(decoded),
        "data_b64": base64.b64encode(decoded).decode("ascii"),
        "created_at": _now_iso(),
    }
    save_db_fn(db)
    send_json(
        201,
        {
            "status": "success",
            "media_id": media_id,
            "media_url": f"/api/chat/media/{media_id}",
            "size_bytes": len(decoded),
        },
    )


def handle_get_media(handler, db, media_id, query, send_json):
    ensure_chat_db(db)
    rec = db.get("chat_media", {}).get(media_id)
    if not rec:
        send_json(404, {"error": "Media not found."})
        return
    user, code, err = verify_couple_access(handler, db, rec.get("couple_id"), query=query)
    if not user:
        send_json(code, {"error": err})
        return

    raw = base64.b64decode(rec["data_b64"])
    handler.send_response(200)
    handler.send_header("Content-Type", rec.get("mime_type", "application/octet-stream"))
    handler.send_header("Content-Length", str(len(raw)))
    handler.send_header("Cache-Control", "private, max-age=86400")
    handler.send_header("Access-Control-Allow-Origin", "*")
    handler.end_headers()
    handler.wfile.write(raw)


def handle_initiate_call(handler, db, data, save_db_fn, send_json):
    couple_id = (data.get("couple_id") or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id)
    if not user:
        send_json(code, {"error": err})
        return

    call_type = (data.get("call_type") or "voice").strip().lower()
    if call_type not in ("voice", "video"):
        send_json(400, {"error": "call_type must be 'voice' or 'video'."})
        return
    if call_type == "video" and not admin_config_module.enforce_feature(db, "video_calling", send_json):
        return

    # Check simultaneous active call (glare / busy)
    active = next(
        (
            c
            for c in db.get("calls", [])
            if c.get("couple_id") == couple_id and c.get("status") in ("ringing", "connected")
        ),
        None,
    )
    if active:
        send_json(409, {"error": "A call is already active.", "active_call": active})
        return

    partner = _partner_for(db, couple_id, user["id"])
    if not partner:
        send_json(400, {"error": "No connected partner found."})
        return

    call_id = f"call_{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}_{random.randint(1000, 9999)}"
    call_rec = {
        "id": call_id,
        "couple_id": couple_id,
        "caller_id": user["id"],
        "caller_name": user.get("display_name") or user.get("name") or "Partner",
        "callee_id": partner["id"],
        "callee_name": partner.get("display_name") or partner.get("name") or "Partner",
        "call_type": call_type,
        "status": "ringing",
        "offer_sdp": data.get("offer_sdp"),
        "answer_sdp": None,
        "ice_caller": [],
        "ice_callee": [],
        "started_at": _now_iso(),
        "answered_at": None,
        "ended_at": None,
        "duration_seconds": 0,
    }
    db.setdefault("calls", []).append(call_rec)
    stats = db.setdefault("ops_stats", {})
    stats["total_calls"] = stats.get("total_calls", 0) + 1

    _send_partner_push(
        db,
        couple_id,
        user,
        f"Incoming {call_type.title()} Call",
        f"{call_rec['caller_name']} is calling you...",
        {"type": "incoming_call", "call_id": call_id, "call_type": call_type, "couple_id": couple_id},
    )
    save_db_fn(db)
    send_json(201, {"status": "success", "call": call_rec})


def handle_get_active_call(handler, db, query, send_json):
    couple_id = (query.get("couple_id", [""])[0] or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id, query=query)
    if not user:
        send_json(code, {"error": err})
        return
    active = next(
        (
            c
            for c in reversed(db.get("calls", []))
            if c.get("couple_id") == couple_id and c.get("status") in ("ringing", "connected")
        ),
        None,
    )
    send_json(200, {"status": "success", "call": active})


def handle_call_signal(handler, db, data, save_db_fn, send_json):
    call_id = (data.get("call_id") or "").strip()
    call_rec = next((c for c in db.get("calls", []) if c.get("id") == call_id), None)
    if not call_rec:
        send_json(404, {"error": "Call not found."})
        return
    user, code, err = verify_couple_access(handler, db, call_rec.get("couple_id"))
    if not user:
        send_json(code, {"error": err})
        return

    if data.get("offer_sdp"):
        call_rec["offer_sdp"] = data["offer_sdp"]
    if data.get("answer_sdp"):
        call_rec["answer_sdp"] = data["answer_sdp"]
    if data.get("ice_candidate"):
        target_key = "ice_caller" if user["id"] == call_rec.get("caller_id") else "ice_callee"
        call_rec.setdefault(target_key, []).append(data["ice_candidate"])

    save_db_fn(db)
    send_json(200, {"status": "success", "call": call_rec})


def handle_call_respond(handler, db, data, save_db_fn, send_json):
    call_id = (data.get("call_id") or "").strip()
    action = (data.get("action") or "").strip().lower()
    call_rec = next((c for c in db.get("calls", []) if c.get("id") == call_id), None)
    if not call_rec:
        send_json(404, {"error": "Call not found."})
        return
    user, code, err = verify_couple_access(handler, db, call_rec.get("couple_id"))
    if not user:
        send_json(code, {"error": err})
        return
    if action not in ("accept", "reject", "busy"):
        send_json(400, {"error": "action must be accept, reject, or busy."})
        return

    if action == "accept":
        call_rec["status"] = "connected"
        call_rec["answered_at"] = _now_iso()
        if data.get("answer_sdp"):
            call_rec["answer_sdp"] = data["answer_sdp"]
    else:
        call_rec["status"] = "rejected" if action == "reject" else "busy"
        call_rec["ended_at"] = _now_iso()

    save_db_fn(db)
    send_json(200, {"status": "success", "call": call_rec})


def handle_call_end(handler, db, data, save_db_fn, send_json):
    call_id = (data.get("call_id") or "").strip()
    reason = (data.get("reason") or "ended").strip().lower()
    call_rec = next((c for c in db.get("calls", []) if c.get("id") == call_id), None)
    if not call_rec:
        send_json(404, {"error": "Call not found."})
        return
    user, code, err = verify_couple_access(handler, db, call_rec.get("couple_id"))
    if not user:
        send_json(code, {"error": err})
        return

    stats = db.setdefault("ops_stats", {})
    was_connected = call_rec.get("status") == "connected" and call_rec.get("answered_at")
    ended_at = _now_iso()
    call_rec["ended_at"] = ended_at

    if reason == "failed":
        call_rec["status"] = "failed"
        stats["failed_calls"] = stats.get("failed_calls", 0) + 1
    elif not was_connected:
        call_rec["status"] = "missed"
        stats["missed_calls"] = stats.get("missed_calls", 0) + 1
        _send_partner_push(
            db,
            call_rec["couple_id"],
            user,
            "Missed Call",
            f"Missed {call_rec['call_type']} call from {call_rec['caller_name']}",
            {"type": "missed_call", "call_id": call_id, "couple_id": call_rec["couple_id"]},
        )
    else:
        call_rec["status"] = "ended"
        try:
            t1 = datetime.fromisoformat(call_rec["answered_at"].replace("Z", "+00:00"))
            t2 = datetime.fromisoformat(ended_at.replace("Z", "+00:00"))
            call_rec["duration_seconds"] = max(0, int((t2 - t1).total_seconds()))
        except Exception:
            call_rec["duration_seconds"] = 0

    save_db_fn(db)
    send_json(200, {"status": "success", "call": call_rec})


def handle_call_history(handler, db, query, send_json):
    couple_id = (query.get("couple_id", [""])[0] or "").strip()
    user, code, err = verify_couple_access(handler, db, couple_id, query=query)
    if not user:
        send_json(code, {"error": err})
        return
    history = [
        {
            "id": c.get("id"),
            "couple_id": c.get("couple_id"),
            "caller_id": c.get("caller_id"),
            "caller_name": c.get("caller_name"),
            "callee_id": c.get("callee_id"),
            "callee_name": c.get("callee_name"),
            "call_type": c.get("call_type"),
            "status": c.get("status"),
            "started_at": c.get("started_at"),
            "answered_at": c.get("answered_at"),
            "ended_at": c.get("ended_at"),
            "duration_seconds": c.get("duration_seconds", 0),
        }
        for c in reversed(db.get("calls", []))
        if c.get("couple_id") == couple_id
    ]
    send_json(200, {"status": "success", "calls": history[:50]})


def get_admin_ops_stats(db):
    """Aggregate operational counts only — NEVER exposes private content or media."""
    ensure_chat_db(db)
    stats = db.get("ops_stats", {})
    media_map = db.get("chat_media", {})
    storage_bytes = sum(int(m.get("size_bytes", 0)) for m in media_map.values())
    return {
        "total_messages": max(stats.get("total_messages", 0), len(db.get("chat_messages", []))),
        "image_messages": stats.get("image_messages", 0),
        "voice_messages": stats.get("voice_messages", 0),
        "total_calls": max(stats.get("total_calls", 0), len(db.get("calls", []))),
        "missed_calls": stats.get("missed_calls", 0),
        "failed_calls": stats.get("failed_calls", 0),
        "failed_uploads": stats.get("failed_uploads", 0),
        "media_items": len(media_map),
        "storage_bytes": storage_bytes,
        "notifications_sent": stats.get("notifications_sent", 0),
        "notifications_failed": stats.get("notifications_failed", 0),
        "api_errors": stats.get("api_errors", 0),
        "calling_note": "Zero-cost WebRTC P2P using public Google STUN + Render REST signaling (no paid TURN relay).",
    }
