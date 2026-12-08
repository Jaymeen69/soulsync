import copy
import random
from datetime import datetime, timezone

import auth_security_module
import chat_media_module
import admin_config_module

MIN_QUESTIONS = 1
MAX_QUESTIONS = 50
MAX_TITLE_LEN = 100
MAX_Q_TEXT_LEN = 500
MAX_OPT_LEN = 200
MAX_HINT_LEN = 250
MAX_EXP_LEN = 500


def ensure_quiz_db(db):
    db.setdefault("custom_quizzes", [])
    db.setdefault("quiz_attempts", [])
    stats = db.setdefault("arcade_ops_stats", {})
    stats.setdefault("failed_syncs", 0)
    stats.setdefault("api_errors", 0)


def _now_iso():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def _norm_text(val):
    return " ".join((val or "").strip().split()).casefold()


def validate_questions(questions, require_complete=True):
    if not isinstance(questions, list):
        return False, "Questions must be a list."
    if require_complete and (len(questions) < MIN_QUESTIONS or len(questions) > MAX_QUESTIONS):
        return False, f"Quiz must have between {MIN_QUESTIONS} and {MAX_QUESTIONS} questions."
    if len(questions) > MAX_QUESTIONS:
        return False, f"Maximum {MAX_QUESTIONS} questions allowed."

    for idx, q in enumerate(questions):
        if not isinstance(q, dict):
            return False, f"Question {idx + 1} is invalid."
        qtype = (q.get("type") or "").strip()
        qtext = (q.get("text") or "").strip()
        hint = (q.get("hint") or "").strip()
        exp = (q.get("explanation") or "").strip()
        if len(hint) > MAX_HINT_LEN:
            return False, f"Question {idx + 1} hint exceeds {MAX_HINT_LEN} characters."
        if len(exp) > MAX_EXP_LEN:
            return False, f"Question {idx + 1} explanation exceeds {MAX_EXP_LEN} characters."
        if len(qtext) > MAX_Q_TEXT_LEN:
            return False, f"Question {idx + 1} text exceeds {MAX_Q_TEXT_LEN} characters."
        if require_complete and not qtext:
            return False, f"Question {idx + 1} text is required."
        if qtype not in ("mcq", "fill_blank", "true_false"):
            return False, f"Question {idx + 1} has unsupported type '{qtype}'."

        if qtype == "mcq":
            opts = [str(o).strip() for o in (q.get("options") or []) if str(o).strip()]
            if require_complete:
                if len(opts) < 2 or len(opts) > 6:
                    return False, f"Question {idx + 1} (MCQ) needs 2 to 6 options."
                if len({o.casefold() for o in opts}) != len(opts):
                    return False, f"Question {idx + 1} (MCQ) cannot have duplicate options."
                if any(len(o) > MAX_OPT_LEN for o in opts):
                    return False, f"Question {idx + 1} option exceeds {MAX_OPT_LEN} characters."
                cidx = q.get("correct_index")
                if not isinstance(cidx, int) or cidx < 0 or cidx >= len(opts):
                    return False, f"Question {idx + 1} (MCQ) must select a valid correct option."
        elif qtype == "fill_blank":
            ans = (q.get("correct_answer") or "").strip()
            if require_complete and not ans:
                return False, f"Question {idx + 1} (Fill in the Blank) requires a correct answer."
            if len(ans) > MAX_OPT_LEN:
                return False, f"Question {idx + 1} answer exceeds {MAX_OPT_LEN} characters."
        elif qtype == "true_false":
            ans = (q.get("correct_answer") or "").strip()
            if require_complete and ans not in ("True", "False"):
                return False, f"Question {idx + 1} (True/False) must specify True or False."

    return True, None


def _sanitize_quiz_for_viewer(quiz, viewer_id):
    """Strip correct answers & explanations when viewer is the answering partner and hasn't submitted."""
    q_copy = copy.deepcopy(quiz)
    is_creator = q_copy.get("creator_id") == viewer_id
    is_completed = q_copy.get("status") == "completed"
    if is_creator or is_completed:
        return q_copy

    target_qs = q_copy.get("published_snapshot") or q_copy.get("questions") or []
    sanitized_qs = []
    for q in target_qs:
        sq = {
            "id": q.get("id"),
            "type": q.get("type"),
            "text": q.get("text"),
            "options": q.get("options", []),
            "has_hint": bool((q.get("hint") or "").strip()),
            "hint": q.get("hint") or "",
        }
        sanitized_qs.append(sq)
    q_copy["questions"] = sanitized_qs
    q_copy.pop("published_snapshot", None)
    return q_copy


def _score_attempt(published_qs, answers_map, hints_used_ids):
    total = len(published_qs)
    correct_cnt = 0
    incorrect_cnt = 0
    skipped_cnt = 0
    hinted_correct = 0
    unhinted_correct = 0
    details = []

    for q in published_qs:
        qid = q.get("id")
        qtype = q.get("type")
        raw_sub = answers_map.get(qid)
        sub_str = str(raw_sub).strip() if raw_sub is not None else ""
        used_hint = qid in hints_used_ids

        if qtype == "mcq":
            opts = q.get("options") or []
            cidx = q.get("correct_index", 0)
            correct_val = opts[cidx] if 0 <= cidx < len(opts) else ""
            is_correct = sub_str != "" and sub_str == str(correct_val).strip()
        elif qtype == "true_false":
            correct_val = q.get("correct_answer", "")
            is_correct = sub_str != "" and sub_str.casefold() == str(correct_val).strip().casefold()
        else:
            correct_val = q.get("correct_answer", "")
            accepted = [_norm_text(correct_val)] + [_norm_text(a) for a in (q.get("alternatives") or []) if str(a).strip()]
            is_correct = sub_str != "" and _norm_text(sub_str) in accepted

        if sub_str == "":
            skipped_cnt += 1
            status = "skipped"
        elif is_correct:
            correct_cnt += 1
            if used_hint:
                hinted_correct += 1
            else:
                unhinted_correct += 1
            status = "correct"
        else:
            incorrect_cnt += 1
            status = "incorrect"

        details.append({
            "question_id": qid,
            "type": qtype,
            "text": q.get("text"),
            "partner_answer": sub_str if sub_str else None,
            "correct_answer": correct_val,
            "explanation": q.get("explanation") or "",
            "used_hint": used_hint,
            "status": status,
        })

    if total > 0:
        pct_raw = (correct_cnt / total) * 100
        pct = int(pct_raw) if pct_raw == int(pct_raw) else round(pct_raw, 1)
    else:
        pct = 0
    return {
        "total_questions": total,
        "correct_count": correct_cnt,
        "incorrect_count": incorrect_cnt,
        "skipped_count": skipped_cnt,
        "hints_used_count": len(hints_used_ids),
        "hinted_correct_count": hinted_correct,
        "unhinted_correct_count": unhinted_correct,
        "percentage": pct,
        "details": details,
    }


def handle_quiz_get(handler, path, query, db, send_json):
    ensure_quiz_db(db)
    if not admin_config_module.enforce_feature(db, "custom_quizzes", send_json):
        return True
    if path == "/api/quizzes":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True

        uid = user["id"]
        all_q = [q for q in db["custom_quizzes"] if q.get("couple_id") == couple_id]
        drafts = [q for q in all_q if q.get("creator_id") == uid and q.get("status") == "draft"]
        sent = [q for q in all_q if q.get("creator_id") == uid and q.get("status") != "draft"]
        received = [_sanitize_quiz_for_viewer(q, uid) for q in all_q if q.get("target_id") == uid and q.get("status") in ("published", "completed")]

        attempts = [a for a in db["quiz_attempts"] if a.get("couple_id") == couple_id]
        pcts = [float(a.get("percentage", 0)) for a in attempts]
        best_pct = max(pcts) if pcts else 0
        stats = {
            "completed_quizzes": len(attempts),
            "average_score": round(sum(pcts) / len(pcts), 1) if pcts else 0.0,
            "highest_score": int(best_pct) if best_pct == int(best_pct) else round(best_pct, 1),
        }
        send_json(200, {
            "status": "success",
            "drafts": drafts,
            "sent": sent,
            "received": received,
            "attempts": attempts,
            "stats": stats,
        })
        return True

    if path.startswith("/api/quizzes/"):
        qid = path.split("/api/quizzes/", 1)[1].strip("/")
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Quiz not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"), query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        attempt = next((a for a in db["quiz_attempts"] if a.get("quiz_id") == qid), None)
        send_json(200, {
            "status": "success",
            "quiz": _sanitize_quiz_for_viewer(quiz, user["id"]),
            "attempt": attempt,
        })
        return True

    return False


def handle_quiz_post(handler, path, data, db, save_db_fn, send_json):
    ensure_quiz_db(db)
    if not admin_config_module.enforce_feature(db, "custom_quizzes", send_json):
        return True

    if path == "/api/quizzes":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True

        title = (data.get("title") or "").strip()
        desc = (data.get("description") or "").strip()
        action = (data.get("action") or "draft").strip().lower()  # draft | publish
        questions = data.get("questions") or []
        quiz_id = (data.get("quiz_id") or "").strip()

        if action == "publish" and not title:
            send_json(400, {"error": "Quiz title is required before sending."})
            return True
        if len(title) > MAX_TITLE_LEN:
            send_json(400, {"error": f"Title cannot exceed {MAX_TITLE_LEN} characters."})
            return True

        ok_q, q_err = validate_questions(questions, require_complete=(action == "publish"))
        if not ok_q:
            send_json(400, {"error": q_err})
            return True

        # Ensure every question has a stable id
        norm_qs = []
        for idx, q in enumerate(questions):
            qc = copy.deepcopy(q)
            qc["id"] = qc.get("id") or f"qq_{idx + 1}_{random.randint(100, 999)}"
            norm_qs.append(qc)

        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if action == "publish" and not partner:
            send_json(400, {"error": "Connect with your partner before sending a quiz."})
            return True

        existing = next((q for q in db["custom_quizzes"] if q.get("id") == quiz_id), None) if quiz_id else None
        if existing:
            if existing.get("creator_id") != user["id"]:
                send_json(403, {"error": "Only the creator can modify this quiz."})
                return True
            if existing.get("status") != "draft":
                send_json(409, {"error": "Published or completed quizzes cannot be altered. Duplicate it instead."})
                return True
            existing["title"] = title or "Untitled Quiz"
            existing["description"] = desc
            existing["questions"] = norm_qs
            existing["updated_at"] = _now_iso()
            quiz_rec = existing
        else:
            quiz_rec = {
                "id": f"quiz_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
                "couple_id": couple_id,
                "creator_id": user["id"],
                "creator_name": user.get("display_name") or user.get("name") or "Partner",
                "target_id": partner["id"] if partner else None,
                "target_name": (partner.get("display_name") or partner.get("name")) if partner else None,
                "title": title or "Untitled Quiz",
                "description": desc,
                "questions": norm_qs,
                "published_snapshot": None,
                "draft_progress": {"answers": {}, "hints_used": []},
                "status": "draft",
                "created_at": _now_iso(),
                "updated_at": _now_iso(),
                "published_at": None,
            }
            db["custom_quizzes"].insert(0, quiz_rec)

        if action == "publish":
            quiz_rec["status"] = "published"
            quiz_rec["published_snapshot"] = copy.deepcopy(norm_qs)
            quiz_rec["published_at"] = _now_iso()
            quiz_rec["target_id"] = partner["id"]
            quiz_rec["target_name"] = partner.get("display_name") or partner.get("name")
            auth_security_module.send_fcm_push(
                db,
                partner["id"],
                "New Custom Quiz!",
                f"{quiz_rec['creator_name']} sent you '{quiz_rec['title']}'.",
                category="games",
                data={"type": "custom_quiz", "quiz_id": quiz_rec["id"]},
            )

        save_db_fn(db)
        send_json(201 if not existing else 200, {"status": "success", "quiz": quiz_rec})
        return True

    if path == "/api/quizzes/progress":
        qid = (data.get("quiz_id") or "").strip()
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Quiz not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if quiz.get("target_id") != user["id"] or quiz.get("status") != "published":
            send_json(403, {"error": "Only the invited partner can save progress on an active quiz."})
            return True
        quiz["draft_progress"] = {
            "answers": data.get("answers") or {},
            "hints_used": list(set(data.get("hints_used") or [])),
            "updated_at": _now_iso(),
        }
        save_db_fn(db)
        send_json(200, {"status": "success"})
        return True

    if path == "/api/quizzes/submit":
        qid = (data.get("quiz_id") or "").strip()
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Quiz not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if quiz.get("target_id") != user["id"]:
            send_json(403, {"error": "Only the invited partner can submit this quiz."})
            return True

        existing_attempt = next((a for a in db["quiz_attempts"] if a.get("quiz_id") == qid), None)
        if existing_attempt or quiz.get("status") == "completed":
            send_json(409, {"error": "This quiz has already been submitted.", "attempt": existing_attempt})
            return True
        if quiz.get("status") != "published":
            send_json(400, {"error": "Quiz is not open for submission."})
            return True

        published_qs = quiz.get("published_snapshot") or quiz.get("questions") or []
        answers_map = data.get("answers") or {}
        hints_used = set(data.get("hints_used") or [])
        completion_seconds = max(0, int(data.get("completion_seconds", 0)))

        scored = _score_attempt(published_qs, answers_map, hints_used)
        attempt = {
            "id": f"qatt_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
            "quiz_id": qid,
            "quiz_title": quiz.get("title"),
            "couple_id": quiz.get("couple_id"),
            "creator_id": quiz.get("creator_id"),
            "respondent_id": user["id"],
            "respondent_name": user.get("display_name") or user.get("name") or "Partner",
            "answers": answers_map,
            "hints_used": list(hints_used),
            "completion_seconds": completion_seconds,
            **scored,
            "submitted_at": _now_iso(),
        }
        quiz["status"] = "completed"
        db["quiz_attempts"].insert(0, attempt)
        auth_security_module.send_fcm_push(
            db,
            quiz["creator_id"],
            "Quiz Completed!",
            f"{attempt['respondent_name']} scored {attempt['percentage']}% on '{quiz['title']}'.",
            category="games",
            data={"type": "quiz_result", "quiz_id": qid},
        )
        save_db_fn(db)
        send_json(200, {"status": "success", "attempt": attempt})
        return True

    if path == "/api/quizzes/review-answer":
        qid = (data.get("quiz_id") or "").strip()
        question_id = (data.get("question_id") or "").strip()
        approve = bool(data.get("approve", True))
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        attempt = next((a for a in db["quiz_attempts"] if a.get("quiz_id") == qid), None)
        if not quiz or not attempt:
            send_json(404, {"error": "Completed quiz attempt not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if quiz.get("creator_id") != user["id"]:
            send_json(403, {"error": "Only the quiz creator can approve alternative answers."})
            return True

        published_qs = quiz.get("published_snapshot") or quiz.get("questions") or []
        q_obj = next((q for q in published_qs if q.get("id") == question_id), None)
        if not q_obj or q_obj.get("type") != "fill_blank":
            send_json(400, {"error": "Only fill-in-the-blank questions can be approved."})
            return True

        partner_ans = (attempt.get("answers") or {}).get(question_id, "")
        if approve and str(partner_ans).strip():
            alts = q_obj.setdefault("alternatives", [])
            if str(partner_ans).strip() not in alts:
                alts.append(str(partner_ans).strip())
            rescored = _score_attempt(published_qs, attempt.get("answers") or {}, set(attempt.get("hints_used") or []))
            attempt.update(rescored)
            attempt["reviewed_at"] = _now_iso()
            save_db_fn(db)
        send_json(200, {"status": "success", "attempt": attempt})
        return True

    if path == "/api/quizzes/cancel":
        qid = (data.get("quiz_id") or "").strip()
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Quiz not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if quiz.get("creator_id") != user["id"]:
            send_json(403, {"error": "Only the creator can cancel this quiz."})
            return True
        if quiz.get("status") == "completed":
            send_json(409, {"error": "Completed quizzes cannot be cancelled."})
            return True
        quiz["status"] = "cancelled"
        save_db_fn(db)
        send_json(200, {"status": "success", "quiz": quiz})
        return True

    if path == "/api/quizzes/duplicate":
        qid = (data.get("quiz_id") or "").strip()
        quiz = next((q for q in db["custom_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Quiz not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, quiz.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        src_qs = copy.deepcopy(quiz.get("published_snapshot") or quiz.get("questions") or [])
        dup = {
            "id": f"quiz_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
            "couple_id": quiz.get("couple_id"),
            "creator_id": user["id"],
            "creator_name": user.get("display_name") or user.get("name") or "Partner",
            "target_id": None,
            "target_name": None,
            "title": f"{quiz.get('title', 'Quiz')} (Copy)"[:MAX_TITLE_LEN],
            "description": quiz.get("description", ""),
            "questions": src_qs,
            "published_snapshot": None,
            "draft_progress": {"answers": {}, "hints_used": []},
            "status": "draft",
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
            "published_at": None,
        }
        db["custom_quizzes"].insert(0, dup)
        save_db_fn(db)
        send_json(201, {"status": "success", "quiz": dup})
        return True

    return False
