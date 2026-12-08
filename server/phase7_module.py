import copy
import random
from datetime import datetime, timedelta, timezone

import admin_config_module
import auth_security_module
import chat_media_module
import phase5_module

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


def ensure_phase7_db(db):
    db.setdefault("reunion_plans", [])
    db.setdefault("bucket_list_items", [])
    db.setdefault("our_little_world", {})  # couple_id -> customization dict
    db.setdefault("couple_calendar_events", [])
    db.setdefault("shared_todos", [])
    db.setdefault("relationship_goals", [])
    db.setdefault("daily_checkins", [])
    db.setdefault("couple_journals", [])
    db.setdefault("virtual_dates", [])
    db.setdefault("faqs", [
        {"id": "faq_1", "category": "Account & Pairing", "question": "How do we connect with an invitation code or QR?", "answer": "Open Home > Connect Partner, enter your partner's 6-character code or scan their QR code. Both partners must confirm.", "order": 1, "published": True},
        {"id": "faq_2", "category": "Privacy & Safety", "question": "Can administrators read our private chats, letters, or journal?", "answer": "No. Private chats, photos, GPS coordinates, love letters, journals, and custom quiz answers are strictly restricted from Admin APIs.", "order": 2, "published": True},
        {"id": "faq_3", "category": "Music & Games", "question": "Why does Listen Together require both phones to load YouTube?", "answer": "SoulSync uses the official YouTube player on each device independently to comply with YouTube policies.", "order": 3, "published": True},
    ])
    db.setdefault("support_tickets", [])


def _next_confirmed_reunion(db, couple_id):
    cur = now_utc()
    upcoming = []
    for r in db.get("reunion_plans", []):
        if r.get("couple_id") != couple_id or r.get("status") != "confirmed":
            continue
        mdt = _parse_iso(r.get("meeting_at_utc"))
        if mdt and mdt >= cur:
            upcoming.append((mdt, r))
    if not upcoming:
        return None
    upcoming.sort(key=lambda kv: kv[0])
    mdt, plan = upcoming[0]
    secs = max(0, int((mdt - cur).total_seconds()))
    return {
        "plan": plan,
        "seconds_remaining": secs,
        "days": secs // 86400,
        "hours": (secs % 86400) // 3600,
        "minutes": (secs % 3600) // 60,
        "seconds": secs % 60,
    }


def _compute_wrapped(db, couple_id, period="monthly", start_str=None, end_str=None):
    cur = now_utc()
    if period == "yearly":
        start_dt = cur - timedelta(days=365)
        end_dt = cur
    elif period == "custom" and start_str and end_str:
        start_dt = _parse_iso(start_str) or (cur - timedelta(days=30))
        end_dt = _parse_iso(end_str) or cur
    else:
        start_dt = cur - timedelta(days=30)
        end_dt = cur

    def _in_range(ts):
        dt = _parse_iso(ts)
        return dt is not None and start_dt <= dt <= end_dt

    couple = next((c for c in db.get("couples", []) if c.get("id") == couple_id), None)
    days_together = 0
    if couple and couple.get("relationship_start_date"):
        rs = _parse_iso(couple["relationship_start_date"][:10] + "T00:00:00Z")
        if rs:
            days_together = max(1, (cur.date() - rs.date()).days + 1)

    msgs = sum(1 for m in db.get("chat_messages", []) if m.get("couple_id") == couple_id and _in_range(m.get("created_at")))
    calls = [c for c in db.get("call_sessions", []) if c.get("couple_id") == couple_id and _in_range(c.get("created_at"))]
    mems = sum(1 for m in db.get("memories", []) if m.get("couple_id") == couple_id and m.get("status", "published") == "published" and _in_range(m.get("created_at")))
    games = sum(1 for g in db.get("arcade_sessions", []) if g.get("couple_id") == couple_id and g.get("status") == "completed" and _in_range(g.get("created_at")))
    q_atts = [q for q in db.get("quiz_attempts", []) if q.get("couple_id") == couple_id and _in_range(q.get("submitted_at"))]
    avg_q = round(sum(float(a.get("percentage", 0)) for a in q_atts) / len(q_atts), 1) if q_atts else None
    pulses = sum(1 for p in db.get("pulses", []) if p.get("couple_id") == couple_id and _in_range(p.get("created_at")))
    gifts = sum(1 for g in db.get("sent_gifts", []) if g.get("couple_id") == couple_id and _in_range(g.get("sent_at")))
    letters = sum(1 for l in db.get("letters", []) if l.get("couple_id") == couple_id and l.get("status") == "sent" and _in_range(l.get("created_at")))
    bucket_done = sum(1 for b in db.get("bucket_list_items", []) if b.get("couple_id") == couple_id and b.get("completed") and _in_range(b.get("completed_at") or b.get("created_at")))
    music_sess = sum(1 for s in db.get("music_session_history", []) if s.get("couple_id") == couple_id and _in_range(s.get("started_at") or s.get("created_at")))
    streak = max((int(st.get("longest_streak", 0)) for st in db.get("streaks", {}).values() if st.get("couple_id") == couple_id), default=0)

    return {
        "period": period,
        "start_utc": start_dt.isoformat().replace("+00:00", "Z"),
        "end_utc": end_dt.isoformat().replace("+00:00", "Z"),
        "metrics": {
            "days_together": days_together,
            "messages_exchanged": msgs,
            "calls_count": len(calls),
            "memories_created": mems,
            "games_played": games,
            "quizzes_completed": len(q_atts),
            "average_quiz_score": avg_q,
            "love_pulses_exchanged": pulses,
            "gifts_exchanged": gifts,
            "love_letters_sent": letters,
            "listening_sessions": music_sess,
            "bucket_list_completed": bucket_done,
            "longest_streak": streak,
        },
        "disclaimer": "Generated strictly from recorded SoulSync activity logs.",
    }


def handle_phase7_get(handler, path, query, db, verify_admin_fn, send_json):
    ensure_phase7_db(db)

    # Admin Phase 7 Overview (strictly aggregate; zero private couple data)
    if path == "/api/admin/phase7/overview":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        send_json(200, {
            "status": "success",
            "overview": {
                "reunions_total": len(db["reunion_plans"]),
                "reunions_confirmed": sum(1 for r in db["reunion_plans"] if r.get("status") == "confirmed"),
                "bucket_list_total": len(db["bucket_list_items"]),
                "bucket_list_completed": sum(1 for b in db["bucket_list_items"] if b.get("completed")),
                "calendar_events_total": len(db["couple_calendar_events"]),
                "todos_total": len(db["shared_todos"]),
                "todos_completed": sum(1 for t in db["shared_todos"] if t.get("completed")),
                "goals_total": len(db["relationship_goals"]),
                "checkins_total": len(db["daily_checkins"]),
                "journals_total": len(db["couple_journals"]),
                "virtual_dates_total": len(db["virtual_dates"]),
                "faqs_published": sum(1 for f in db["faqs"] if f.get("published")),
                "tickets_open": sum(1 for t in db["support_tickets"] if t.get("status") in ("Open", "In Progress")),
                "tickets_resolved": sum(1 for t in db["support_tickets"] if t.get("status") in ("Resolved", "Closed")),
            },
        })
        return True

    if path == "/api/admin/support/tickets":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        st_f = (query.get("status", [""])[0] or "").strip()
        items = db["support_tickets"]
        if st_f:
            items = [t for t in items if t.get("status") == st_f]
        send_json(200, {"status": "success", "tickets": items})
        return True

    if path == "/api/faqs":
        q = (query.get("q", [""])[0] or "").strip().casefold()
        cat = (query.get("category", [""])[0] or "").strip().casefold()
        include_all = bool(query.get("admin", [""])[0])
        if include_all and not verify_admin_fn(handler, db):
            send_json(401, {"error": "Admin authentication required."})
            return True
        items = [f for f in db["faqs"] if include_all or f.get("published", True)]
        if cat:
            items = [f for f in items if (f.get("category") or "").casefold() == cat]
        if q:
            items = [f for f in items if q in (f.get("question") or "").casefold() or q in (f.get("answer") or "").casefold()]
        items.sort(key=lambda x: int(x.get("order", 99)))
        send_json(200, {"status": "success", "faqs": items})
        return True

    if path == "/api/support/tickets":
        user, err = auth_security_module.verify_user_session_token(handler, db)
        if not user:
            send_json(401, {"error": err or "Authentication required."})
            return True
        mine = [t for t in db["support_tickets"] if t.get("user_id") == user["id"]]
        send_json(200, {"status": "success", "tickets": mine})
        return True

    # Couple-scoped GETs
    couple_id = (query.get("couple_id", [""])[0] or "").strip()
    if path in ("/api/reunions", "/api/countdown", "/api/bucket-list", "/api/our-world", "/api/wrapped", "/api/calendar", "/api/todos", "/api/goals", "/api/checkins", "/api/journal", "/api/virtual-dates"):
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        uid = user["id"]

        if path == "/api/reunions":
            plans = [r for r in db["reunion_plans"] if r.get("couple_id") == couple_id]
            send_json(200, {"status": "success", "reunions": plans, "next_countdown": _next_confirmed_reunion(db, couple_id)})
            return True

        if path == "/api/countdown":
            send_json(200, {"status": "success", "countdown": _next_confirmed_reunion(db, couple_id)})
            return True

        if path == "/api/bucket-list":
            items = [b for b in db["bucket_list_items"] if b.get("couple_id") == couple_id]
            done = sum(1 for b in items if b.get("completed"))
            pct = round((done / len(items)) * 100) if items else 0
            send_json(200, {"status": "success", "items": items, "completion_pct": pct, "completed_count": done, "total_count": len(items)})
            return True

        if path == "/api/our-world":
            couple = next((c for c in db.get("couples", []) if c.get("id") == couple_id), {})
            custom = db["our_little_world"].get(couple_id) or {"couple_name": "Our Little World", "motto": "Always & Forever", "theme": "luminescence"}
            fav_mems = [m for m in db.get("memories", []) if m.get("couple_id") == couple_id and m.get("is_favourite")][:5]
            b_items = [b for b in db["bucket_list_items"] if b.get("couple_id") == couple_id]
            b_pct = round((sum(1 for b in b_items if b.get("completed")) / len(b_items)) * 100) if b_items else 0
            send_json(200, {
                "status": "success",
                "world": {
                    **custom,
                    "relationship_start_date": couple.get("relationship_start_date"),
                    "next_meeting": _next_confirmed_reunion(db, couple_id),
                    "favourite_memories": fav_mems,
                    "bucket_list_pct": b_pct,
                    "goals_count": sum(1 for g in db["relationship_goals"] if g.get("couple_id") == couple_id),
                },
            })
            return True

        if path == "/api/wrapped":
            period = (query.get("period", ["monthly"])[0] or "monthly").lower()
            s = query.get("start", [""])[0]
            e = query.get("end", [""])[0]
            send_json(200, {"status": "success", "wrapped": _compute_wrapped(db, couple_id, period, s, e)})
            return True

        if path == "/api/calendar":
            events = [copy.deepcopy(ev) for ev in db["couple_calendar_events"] if ev.get("couple_id") == couple_id]
            for r in db["reunion_plans"]:
                if r.get("couple_id") == couple_id and r.get("status") == "confirmed":
                    events.append({"id": f"cal_r_{r['id']}", "title": f"Reunion: {r['title']}", "category": "Reunion", "start_date": (r.get("meeting_at_utc") or "")[:10], "source": "reunion"})
            for vd in db["virtual_dates"]:
                if vd.get("couple_id") == couple_id and vd.get("status") == "confirmed":
                    events.append({"id": f"cal_vd_{vd['id']}", "title": f"Virtual Date: {vd['title']}", "category": "Virtual Date", "start_date": (vd.get("scheduled_at_utc") or "")[:10], "source": "virtual_date"})
            events.sort(key=lambda x: x.get("start_date") or "")
            send_json(200, {"status": "success", "events": events})
            return True

        if path == "/api/todos":
            todos = [t for t in db["shared_todos"] if t.get("couple_id") == couple_id]
            today_str = now_utc().date().isoformat()
            for t in todos:
                t["is_overdue"] = (not t.get("completed")) and bool(t.get("due_date")) and str(t["due_date"])[:10] < today_str
            send_json(200, {"status": "success", "todos": todos})
            return True

        if path == "/api/goals":
            goals = [g for g in db["relationship_goals"] if g.get("couple_id") == couple_id]
            send_json(200, {"status": "success", "goals": goals})
            return True

        if path == "/api/checkins":
            items = [c for c in db["daily_checkins"] if c.get("couple_id") == couple_id and (c.get("user_id") == uid or c.get("share_with_partner"))]
            send_json(200, {"status": "success", "checkins": items})
            return True

        if path == "/api/journal":
            entries = [
                j for j in db["couple_journals"]
                if j.get("couple_id") == couple_id and (j.get("status") == "published" or j.get("author_id") == uid)
            ]
            send_json(200, {"status": "success", "entries": entries})
            return True

        if path == "/api/virtual-dates":
            dates = [v for v in db["virtual_dates"] if v.get("couple_id") == couple_id]
            send_json(200, {"status": "success", "virtual_dates": dates})
            return True

    return False


def handle_phase7_post(handler, path, data, db, save_db_fn, verify_admin_fn, send_json):
    ensure_phase7_db(db)

    # Admin FAQ & Support Ticket Management
    if path == "/api/admin/faqs/upsert":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        q = (data.get("question") or "").strip()
        a = (data.get("answer") or "").strip()
        if not q or not a:
            send_json(400, {"error": "FAQ question and answer are required."})
            return True
        fid = (data.get("id") or "").strip() or f"faq_{random.randint(1000, 9999)}"
        rec = {"id": fid, "category": (data.get("category") or "General").strip(), "question": q[:200], "answer": a[:1000], "order": int(data.get("order", 10)), "published": bool(data.get("published", True))}
        ex = next((f for f in db["faqs"] if f.get("id") == fid), None)
        if ex:
            ex.update(rec)
        else:
            db["faqs"].append(rec)
        admin_config_module.record_audit(db, admin.get("email"), "faq_upsert", fid, q[:60])
        save_db_fn(db)
        send_json(200, {"status": "success", "faq": rec})
        return True

    if path == "/api/admin/support/tickets/update":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        tid = (data.get("ticket_id") or "").strip()
        t = next((x for x in db["support_tickets"] if x.get("id") == tid), None)
        if not t:
            send_json(404, {"error": "Support ticket not found."})
            return True
        if data.get("status") in ("Open", "In Progress", "Awaiting User Response", "Resolved", "Closed"):
            t["status"] = data["status"]
        if data.get("reply"):
            t.setdefault("replies", []).append({"sender": admin.get("email") or "Support", "role": "admin", "message": str(data["reply"])[:1000], "at": _now_iso()})
            auth_security_module.send_fcm_push(db, t["user_id"], "Support Ticket Update", f"Reply on: {t['subject']}", category="system")
        t["updated_at"] = _now_iso()
        admin_config_module.record_audit(db, admin.get("email"), "support_ticket_update", tid, t["status"])
        save_db_fn(db)
        send_json(200, {"status": "success", "ticket": t})
        return True

    # User Support Ticket Create & Reply
    if path == "/api/support/tickets/create":
        user, err = auth_security_module.verify_user_session_token(handler, db)
        if not user:
            send_json(401, {"error": err or "Authentication required."})
            return True
        subj = (data.get("subject") or "").strip()
        desc = (data.get("description") or "").strip()
        if not subj or not desc:
            send_json(400, {"error": "Subject and description are required."})
            return True
        rec = {
            "id": f"tkt_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "user_id": user["id"],
            "user_email": user.get("email"),
            "subject": subj[:120],
            "category": (data.get("category") or "General").strip()[:40],
            "description": desc[:2000],
            "app_version": (data.get("app_version") or "1.4.0").strip()[:30],
            "device_info": (data.get("device_info") or "").strip()[:120],
            "status": "Open",
            "replies": [],
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        db["support_tickets"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "ticket": rec})
        return True

    # Reunion Planner
    if path == "/api/reunions/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        meeting_at = data.get("meeting_at_utc")
        mdt = _parse_iso(meeting_at)
        if not title or not mdt:
            send_json(400, {"error": "Plan title and valid meeting_at_utc are required."})
            return True
        if mdt <= now_utc():
            send_json(400, {"error": "Meeting date and time must be in the future."})
            return True
        action = (data.get("action") or "propose").strip().lower()
        status = "draft" if action == "draft" else "pending_confirmation"
        rec = {
            "id": (data.get("plan_id") or "").strip() or f"reu_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "creator_id": user["id"],
            "title": title[:100],
            "meeting_at_utc": mdt.isoformat().replace("+00:00", "Z"),
            "timezone_offset_minutes": int(data.get("timezone_offset_minutes", 0)),
            "location": (data.get("location") or "").strip()[:150],
            "description": (data.get("description") or "").strip()[:500],
            "travel_details": (data.get("travel_details") or "").strip()[:300],
            "budget_estimate": (data.get("budget_estimate") or "").strip()[:60],
            "checklist": list(data.get("checklist") or [])[:20],
            "status": status,
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        db["reunion_plans"] = [r for r in db["reunion_plans"] if r.get("id") != rec["id"]]
        db["reunion_plans"].insert(0, rec)
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if partner and status == "pending_confirmation":
            auth_security_module.send_fcm_push(db, partner["id"], "Reunion Plan Proposed!", f"Confirm '{rec['title']}'", category="reunion_anniversary")
        save_db_fn(db)
        send_json(201, {"status": "success", "reunion": rec})
        return True

    if path == "/api/reunions/respond":
        pid = (data.get("plan_id") or "").strip()
        action = (data.get("action") or "").strip().lower()  # confirm | cancel | complete
        plan = next((r for r in db["reunion_plans"] if r.get("id") == pid), None)
        if not plan:
            send_json(404, {"error": "Reunion plan not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, plan.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if action == "confirm":
            if plan.get("creator_id") == user["id"]:
                send_json(403, {"error": "Partner confirmation is required."})
                return True
            plan["status"] = "confirmed"
            plan["confirmed_by"] = user["id"]
        elif action in ("cancel", "complete"):
            plan["status"] = "cancelled" if action == "cancel" else "completed"
        else:
            send_json(400, {"error": "Unsupported reunion action."})
            return True
        plan["updated_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "reunion": plan})
        return True

    # Shared Bucket List
    if path == "/api/bucket-list/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        if not title:
            send_json(400, {"error": "Bucket list title is required."})
            return True
        bid = (data.get("id") or "").strip() or f"bkt_{int(now_utc().timestamp())}_{random.randint(100, 999)}"
        rec = {
            "id": bid,
            "couple_id": couple_id,
            "creator_id": user["id"],
            "title": title[:100],
            "description": (data.get("description") or "").strip()[:500],
            "category": (data.get("category") or "Travel").strip()[:40],
            "priority": (data.get("priority") or "Medium").strip(),
            "target_date": (data.get("target_date") or "").strip()[:10],
            "location": (data.get("location") or "").strip()[:120],
            "is_favourite": bool(data.get("is_favourite", False)),
            "completed": bool(data.get("completed", False)),
            "linked_memory_id": data.get("linked_memory_id"),
            "completed_at": _now_iso() if data.get("completed") else None,
            "created_at": _now_iso(),
        }
        ex = next((b for b in db["bucket_list_items"] if b.get("id") == bid), None)
        if ex:
            ex.update(rec)
        else:
            db["bucket_list_items"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "item": rec})
        return True

    if path == "/api/bucket-list/toggle":
        bid = (data.get("id") or "").strip()
        item = next((b for b in db["bucket_list_items"] if b.get("id") == bid), None)
        if not item:
            send_json(404, {"error": "Bucket list item not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, item.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        item["completed"] = not bool(item.get("completed"))
        item["completed_at"] = _now_iso() if item["completed"] else None
        if data.get("linked_memory_id"):
            item["linked_memory_id"] = data["linked_memory_id"]
        save_db_fn(db)
        send_json(200, {"status": "success", "item": item})
        return True

    # Our Little World Customization
    if path == "/api/our-world/customize":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        cur_w = db["our_little_world"].setdefault(couple_id, {"couple_name": "Our Little World", "motto": "Always & Forever", "theme": "luminescence"})
        for f in ("couple_name", "motto", "theme"):
            if data.get(f):
                cur_w[f] = str(data[f]).strip()[:100]
        cur_w["updated_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "world": cur_w})
        return True

    # Couple Calendar
    if path == "/api/calendar/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        sdate = (data.get("start_date") or "").strip()[:10]
        edate = (data.get("end_date") or sdate).strip()[:10]
        if not title or not sdate:
            send_json(400, {"error": "Event title and start_date are required."})
            return True
        if edate < sdate:
            send_json(400, {"error": "End date cannot be earlier than start date."})
            return True
        ev = {
            "id": (data.get("id") or "").strip() or f"cal_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "creator_id": user["id"],
            "title": title[:100],
            "category": (data.get("category") or "Important Date").strip()[:40],
            "start_date": sdate,
            "end_date": edate,
            "all_day": bool(data.get("all_day", True)),
            "location": (data.get("location") or "").strip()[:120],
            "recurring": (data.get("recurring") or "none").strip(),
            "created_at": _now_iso(),
        }
        db["couple_calendar_events"] = [e for e in db["couple_calendar_events"] if e.get("id") != ev["id"]]
        db["couple_calendar_events"].insert(0, ev)
        save_db_fn(db)
        send_json(201, {"status": "success", "event": ev})
        return True

    # Shared To-Do List
    if path == "/api/todos/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        req_id = (data.get("client_request_id") or "").strip()
        if req_id:
            dup = next((t for t in db["shared_todos"] if t.get("client_request_id") == req_id), None)
            if dup:
                send_json(200, {"status": "success", "deduplicated": True, "todo": dup})
                return True
        title = (data.get("title") or "").strip()
        if not title:
            send_json(400, {"error": "Task title is required."})
            return True
        tid = (data.get("id") or "").strip() or f"todo_{int(now_utc().timestamp())}_{random.randint(100, 999)}"
        rec = {
            "id": tid,
            "couple_id": couple_id,
            "creator_id": user["id"],
            "assigned_to": data.get("assigned_to"),
            "title": title[:120],
            "due_date": (data.get("due_date") or "").strip()[:10],
            "priority": (data.get("priority") or "Medium").strip(),
            "category": (data.get("category") or "General").strip(),
            "completed": bool(data.get("completed", False)),
            "client_request_id": req_id,
            "created_at": _now_iso(),
        }
        db["shared_todos"] = [t for t in db["shared_todos"] if t.get("id") != tid]
        db["shared_todos"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "todo": rec})
        return True

    if path == "/api/todos/toggle":
        tid = (data.get("id") or "").strip()
        t = next((x for x in db["shared_todos"] if x.get("id") == tid), None)
        if not t:
            send_json(404, {"error": "Task not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, t.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        t["completed"] = not bool(t.get("completed"))
        save_db_fn(db)
        send_json(200, {"status": "success", "todo": t})
        return True

    # Relationship Goals
    if path == "/api/goals/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        target_val = max(1, int(data.get("target_value", 100)))
        progress = int(data.get("progress", 0))
        if not title:
            send_json(400, {"error": "Goal title is required."})
            return True
        if progress < 0 or progress > target_val:
            send_json(400, {"error": f"Progress must be between 0 and {target_val}."})
            return True
        gid = (data.get("id") or "").strip() or f"goal_{int(now_utc().timestamp())}_{random.randint(100, 999)}"
        pct = round((progress / target_val) * 100)
        rec = {
            "id": gid,
            "couple_id": couple_id,
            "creator_id": user["id"],
            "title": title[:100],
            "category": (data.get("category") or "Relationship").strip()[:40],
            "target_value": target_val,
            "progress": progress,
            "completion_pct": pct,
            "completed": pct == 100,
            "created_at": _now_iso(),
        }
        db["relationship_goals"] = [g for g in db["relationship_goals"] if g.get("id") != gid]
        db["relationship_goals"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "goal": rec})
        return True

    # Daily Check-In (prevents duplicate daily streak increment)
    if path == "/api/checkins/submit":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        today_str = now_utc().date().isoformat()
        dup = next((c for c in db["daily_checkins"] if c.get("couple_id") == couple_id and c.get("user_id") == user["id"] and c.get("date") == today_str), None)
        if dup:
            send_json(409, {"error": "Daily check-in already submitted today."})
            return True
        rec = {
            "id": f"chk_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "user_id": user["id"],
            "date": today_str,
            "mood": (data.get("mood") or "Happy").strip()[:40],
            "day_rating": (data.get("day_rating") or "Good").strip()[:40],
            "note": (data.get("note") or "").strip()[:500],
            "gratitude": (data.get("gratitude") or "").strip()[:300],
            "share_with_partner": bool(data.get("share_with_partner", True)),
            "created_at": _now_iso(),
        }
        db["daily_checkins"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "checkin": rec})
        return True

    # Couple Journal (private drafts never exposed to partner)
    if path == "/api/journal/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        body = (data.get("body") or "").strip()
        status = (data.get("status") or "published").strip().lower()
        if status == "published" and (not title or not body):
            send_json(400, {"error": "Journal title and entry are required."})
            return True
        jid = (data.get("id") or "").strip() or f"jrn_{int(now_utc().timestamp())}_{random.randint(100, 999)}"
        rec = {
            "id": jid,
            "couple_id": couple_id,
            "author_id": user["id"],
            "title": title or "Untitled Entry",
            "body": body[:4000],
            "entry_date": (data.get("entry_date") or _now_iso()[:10])[:10],
            "mood": (data.get("mood") or "").strip()[:30],
            "status": status if status in ("draft", "published") else "published",
            "is_favourite": bool(data.get("is_favourite", False)),
            "created_at": _now_iso(),
        }
        db["couple_journals"] = [j for j in db["couple_journals"] if j.get("id") != jid]
        db["couple_journals"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "entry": rec})
        return True

    # Virtual Date Planner
    if path == "/api/virtual-dates/upsert":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        title = (data.get("title") or "").strip()
        sdt = _parse_iso(data.get("scheduled_at_utc"))
        if not title or not sdt or sdt <= now_utc():
            send_json(400, {"error": "Virtual date title and future scheduled_at_utc are required."})
            return True
        rec = {
            "id": (data.get("id") or "").strip() or f"vdt_{int(now_utc().timestamp())}_{random.randint(100, 999)}",
            "couple_id": couple_id,
            "creator_id": user["id"],
            "title": title[:100],
            "category": (data.get("category") or "Listen Together").strip()[:50],
            "scheduled_at_utc": sdt.isoformat().replace("+00:00", "Z"),
            "status": "pending_confirmation",
            "created_at": _now_iso(),
        }
        db["virtual_dates"] = [v for v in db["virtual_dates"] if v.get("id") != rec["id"]]
        db["virtual_dates"].insert(0, rec)
        save_db_fn(db)
        send_json(201, {"status": "success", "virtual_date": rec})
        return True

    if path == "/api/virtual-dates/respond":
        vid = (data.get("id") or "").strip()
        action = (data.get("action") or "").strip().lower()
        vd = next((v for v in db["virtual_dates"] if v.get("id") == vid), None)
        if not vd:
            send_json(404, {"error": "Virtual date not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, vd.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        vd["status"] = "confirmed" if action == "accept" else ("declined" if action == "decline" else "completed")
        save_db_fn(db)
        send_json(200, {"status": "success", "virtual_date": vd})
        return True

    return False
