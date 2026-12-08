import base64
import copy
import hashlib
import random
from datetime import datetime, timezone

import admin_config_module
import auth_security_module
import chat_media_module

ALLOWED_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp"}
MAX_COUPLE_STORAGE_BYTES = 250 * 1024 * 1024  # 250 MB conservative free-tier quota

# Injectable clock for deterministic boundary testing
_clock_override = None


def now_utc():
    if _clock_override is not None:
        return _clock_override()
    return datetime.now(timezone.utc)


def _now_iso():
    return now_utc().isoformat().replace("+00:00", "Z")


def _parse_iso(ts):
    if not ts:
        return None
    try:
        dt = datetime.fromisoformat(str(ts).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except Exception:
        return None


def ensure_phase5_db(db):
    db.setdefault("memories", [])
    db.setdefault("photo_albums", [])
    db.setdefault("timeline_events", [])
    db.setdefault("letters", [])
    db.setdefault("time_capsules", [])
    db.setdefault("sent_gifts", [])
    db.setdefault("surprise_boxes", [])
    db.setdefault("appreciations", [])
    db.setdefault("phase5_templates", [
        {"id": "tmpl_love_1", "kind": "letter", "title": "Midnight Starlight", "design": "starlight", "bg_color": "#2A183B", "active": True},
        {"id": "tmpl_love_2", "kind": "letter", "title": "Rose Parchment", "design": "parchment", "bg_color": "#4A153B", "active": True},
        {"id": "tmpl_surp_1", "kind": "surprise", "title": "Velvet Ribbon Box", "design": "velvet", "bg_color": "#6B1D4A", "active": True},
    ])
    db.setdefault("phase5_ops", {"failed_uploads": 0, "failed_scheduled_letters": 0, "storage_bytes": 0})


def _couple_storage_bytes(db, couple_id):
    total = 0
    for m in db.get("memories", []):
        if m.get("couple_id") == couple_id:
            total += int(m.get("media_bytes", 0))
    for a in db.get("photo_albums", []):
        if a.get("couple_id") == couple_id:
            total += sum(int(p.get("size_bytes", 0)) for p in (a.get("photos") or []))
    return total


def _validate_photo_payload(db, couple_id, photo_b64, filename="photo.jpg"):
    cfg = admin_config_module.get_public_app_config(db)["settings"]["memories"]
    max_kb = min(650, int(cfg.get("max_photo_kb", 650)))
    ext = "." + filename.rsplit(".", 1)[-1].lower() if "." in filename else ".jpg"
    if ext not in ALLOWED_IMAGE_EXTS:
        db["phase5_ops"]["failed_uploads"] += 1
        return None, f"Unsupported image format '{ext}'. Allowed: JPG, PNG, WebP."
    try:
        raw = base64.b64decode(photo_b64, validate=True)
    except Exception:
        db["phase5_ops"]["failed_uploads"] += 1
        return None, "Invalid base64 image data."
    if len(raw) > max_kb * 1024:
        db["phase5_ops"]["failed_uploads"] += 1
        return None, f"Image exceeds {max_kb} KB limit."
    if _couple_storage_bytes(db, couple_id) + len(raw) > MAX_COUPLE_STORAGE_BYTES:
        db["phase5_ops"]["failed_uploads"] += 1
        return None, "Couple storage quota reached (250 MB)."
    digest = hashlib.sha256(raw).hexdigest()[:20]
    return {"digest": digest, "size_bytes": len(raw), "ext": ext, "data_b64": photo_b64}, None


def process_scheduled_letters(db):
    """Idempotent DB-backed scheduled letter processor (safe for free-tier cold starts)."""
    ensure_phase5_db(db)
    cur = now_utc()
    delivered = 0
    for l in db["letters"]:
        if l.get("status") != "scheduled":
            continue
        due = _parse_iso(l.get("deliver_at_utc"))
        if not due or cur < due:
            continue
        # Check couple still connected
        couple_id = l.get("couple_id")
        couple = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
        if not couple:
            l["status"] = "failed"
            l["failure_reason"] = "Couple disconnected before scheduled delivery."
            db["phase5_ops"]["failed_scheduled_letters"] += 1
            continue
        l["status"] = "processing"
        # Deliver to recipient via DB persistence + FCM notification
        l["status"] = "sent"
        l["delivered_at"] = _now_iso()
        delivered += 1
        rid = l.get("recipient_id")
        if rid:
            auth_security_module.send_fcm_push(
                db, rid, "Scheduled Love Letter Delivered",
                f"You received a love letter: {l.get('title', 'For You')}",
                category="love_pulse",
                data={"type": "love_letter", "letter_id": l.get("id")},
            )
    return delivered


def _sanitize_capsule_for_viewer(cap, viewer_id):
    c_copy = copy.deepcopy(cap)
    unlock_dt = _parse_iso(c_copy.get("unlock_at_utc"))
    is_unlocked = unlock_dt is not None and now_utc() >= unlock_dt
    c_copy["is_unlocked"] = is_unlocked
    if is_unlocked:
        c_copy["seconds_remaining"] = 0
    else:
        c_copy["seconds_remaining"] = max(1, int((unlock_dt - now_utc()).total_seconds())) if unlock_dt else 999999
        # CRITICAL: Never send sealed content to clients before server unlock time!
        c_copy.pop("message", None)
        c_copy.pop("photos", None)
        c_copy.pop("memory_ids", None)
        c_copy.pop("letter_id", None)
        c_copy["sealed_content_hidden"] = True
    return c_copy


def _sanitize_surprise_for_viewer(box, viewer_id):
    b_copy = copy.deepcopy(box)
    is_creator = b_copy.get("sender_id") == viewer_id
    unlock_dt = _parse_iso(b_copy.get("unlock_at_utc"))
    time_ok = unlock_dt is None or now_utc() >= unlock_dt
    b_copy["can_open"] = time_ok
    if not is_creator and not b_copy.get("is_opened"):
        b_copy.pop("message", None)
        b_copy.pop("photo", None)
        b_copy.pop("gift_id", None)
        b_copy.pop("letter_id", None)
        b_copy["content_locked"] = True
    return b_copy


def handle_phase5_get(handler, path, query, db, verify_admin_fn, send_json):
    ensure_phase5_db(db)

    # 1. Admin Phase 5 Overview (strictly aggregate; zero private content)
    if path == "/api/admin/phase5/overview":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        total_bytes = sum(_couple_storage_bytes(db, c.get("id")) for c in db.get("couples", []))
        locked_caps = sum(1 for c in db["time_capsules"] if _parse_iso(c.get("unlock_at_utc")) and now_utc() < _parse_iso(c.get("unlock_at_utc")))
        send_json(200, {
            "status": "success",
            "overview": {
                "memories_count": len(db["memories"]),
                "albums_count": len(db["photo_albums"]),
                "letters_total": len(db["letters"]),
                "letters_scheduled": sum(1 for l in db["letters"] if l.get("status") == "scheduled"),
                "letters_failed": sum(1 for l in db["letters"] if l.get("status") == "failed"),
                "capsules_locked": locked_caps,
                "capsules_unlocked": len(db["time_capsules"]) - locked_caps,
                "gifts_sent": len(db["sent_gifts"]),
                "surprises_sent": len(db["surprise_boxes"]),
                "appreciations_sent": len(db["appreciations"]),
                "storage_bytes": total_bytes,
                "failed_uploads": db["phase5_ops"].get("failed_uploads", 0),
                "templates": db["phase5_templates"],
            },
        })
        return True

    # 2. Shared Memories (with search, category, filter, sort, pagination)
    if path == "/api/memories":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        uid = user["id"]
        flt = (query.get("filter", ["all"])[0] or "all").lower()
        cat = (query.get("category", [""])[0] or "").strip().casefold()
        q = (query.get("q", [""])[0] or "").strip().casefold()
        items = [
            m for m in db["memories"]
            if m.get("couple_id") == couple_id and (m.get("status", "published") == "published" or m.get("author_id") == uid)
        ]
        if flt == "mine":
            items = [m for m in items if m.get("author_id") == uid]
        elif flt == "partner":
            items = [m for m in items if m.get("author_id") != uid]
        elif flt == "favourites":
            items = [m for m in items if m.get("is_favourite")]
        elif flt == "drafts":
            items = [m for m in items if m.get("status") == "draft" and m.get("author_id") == uid]
        if cat:
            items = [m for m in items if (m.get("category") or "").casefold() == cat]
        if q:
            items = [
                m for m in items
                if q in (m.get("title") or "").casefold()
                or q in (m.get("description") or "").casefold()
                or any(q in str(t).casefold() for t in (m.get("tags") or []))
            ]
        sort_dir = (query.get("sort", ["desc"])[0] or "desc").lower()
        items.sort(key=lambda m: m.get("memory_date") or m.get("created_at") or "", reverse=(sort_dir != "asc"))
        send_json(200, {"status": "success", "memories": items})
        return True

    # 3. Memory Anniversary Reminders (leap-year safe)
    if path == "/api/memories/reminders":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        today = now_utc().date()
        on_this_day = []
        for m in db["memories"]:
            if m.get("couple_id") != couple_id or m.get("status") == "draft":
                continue
            d_str = (m.get("memory_date") or m.get("created_at") or "")[:10]
            try:
                md = datetime.strptime(d_str, "%Y-%m-%d").date()
            except Exception:
                continue
            if md.year < today.year:
                match = (md.month == today.month and md.day == today.day)
                # Leap-year Feb 29 observed on Feb 28 in non-leap years
                if not match and md.month == 2 and md.day == 29 and today.month == 2 and today.day == 28:
                    is_leap = (today.year % 4 == 0 and (today.year % 100 != 0 or today.year % 400 == 0))
                    match = not is_leap
                if match:
                    on_this_day.append({"memory_id": m["id"], "title": m.get("title"), "years_ago": today.year - md.year, "date": d_str})
        send_json(200, {"status": "success", "on_this_day": on_this_day})
        return True

    # 4. Photo Albums
    if path == "/api/albums":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        q = (query.get("q", [""])[0] or "").strip().casefold()
        albums = [a for a in db["photo_albums"] if a.get("couple_id") == couple_id]
        if q:
            albums = [a for a in albums if q in (a.get("name") or "").casefold()]
        send_json(200, {"status": "success", "albums": albums})
        return True

    # 5. Relationship Timeline
    if path == "/api/timeline":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        events = []
        couple = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
        if couple and couple.get("relationship_start_date"):
            events.append({"id": "rel_start", "kind": "relationship_start", "title": "Relationship Started", "date": couple["relationship_start_date"][:10]})
        pub_mems = [m for m in db["memories"] if m.get("couple_id") == couple_id and m.get("status", "published") == "published"]
        for m in pub_mems:
            events.append({"id": m["id"], "kind": "memory", "title": m.get("title"), "date": (m.get("memory_date") or m.get("created_at") or "")[:10]})
        for a in db["photo_albums"]:
            if a.get("couple_id") == couple_id:
                events.append({"id": a["id"], "kind": "album", "title": f"Album: {a.get('name')}", "date": (a.get("created_at") or "")[:10]})
        for ce in db["timeline_events"]:
            if ce.get("couple_id") == couple_id:
                events.append(ce)
        sort_dir = (query.get("sort", ["desc"])[0] or "desc").lower()
        events.sort(key=lambda e: e.get("date") or "", reverse=(sort_dir != "asc"))
        send_json(200, {"status": "success", "events": events})
        return True

    # 6. Love Letters (processes due scheduled letters idempotently)
    if path == "/api/letters":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        process_scheduled_letters(db)
        uid = user["id"]
        letters = [
            l for l in db["letters"]
            if l.get("couple_id") == couple_id and (
                l.get("sender_id") == uid or (l.get("recipient_id") == uid and l.get("status") == "sent")
            )
        ]
        send_json(200, {"status": "success", "letters": letters, "templates": [t for t in db["phase5_templates"] if t.get("kind") == "letter" and t.get("active")]})
        return True

    # 7. Time Capsules
    if path == "/api/capsules":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        caps = [_sanitize_capsule_for_viewer(c, user["id"]) for c in db["time_capsules"] if c.get("couple_id") == couple_id]
        send_json(200, {"status": "success", "capsules": caps})
        return True

    # 8. Virtual Gifts Catalog & History
    if path == "/api/gifts/catalog":
        cfg = admin_config_module.get_public_app_config(db)
        send_json(200, {"status": "success", "gifts": cfg["gifts"]})
        return True

    if path == "/api/gifts/history":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        gifts = [g for g in db["sent_gifts"] if g.get("couple_id") == couple_id]
        send_json(200, {"status": "success", "gifts": gifts})
        return True

    # 9. Surprise Boxes
    if path == "/api/surprises":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        boxes = [_sanitize_surprise_for_viewer(b, user["id"]) for b in db["surprise_boxes"] if b.get("couple_id") == couple_id]
        send_json(200, {"status": "success", "surprises": boxes})
        return True

    # 10. Appreciation Box
    if path == "/api/appreciations":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        apps = [a for a in db["appreciations"] if a.get("couple_id") == couple_id]
        send_json(200, {"status": "success", "appreciations": apps})
        return True

    return False


def handle_phase5_post(handler, path, data, db, save_db_fn, verify_admin_fn, send_json):
    ensure_phase5_db(db)

    # Admin templates management
    if path == "/api/admin/phase5/templates/upsert":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        title = (data.get("title") or "").strip()
        if not title:
            send_json(400, {"error": "Template title is required."})
            return True
        tid = (data.get("id") or "").strip() or f"tmpl_{random.randint(1000, 9999)}"
        rec = {
            "id": tid,
            "kind": (data.get("kind") or "letter").strip(),
            "title": title[:60],
            "design": (data.get("design") or "starlight").strip(),
            "bg_color": (data.get("bg_color") or "#2A183B").strip(),
            "active": bool(data.get("active", True)),
        }
        existing = next((t for t in db["phase5_templates"] if t.get("id") == tid), None)
        if existing:
            existing.update(rec)
        else:
            db["phase5_templates"].append(rec)
        admin_config_module.record_audit(db, admin.get("email"), "phase5_template_upsert", tid, title)
        save_db_fn(db)
        send_json(200, {"status": "success", "template": rec})
        return True

    # Shared Memories CRUD
    if path == "/api/memories":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        status = (data.get("status") or "published").strip().lower()
        if status == "published" and not title:
            send_json(400, {"error": "Memory title is required."})
            return True
        photos = []
        media_bytes = 0
        for p in (data.get("photos") or [])[:5]:
            if isinstance(p, dict) and p.get("data_b64"):
                vp, p_err = _validate_photo_payload(db, couple_id, p["data_b64"], p.get("filename", "mem.jpg"))
                if not vp:
                    save_db_fn(db)
                    send_json(400, {"error": p_err})
                    return True
                photos.append(vp)
                media_bytes += vp["size_bytes"]

        rec = {
            "id": f"mem_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "author_id": user["id"],
            "author_name": user.get("display_name") or user.get("name") or "Partner",
            "title": title or "Untitled Memory",
            "description": (data.get("description") or "").strip()[:2000],
            "memory_date": (data.get("memory_date") or _now_iso()[:10])[:10],
            "location": (data.get("location") or "").strip()[:120],
            "category": (data.get("category") or "Date").strip()[:40],
            "tags": [str(t).strip()[:30] for t in (data.get("tags") or []) if str(t).strip()][:10],
            "mood": (data.get("mood") or "").strip()[:30],
            "is_favourite": bool(data.get("is_favourite", False)),
            "status": status if status in ("draft", "published") else "published",
            "photos": photos,
            "media_bytes": media_bytes,
            "reactions": [],
            "comments": [],
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        db["memories"].insert(0, rec)
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if partner and rec["status"] == "published":
            auth_security_module.send_fcm_push(db, partner["id"], "New Shared Memory", f"{rec['author_name']} added '{rec['title']}'.", category="memories", data={"type": "memory", "id": rec["id"]})
        save_db_fn(db)
        send_json(201, {"status": "success", "memory": rec})
        return True

    if path == "/api/memories/update":
        mid = (data.get("memory_id") or "").strip()
        mem = next((m for m in db["memories"] if m.get("id") == mid), None)
        if not mem:
            send_json(404, {"error": "Memory not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, mem.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if mem.get("author_id") != user["id"] and "is_favourite" not in data:
            send_json(403, {"error": "Only the creator can edit memory details."})
            return True
        for f in ("title", "description", "memory_date", "location", "category", "mood", "is_favourite", "status", "tags"):
            if f in data:
                mem[f] = data[f]
        mem["updated_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "memory": mem})
        return True

    if path == "/api/memories/delete":
        mid = (data.get("memory_id") or "").strip()
        mem = next((m for m in db["memories"] if m.get("id") == mid), None)
        if not mem:
            send_json(404, {"error": "Memory not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, mem.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if mem.get("author_id") != user["id"]:
            send_json(403, {"error": "Only the memory creator can delete it."})
            return True
        db["memories"] = [m for m in db["memories"] if m.get("id") != mid]
        save_db_fn(db)
        send_json(200, {"status": "success"})
        return True

    if path == "/api/memories/react":
        mid = (data.get("memory_id") or "").strip()
        mem = next((m for m in db["memories"] if m.get("id") == mid), None)
        if not mem:
            send_json(404, {"error": "Memory not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, mem.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if data.get("comment"):
            mem.setdefault("comments", []).append({"user_id": user["id"], "text": str(data["comment"])[:300], "at": _now_iso()})
        if data.get("emoji"):
            mem.setdefault("reactions", []).append({"user_id": user["id"], "emoji": str(data["emoji"])[:10]})
        save_db_fn(db)
        send_json(200, {"status": "success", "memory": mem})
        return True

    # Photo Albums CRUD
    if path == "/api/albums/create":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        name = (data.get("name") or "").strip()
        if not name:
            send_json(400, {"error": "Album name is required."})
            return True
        alb = {
            "id": f"alb_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "creator_id": user["id"],
            "name": name[:80],
            "description": (data.get("description") or "").strip()[:300],
            "is_favourite": False,
            "photos": [],
            "created_at": _now_iso(),
        }
        db["photo_albums"].insert(0, alb)
        save_db_fn(db)
        send_json(201, {"status": "success", "album": alb})
        return True

    if path == "/api/albums/add-photo":
        aid = (data.get("album_id") or "").strip()
        alb = next((a for a in db["photo_albums"] if a.get("id") == aid), None)
        if not alb:
            send_json(404, {"error": "Album not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, alb.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        vp, p_err = _validate_photo_payload(db, alb["couple_id"], data.get("data_b64") or "", data.get("filename", "alb.jpg"))
        if not vp:
            save_db_fn(db)
            send_json(400, {"error": p_err})
            return True
        if any(p.get("digest") == vp["digest"] for p in alb["photos"]):
            send_json(409, {"error": "Duplicate photo already exists in this album."})
            return True
        vp["id"] = f"aph_{random.randint(1000, 9999)}"
        alb["photos"].append(vp)
        save_db_fn(db)
        send_json(200, {"status": "success", "album": alb})
        return True

    if path == "/api/timeline/event":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        date_str = (data.get("date") or "").strip()[:10]
        if not title or not date_str:
            send_json(400, {"error": "Event title and date are required."})
            return True
        ev = {"id": f"tev_{random.randint(1000, 9999)}", "couple_id": couple_id, "kind": "custom", "title": title[:100], "date": date_str, "created_by": user["id"]}
        db["timeline_events"].append(ev)
        save_db_fn(db)
        send_json(201, {"status": "success", "event": ev})
        return True

    # Love Letters (Draft, Send Now, Scheduled, Cancel, Read)
    if path == "/api/letters/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if not partner:
            send_json(400, {"error": "Connect with your partner to send love letters."})
            return True
        title = (data.get("title") or "").strip()
        body = (data.get("body") or "").strip()
        action = (data.get("action") or "send").strip().lower()  # draft | send | schedule
        if action in ("send", "schedule") and (not title or not body):
            send_json(400, {"error": "Letter title and body are required."})
            return True
        deliver_at = data.get("deliver_at_utc")
        if action == "schedule":
            due = _parse_iso(deliver_at)
            if not due or due <= now_utc():
                send_json(400, {"error": "Scheduled delivery date/time must be in the future (UTC)."})
                return True
        status = "draft" if action == "draft" else ("scheduled" if action == "schedule" else "sent")
        rec = {
            "id": (data.get("letter_id") or "").strip() or f"let_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "sender_id": user["id"],
            "sender_name": user.get("display_name") or user.get("name") or "Partner",
            "recipient_id": partner["id"],
            "title": title or "Untitled Letter",
            "body": body[:4000],
            "design": (data.get("design") or "starlight").strip(),
            "bg_color": (data.get("bg_color") or "#2A183B").strip(),
            "signature": (data.get("signature") or "").strip()[:80],
            "deliver_at_utc": deliver_at if status == "scheduled" else None,
            "timezone_offset_minutes": int(data.get("timezone_offset_minutes", 0)),
            "status": status,
            "is_read": False,
            "is_favourite": False,
            "created_at": _now_iso(),
            "delivered_at": _now_iso() if status == "sent" else None,
        }
        db["letters"] = [l for l in db["letters"] if l.get("id") != rec["id"]]
        db["letters"].insert(0, rec)
        if status == "sent":
            auth_security_module.send_fcm_push(db, partner["id"], "New Love Letter", f"{rec['sender_name']} sent you a love letter.", category="love_pulse", data={"type": "love_letter", "letter_id": rec["id"]})
        save_db_fn(db)
        send_json(201, {"status": "success", "letter": rec})
        return True

    if path == "/api/letters/cancel":
        lid = (data.get("letter_id") or "").strip()
        let = next((l for l in db["letters"] if l.get("id") == lid), None)
        if not let:
            send_json(404, {"error": "Letter not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, let.get("couple_id"))
        if not user or let.get("sender_id") != user["id"]:
            send_json(403, {"error": "Only the sender can cancel a scheduled letter."})
            return True
        if let.get("status") != "scheduled":
            send_json(409, {"error": "Only scheduled letters can be cancelled."})
            return True
        let["status"] = "cancelled"
        save_db_fn(db)
        send_json(200, {"status": "success", "letter": let})
        return True

    if path == "/api/letters/process-scheduled":
        count = process_scheduled_letters(db)
        save_db_fn(db)
        send_json(200, {"status": "success", "delivered_count": count})
        return True

    # Time Capsules
    if path == "/api/capsules/create":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        msg = (data.get("message") or "").strip()
        unlock_at = data.get("unlock_at_utc")
        udt = _parse_iso(unlock_at)
        if not title or not msg or not udt:
            send_json(400, {"error": "Capsule title, message, and valid unlock_at_utc are required."})
            return True
        if udt <= now_utc():
            send_json(400, {"error": "Unlock date/time must be in the future."})
            return True
        cap = {
            "id": f"cap_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "creator_id": user["id"],
            "creator_name": user.get("display_name") or user.get("name") or "Partner",
            "scope": (data.get("scope") or "shared").strip(),
            "title": title[:100],
            "description": (data.get("description") or "").strip()[:300],
            "message": msg[:4000],
            "unlock_at_utc": udt.isoformat().replace("+00:00", "Z"),
            "cover_design": (data.get("cover_design") or "luminescence").strip(),
            "created_at": _now_iso(),
        }
        db["time_capsules"].insert(0, cap)
        save_db_fn(db)
        send_json(201, {"status": "success", "capsule": _sanitize_capsule_for_viewer(cap, user["id"])})
        return True

    # Virtual Gifts (idempotent send + disabled check + open)
    if path == "/api/gifts/send":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if not partner:
            send_json(400, {"error": "Connect with your partner to send gifts."})
            return True
        req_id = (data.get("client_request_id") or "").strip()
        if req_id:
            dup = next((g for g in db["sent_gifts"] if g.get("client_request_id") == req_id), None)
            if dup:
                send_json(200, {"status": "success", "deduplicated": True, "gift": dup})
                return True
        gid = (data.get("gift_id") or "").strip()
        admin_config_module.ensure_admin_config_db(db)
        cat_item = next((g for g in db["gift_catalog"] if g.get("id") == gid), None)
        if not cat_item or not cat_item.get("enabled", True):
            send_json(400, {"error": "Selected gift is unavailable or disabled."})
            return True
        sent = {
            "id": f"sgift_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "gift_id": gid,
            "gift_name": cat_item["name"],
            "gift_emoji": cat_item.get("emoji", "🎁"),
            "sender_id": user["id"],
            "sender_name": user.get("display_name") or user.get("name") or "Partner",
            "recipient_id": partner["id"],
            "message": (data.get("message") or "").strip()[:300],
            "client_request_id": req_id,
            "is_opened": False,
            "sent_at": _now_iso(),
        }
        db["sent_gifts"].insert(0, sent)
        auth_security_module.send_fcm_push(db, partner["id"], f"{sent['gift_emoji']} Virtual Gift Received!", f"{sent['sender_name']} sent you a {sent['gift_name']}.", category="love_pulse")
        save_db_fn(db)
        send_json(201, {"status": "success", "gift": sent})
        return True

    if path == "/api/gifts/open":
        sgid = (data.get("sent_gift_id") or "").strip()
        g = next((x for x in db["sent_gifts"] if x.get("id") == sgid), None)
        if not g:
            send_json(404, {"error": "Gift record not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, g.get("couple_id"))
        if not user or g.get("recipient_id") != user["id"]:
            send_json(403, {"error": "Only the recipient can open this gift."})
            return True
        g["is_opened"] = True
        g["opened_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "gift": g})
        return True

    # Surprise Boxes
    if path == "/api/surprises/create":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        title = (data.get("title") or "").strip()
        msg = (data.get("message") or "").strip()
        if not partner or not title or not msg:
            send_json(400, {"error": "Partner connection, title, and message are required."})
            return True
        box = {
            "id": f"surp_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "sender_id": user["id"],
            "recipient_id": partner["id"],
            "title": title[:100],
            "message": msg[:1500],
            "gift_id": data.get("gift_id"),
            "unlock_at_utc": data.get("unlock_at_utc"),
            "design": (data.get("design") or "velvet").strip(),
            "is_opened": False,
            "created_at": _now_iso(),
        }
        db["surprise_boxes"].insert(0, box)
        save_db_fn(db)
        send_json(201, {"status": "success", "surprise": _sanitize_surprise_for_viewer(box, user["id"])})
        return True

    if path == "/api/surprises/open":
        bid = (data.get("surprise_id") or "").strip()
        box = next((b for b in db["surprise_boxes"] if b.get("id") == bid), None)
        if not box:
            send_json(404, {"error": "Surprise box not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, box.get("couple_id"))
        if not user or box.get("recipient_id") != user["id"]:
            send_json(403, {"error": "Only the recipient can open this surprise."})
            return True
        udt = _parse_iso(box.get("unlock_at_utc"))
        if udt and now_utc() < udt:
            send_json(403, {"error": "This surprise is locked until its reveal time."})
            return True
        box["is_opened"] = True
        box["opened_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "surprise": box})
        return True

    # Appreciation Box
    if path == "/api/appreciations/create":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        msg = (data.get("message") or "").strip()
        if not msg:
            send_json(400, {"error": "Appreciation message is required."})
            return True
        rec = {
            "id": f"app_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "sender_id": user["id"],
            "sender_name": user.get("display_name") or user.get("name") or "Partner",
            "category": (data.get("category") or "Gratitude").strip()[:40],
            "emoji": (data.get("emoji") or "💖").strip()[:8],
            "message": msg[:500],
            "is_favourite": False,
            "created_at": _now_iso(),
        }
        db["appreciations"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "appreciation": rec})
        return True

    return False
