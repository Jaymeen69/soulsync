import copy
import random
from datetime import datetime, timedelta, timezone

import auth_security_module
import chat_media_module
import admin_config_module

INVITE_EXPIRY_SECONDS = 600
GAME_TIMEOUT_SECONDS = 1800

SUPPORTED_GAMES = {
    "tic_tac_toe",
    "rock_paper_scissors",
    "connect_four",
    "memory_match",
    "dots_and_boxes",
    "draw_and_guess",
    "jigsaw_puzzle",
    "ludo",
}

LUDO_SAFE_CELLS = {0, 8, 13, 21, 26, 34, 39, 47}


def ensure_arcade_db(db):
    db.setdefault("arcade_sessions", [])
    db.setdefault("arcade_achievements", {})
    stats = db.setdefault("arcade_ops_stats", {})
    stats.setdefault("failed_syncs", 0)
    stats.setdefault("api_errors", 0)


def _now_iso():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def _parse_iso(ts):
    if not ts:
        return None
    try:
        return datetime.fromisoformat(str(ts).replace("Z", "+00:00"))
    except Exception:
        return None


def _check_session_timeouts(sess):
    now = datetime.now(timezone.utc)
    if sess.get("status") == "invited":
        exp = _parse_iso(sess.get("expires_at"))
        if exp and now > exp:
            sess["status"] = "expired"
            sess["updated_at"] = _now_iso()
            return True
    elif sess.get("status") == "active":
        upd = _parse_iso(sess.get("updated_at"))
        if upd and (now - upd).total_seconds() > GAME_TIMEOUT_SECONDS:
            sess["status"] = "timed_out"
            sess["updated_at"] = _now_iso()
            return True
    return False


def _init_game_state(game_type, p1_id, p2_id, options):
    starter = random.choice([p1_id, p2_id])
    if game_type == "tic_tac_toe":
        return {"board": [""] * 9, "turn": starter, "winning_line": [], "symbols": {p1_id: "X", p2_id: "O"}}
    if game_type == "rock_paper_scissors":
        raw_bo = int(options.get("best_of", 3) or 3)
        best_of = raw_bo if raw_bo in (1, 3, 5) else 3
        return {
            "best_of": best_of,
            "round": 1,
            "choices": {},
            "last_reveal": None,
            "round_history": [],
            "scores": {p1_id: 0, p2_id: 0},
            "turn": "both",
        }
    if game_type == "connect_four":
        return {"grid": [["" for _ in range(7)] for _ in range(6)], "turn": starter, "winning_cells": []}
    if game_type == "memory_match":
        diff = (options.get("difficulty") or "easy").lower()
        pairs = 8 if diff == "medium" else 6
        symbols = ["❤️", "🌹", "✨", "🦋", "🌙", "💎", "🎵", "🍓"][:pairs]
        deck = symbols + symbols
        random.shuffle(deck)
        return {
            "cards": deck,
            "matched": [False] * len(deck),
            "flipped": [],
            "scores": {p1_id: 0, p2_id: 0},
            "turn": starter,
            "difficulty": diff,
        }
    if game_type == "dots_and_boxes":
        # 3x3 boxes -> 4x3 horizontal edges, 3x4 vertical edges
        return {
            "h_edges": [False] * 12,
            "v_edges": [False] * 12,
            "boxes": [""] * 9,
            "scores": {p1_id: 0, p2_id: 0},
            "turn": starter,
        }
    if game_type == "draw_and_guess":
        return {
            "drawer": starter,
            "guesser": p2_id if starter == p1_id else p1_id,
            "word": "",
            "hint": "",
            "strokes": [],
            "guesses": [],
            "scores": {p1_id: 0, p2_id: 0},
            "round": 1,
            "round_duration_sec": 90,
            "round_started_at": None,
            "turn": starter,
        }
    if game_type == "jigsaw_puzzle":
        diff = (options.get("difficulty") or "easy").lower()
        size = 5 if diff == "hard" else (4 if diff == "medium" else 3)
        total = size * size
        order = list(range(total))
        random.shuffle(order)
        return {
            "difficulty": diff,
            "grid_size": size,
            "placed": [False] * total,
            "locked_by": [None] * total,
            "shuffled_order": order,
            "contributions": {p1_id: 0, p2_id: 0},
            "completion_pct": 0,
            "started_at": None,
            "completion_seconds": 0,
            "turn": "both",
        }
    # Two-player Ludo: 4 tokens per player (-1=base, 0..51=track, 52..56=home stretch, 57=home)
    # P1 enters at track 0, P2 enters at track 26 (opposite corner)
    return {
        "tokens": {p1_id: [-1, -1, -1, -1], p2_id: [-1, -1, -1, -1]},
        "steps": {p1_id: [-1, -1, -1, -1], p2_id: [-1, -1, -1, -1]},
        "turn": starter,
        "dice": None,
        "awaiting_move": False,
        "consecutive_sixes": 0,
        "last_event": "Roll the dice to begin!",
    }


def _sanitize_session_for_viewer(sess, viewer_id):
    sc = copy.deepcopy(sess)
    st = sc.get("state") or {}
    if sc.get("game_type") == "rock_paper_scissors":
        choices = st.get("choices") or {}
        masked = {}
        for uid, ch in choices.items():
            masked[uid] = ch if uid == viewer_id else "LOCKED"
        st["choices"] = masked
    elif sc.get("game_type") == "draw_and_guess":
        if st.get("drawer") != viewer_id and sc.get("status") != "completed":
            st["has_word"] = bool(st.get("word"))
            st.pop("word", None)
    return sc


def _check_connect_four_win(grid, sym):
    for r in range(6):
        for c in range(7):
            if grid[r][c] != sym:
                continue
            for dr, dc in ((0, 1), (1, 0), (1, 1), (1, -1)):
                cells = [[r + k * dr, c + k * dc] for k in range(4)]
                if all(0 <= rr < 6 and 0 <= cc < 7 and grid[rr][cc] == sym for rr, cc in cells):
                    return cells
    return None


def _apply_move(sess, user_id, move):
    gtype = sess["game_type"]
    st = sess["state"]
    p1 = sess["player1_id"]
    p2 = sess["player2_id"]
    other = p2 if user_id == p1 else p1

    if gtype == "tic_tac_toe":
        if st["turn"] != user_id:
            return False, "Wait for your partner's turn."
        cell = move.get("cell")
        if not isinstance(cell, int) or cell < 0 or cell > 8 or st["board"][cell] != "":
            return False, "Invalid or occupied cell."
        sym = st["symbols"][user_id]
        st["board"][cell] = sym
        wins = [(0, 1, 2), (3, 4, 5), (6, 7, 8), (0, 3, 6), (1, 4, 7), (2, 5, 8), (0, 4, 8), (2, 4, 6)]
        for a, b, c in wins:
            if st["board"][a] == sym and st["board"][b] == sym and st["board"][c] == sym:
                st["winning_line"] = [a, b, c]
                sess["status"] = "completed"
                sess["winner_id"] = user_id
                return True, None
        if all(x != "" for x in st["board"]):
            sess["status"] = "completed"
            sess["is_draw"] = True
            return True, None
        st["turn"] = other
        return True, None

    if gtype == "rock_paper_scissors":
        choice = (move.get("choice") or "").lower()
        if choice not in ("rock", "paper", "scissors"):
            return False, "Choice must be rock, paper, or scissors."
        st["choices"][user_id] = choice
        if len(st["choices"]) == 2:
            c1, c2 = st["choices"][p1], st["choices"][p2]
            beats = {"rock": "scissors", "paper": "rock", "scissors": "paper"}
            round_winner = None
            if c1 != c2:
                round_winner = p1 if beats[c1] == c2 else p2
                st["scores"][round_winner] += 1
            reveal = {"round": st["round"], p1: c1, p2: c2, "winner": round_winner, "is_draw": c1 == c2}
            st["last_reveal"] = reveal
            st.setdefault("round_history", []).append(reveal)
            st["choices"] = {}
            needed = (st["best_of"] // 2) + 1
            if st["best_of"] == 1:
                sess["status"] = "completed"
                if round_winner is None:
                    sess["is_draw"] = True
                else:
                    sess["winner_id"] = round_winner
            elif st["scores"][p1] >= needed or st["scores"][p2] >= needed:
                sess["status"] = "completed"
                sess["winner_id"] = p1 if st["scores"][p1] > st["scores"][p2] else p2
            else:
                st["round"] += 1
        return True, None

    if gtype == "connect_four":
        if st["turn"] != user_id:
            return False, "Wait for your partner's turn."
        col = move.get("col")
        if not isinstance(col, int) or col < 0 or col > 6:
            return False, "Invalid column."
        placed_row = None
        for r in range(5, -1, -1):
            if st["grid"][r][col] == "":
                st["grid"][r][col] = user_id
                placed_row = r
                break
        if placed_row is None:
            return False, "Column is full."
        win_cells = _check_connect_four_win(st["grid"], user_id)
        if win_cells:
            st["winning_cells"] = win_cells
            sess["status"] = "completed"
            sess["winner_id"] = user_id
            return True, None
        if all(st["grid"][0][c] != "" for c in range(7)):
            sess["status"] = "completed"
            sess["is_draw"] = True
            return True, None
        st["turn"] = other
        return True, None

    if gtype == "memory_match":
        if st["turn"] != user_id:
            return False, "Wait for your partner's turn."
        idx = move.get("card_index")
        if not isinstance(idx, int) or idx < 0 or idx >= len(st["cards"]) or st["matched"][idx]:
            return False, "Invalid card selection."
        if idx in st["flipped"]:
            return False, "Card already flipped."
        if len(st["flipped"]) >= 2:
            st["flipped"] = []
        st["flipped"].append(idx)
        if len(st["flipped"]) == 2:
            i1, i2 = st["flipped"]
            if st["cards"][i1] == st["cards"][i2]:
                st["matched"][i1] = True
                st["matched"][i2] = True
                st["scores"][user_id] += 1
                st["flipped"] = []
                if all(st["matched"]):
                    sess["status"] = "completed"
                    if st["scores"][p1] == st["scores"][p2]:
                        sess["is_draw"] = True
                    else:
                        sess["winner_id"] = p1 if st["scores"][p1] > st["scores"][p2] else p2
            else:
                st["turn"] = other
        return True, None

    if gtype == "dots_and_boxes":
        if st["turn"] != user_id:
            return False, "Wait for your partner's turn."
        orient = move.get("orientation")  # 'h' or 'v'
        idx = move.get("index")
        if orient not in ("h", "v") or not isinstance(idx, int) or idx < 0 or idx >= 12:
            return False, "Invalid edge."
        arr = st["h_edges"] if orient == "h" else st["v_edges"]
        if arr[idx]:
            return False, "Edge already drawn."
        arr[idx] = True

        # Check all 9 boxes (3x3)
        completed_any = False
        for r in range(3):
            for c in range(3):
                bi = r * 3 + c
                if st["boxes"][bi] == "":
                    top = st["h_edges"][r * 3 + c]
                    bot = st["h_edges"][(r + 1) * 3 + c]
                    left = st["v_edges"][r * 4 + c]
                    right = st["v_edges"][r * 4 + (c + 1)]
                    if top and bot and left and right:
                        st["boxes"][bi] = user_id
                        st["scores"][user_id] += 1
                        completed_any = True
        if all(b != "" for b in st["boxes"]):
            sess["status"] = "completed"
            if st["scores"][p1] == st["scores"][p2]:
                sess["is_draw"] = True
            else:
                sess["winner_id"] = p1 if st["scores"][p1] > st["scores"][p2] else p2
        elif not completed_any:
            st["turn"] = other
        return True, None

    if gtype == "draw_and_guess":
        op = move.get("op")
        if op == "set_word" and user_id == st["drawer"]:
            w = (move.get("word") or "").strip()
            if not w:
                return False, "Word is required."
            st["word"] = w[:40]
            st["hint"] = (move.get("hint") or "").strip()[:80]
            st["strokes"] = []
            st["guesses"] = []
            st["round_started_at"] = _now_iso()
            return True, None
        if op == "stroke" and user_id == st["drawer"]:
            st["strokes"].append(move.get("stroke") or {})
            if len(st["strokes"]) > 300:
                st["strokes"] = st["strokes"][-300:]
            return True, None
        if op == "strokes_batch" and user_id == st["drawer"]:
            batch = move.get("strokes") or []
            if not isinstance(batch, list):
                return False, "strokes must be a list."
            for s in batch:
                if isinstance(s, dict):
                    st["strokes"].append(s)
            if len(st["strokes"]) > 300:
                st["strokes"] = st["strokes"][-300:]
            return True, None
        if op == "clear" and user_id == st["drawer"]:
            st["strokes"] = []
            return True, None
        if op == "undo" and user_id == st["drawer"]:
            if st["strokes"]:
                st["strokes"].pop()
            return True, None
        if op == "timeout_round":
            if st["round"] >= 2:
                sess["status"] = "completed"
                if st["scores"][p1] == st["scores"][p2]:
                    sess["is_draw"] = True
                else:
                    sess["winner_id"] = p1 if st["scores"][p1] > st["scores"][p2] else p2
            else:
                st["round"] += 1
                st["drawer"], st["guesser"] = st["guesser"], st["drawer"]
                st["turn"] = st["drawer"]
                st["word"] = ""
                st["hint"] = ""
                st["strokes"] = []
                st["guesses"] = []
                st["round_started_at"] = None
            return True, None
        if op == "guess" and user_id == st["guesser"]:
            g = (move.get("guess") or "").strip()
            if not g:
                return False, "Guess cannot be empty."
            st["guesses"].append({"user_id": user_id, "text": g})
            if st.get("word") and g.casefold() == st["word"].strip().casefold():
                st["scores"][user_id] += 1
                if st["round"] >= 2:
                    sess["status"] = "completed"
                    if st["scores"][p1] == st["scores"][p2]:
                        sess["is_draw"] = True
                    else:
                        sess["winner_id"] = p1 if st["scores"][p1] > st["scores"][p2] else p2
                else:
                    st["round"] += 1
                    st["drawer"], st["guesser"] = st["guesser"], st["drawer"]
                    st["turn"] = st["drawer"]
                    st["word"] = ""
                    st["hint"] = ""
                    st["strokes"] = []
                    st["guesses"] = []
                    st["round_started_at"] = None
            return True, None
        return False, "Invalid draw & guess action."

    if gtype == "jigsaw_puzzle":
        piece_idx = move.get("piece_index")
        total = st["grid_size"] * st["grid_size"]
        if not isinstance(piece_idx, int) or piece_idx < 0 or piece_idx >= total:
            return False, "Invalid puzzle piece."
        if st["placed"][piece_idx]:
            return False, "Piece already placed."
        if not st.get("started_at"):
            st["started_at"] = _now_iso()
        st["placed"][piece_idx] = True
        st["locked_by"][piece_idx] = user_id
        contribs = st.setdefault("contributions", {p1: 0, p2: 0})
        contribs[user_id] = contribs.get(user_id, 0) + 1
        done = sum(1 for x in st["placed"] if x)
        st["completion_pct"] = round((done / total) * 100)
        if done == total:
            started = _parse_iso(st.get("started_at") or sess.get("created_at"))
            if started:
                st["completion_seconds"] = max(1, int((datetime.now(timezone.utc) - started).total_seconds()))
            sess["status"] = "completed"
            sess["is_cooperative_win"] = True
        return True, None

    if gtype == "ludo":
        if st["turn"] != user_id:
            return False, "Wait for your partner's turn."
        op = move.get("op")
        if op == "roll":
            if st["awaiting_move"]:
                return False, "Select a token to move first."
            dice = random.randint(1, 6)  # Server-authoritative dice!
            st["dice"] = dice
            if dice == 6:
                st["consecutive_sixes"] = st.get("consecutive_sixes", 0) + 1
                if st["consecutive_sixes"] >= 3:
                    st["consecutive_sixes"] = 0
                    st["awaiting_move"] = False
                    st["turn"] = other
                    st["last_event"] = "Three consecutive 6s! Turn passed."
                    return True, None
            else:
                st["consecutive_sixes"] = 0
            steps = st["steps"][user_id]
            can_move = any(
                (s == -1 and dice == 6) or (0 <= s < 57 and s + dice <= 57)
                for s in steps
            )
            if not can_move:
                st["awaiting_move"] = False
                st["turn"] = other
                st["last_event"] = f"Rolled {dice} — no valid moves."
            else:
                st["awaiting_move"] = True
                st["last_event"] = f"Rolled {dice}! Choose a token."
            return True, None
        if op == "move_token":
            if not st["awaiting_move"] or st["dice"] is None:
                return False, "Roll the dice first."
            tidx = move.get("token_index")
            if not isinstance(tidx, int) or tidx < 0 or tidx > 3:
                return False, "Invalid token."
            dice = st["dice"]
            cur_step = st["steps"][user_id][tidx]
            if cur_step == -1:
                if dice != 6:
                    return False, "Need a 6 to leave base."
                new_step = 0
            elif 0 <= cur_step < 57 and cur_step + dice <= 57:
                new_step = cur_step + dice
            else:
                return False, "Invalid move for this token."

            st["steps"][user_id][tidx] = new_step
            offset = 0 if user_id == p1 else 26
            board_pos = (new_step + offset) % 52 if 0 <= new_step <= 51 else (57 if new_step == 57 else -2)
            st["tokens"][user_id][tidx] = board_pos

            captured = False
            if 0 <= new_step <= 50 and board_pos not in LUDO_SAFE_CELLS:
                for oi in range(4):
                    if st["tokens"][other][oi] == board_pos and 0 <= st["steps"][other][oi] <= 50:
                        st["tokens"][other][oi] = -1
                        st["steps"][other][oi] = -1
                        captured = True

            reached_home = new_step == 57
            st["awaiting_move"] = False
            if all(s == 57 for s in st["steps"][user_id]):
                sess["status"] = "completed"
                sess["winner_id"] = user_id
                st["last_event"] = "All 4 tokens Home! Winner!"
                return True, None
            if captured:
                st["last_event"] = "Captured partner's token! Bonus turn!"
            elif reached_home:
                st["last_event"] = "Token reached Home! Bonus turn!"
            elif dice == 6:
                st["last_event"] = "Rolled 6! Bonus turn!"
            else:
                st["consecutive_sixes"] = 0
                st["turn"] = other
                st["last_event"] = f"Moved token {tidx + 1}."
            return True, None
        return False, "Invalid Ludo operation."

    return False, "Unsupported game."


def _update_achievements(db, couple_id):
    completed = [s for s in db["arcade_sessions"] if s.get("couple_id") == couple_id and s.get("status") == "completed"]
    earned = set(db.setdefault("arcade_achievements", {}).get(couple_id, []))
    if len(completed) >= 1:
        earned.add("First Game Together")
    if len(completed) >= 5:
        earned.add("Game Night Champion")
    if any(s.get("is_cooperative_win") for s in completed):
        earned.add("Puzzle Partners")
    attempts = [a for a in db.get("quiz_attempts", []) if a.get("couple_id") == couple_id]
    if len(attempts) >= 3:
        earned.add("Quiz Master")
    if any(float(a.get("percentage", 0)) == 100 for a in attempts):
        earned.add("Perfect Score")
    db["arcade_achievements"][couple_id] = sorted(earned)


def _compute_duration_seconds(sess):
    if sess.get("duration_seconds") is not None:
        return sess.get("duration_seconds")
    st = sess.get("state") or {}
    if st.get("completion_seconds"):
        return int(st["completion_seconds"])
    start = _parse_iso(sess.get("started_at") or sess.get("created_at"))
    end = _parse_iso(sess.get("completed_at") or sess.get("updated_at"))
    if start and end and end >= start:
        return max(1, int((end - start).total_seconds()))
    return None


def get_couple_arcade_stats(db, couple_id, user_id):
    completed = [s for s in db.get("arcade_sessions", []) if s.get("couple_id") == couple_id and s.get("status") in ("completed", "forfeited")]
    wins = sum(1 for s in completed if s.get("winner_id") == user_id)
    draws = sum(1 for s in completed if s.get("is_draw"))
    coop = sum(1 for s in completed if s.get("is_cooperative_win"))
    losses = max(0, len(completed) - wins - draws - coop)
    counts = {}
    player_stats = {}
    for s in completed:
        gt = s.get("game_type")
        counts[gt] = counts.get(gt, 0) + 1
        p1, p2 = s.get("player1_id"), s.get("player2_id")
        for pid, pname in ((p1, s.get("player1_name") or "Player 1"), (p2, s.get("player2_name") or "Player 2")):
            if not pid:
                continue
            ps = player_stats.setdefault(pid, {"user_id": pid, "name": pname, "played": 0, "wins": 0, "losses": 0, "draws": 0, "coop": 0})
            ps["played"] += 1
            if s.get("is_cooperative_win"):
                ps["coop"] += 1
            elif s.get("is_draw"):
                ps["draws"] += 1
            elif s.get("winner_id") == pid:
                ps["wins"] += 1
            elif s.get("winner_id"):
                ps["losses"] += 1
    fav = max(counts.items(), key=lambda kv: kv[1])[0] if counts else None
    attempts = [a for a in db.get("quiz_attempts", []) if a.get("couple_id") == couple_id]
    pcts = [float(a.get("percentage", 0)) for a in attempts]
    best_pct = max(pcts) if pcts else 0
    return {
        "total_games_played": len(completed),
        "wins": wins,
        "losses": losses,
        "draws": draws,
        "cooperative_completed": coop,
        "favorite_game": fav,
        "player_stats": list(player_stats.values()),
        "completed_quizzes": len(attempts),
        "average_quiz_score": round(sum(pcts) / len(pcts), 1) if pcts else 0.0,
        "highest_quiz_score": int(best_pct) if best_pct == int(best_pct) else round(best_pct, 1),
        "achievements": db.get("arcade_achievements", {}).get(couple_id, []),
    }


def get_admin_arcade_stats(db):
    ensure_arcade_db(db)
    quizzes = db.get("custom_quizzes", [])
    sessions = db.get("arcade_sessions", [])
    pop = {}
    for s in sessions:
        gt = s.get("game_type", "unknown")
        pop[gt] = pop.get(gt, 0) + 1
    ops = db.get("arcade_ops_stats", {})
    return {
        "total_quizzes": len(quizzes),
        "completed_quizzes": sum(1 for q in quizzes if q.get("status") == "completed"),
        "active_sessions": sum(1 for s in sessions if s.get("status") in ("invited", "active")),
        "completed_games": sum(1 for s in sessions if s.get("status") == "completed"),
        "popular_games": pop,
        "failed_syncs": ops.get("failed_syncs", 0),
        "api_errors": ops.get("api_errors", 0),
    }


def handle_arcade_get(handler, path, query, db, send_json):
    ensure_arcade_db(db)
    if path.startswith("/api/arcade") and not admin_config_module.enforce_feature(db, "game_arcade", send_json):
        return True
    if path == "/api/arcade/sessions":
        couple_id = (query.get("couple_id", [""])[0] or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id, query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        couple_sessions = [s for s in db["arcade_sessions"] if s.get("couple_id") == couple_id]
        for s in couple_sessions:
            _check_session_timeouts(s)
        sessions = [_sanitize_session_for_viewer(s, user["id"]) for s in couple_sessions]
        send_json(200, {
            "status": "success",
            "sessions": sessions[:40],
            "stats": get_couple_arcade_stats(db, couple_id, user["id"]),
        })
        return True

    if path.startswith("/api/arcade/sessions/"):
        sid = path.split("/api/arcade/sessions/", 1)[1].strip("/")
        sess = next((s for s in db["arcade_sessions"] if s.get("id") == sid), None)
        if not sess:
            send_json(404, {"error": "Game session not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, sess.get("couple_id"), query=query)
        if not user:
            send_json(code, {"error": err})
            return True
        _check_session_timeouts(sess)
        send_json(200, {"status": "success", "session": _sanitize_session_for_viewer(sess, user["id"])})
        return True

    if path == "/api/admin/arcade-stats":
        return False  # Handled in server.py with verify_admin_session

    return False


def handle_arcade_post(handler, path, data, db, save_db_fn, send_json):
    ensure_arcade_db(db)
    if not admin_config_module.enforce_feature(db, "game_arcade", send_json):
        return True

    if path == "/api/arcade/invite":
        couple_id = (data.get("couple_id") or "").strip()
        user, code, err = chat_media_module.verify_couple_access(handler, db, couple_id)
        if not user:
            send_json(code, {"error": err})
            return True
        gtype = (data.get("game_type") or "").strip()
        if gtype not in SUPPORTED_GAMES:
            send_json(400, {"error": f"Unsupported game type '{gtype}'."})
            return True
        ok_g, g_err = admin_config_module.is_game_enabled(db, gtype)
        if not ok_g:
            send_json(503, {"error": g_err, "feature_disabled": True, "game": gtype})
            return True
        partner = chat_media_module._partner_for(db, couple_id, user["id"])
        if not partner:
            send_json(400, {"error": "Connect with your partner to play multiplayer games."})
            return True

        # Prevent duplicate active/pending room creation for the same couple + game type
        for existing in db["arcade_sessions"]:
            if (
                existing.get("couple_id") == couple_id
                and existing.get("game_type") == gtype
                and existing.get("status") in ("invited", "active")
            ):
                if not _check_session_timeouts(existing):
                    send_json(200, {
                        "status": "success",
                        "deduplicated": True,
                        "session": _sanitize_session_for_viewer(existing, user["id"]),
                    })
                    return True

        sess = {
            "id": f"game_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(1000, 9999)}",
            "couple_id": couple_id,
            "game_type": gtype,
            "player1_id": user["id"],
            "player1_name": user.get("display_name") or user.get("name") or "Partner 1",
            "player2_id": partner["id"],
            "player2_name": partner.get("display_name") or partner.get("name") or "Partner 2",
            "status": "invited",  # invited | active | completed | declined | left
            "version": 1,
            "processed_actions": [],
            "winner_id": None,
            "is_draw": False,
            "is_cooperative_win": False,
            "state": _init_game_state(gtype, user["id"], partner["id"], data.get("options") or {}),
            "options": data.get("options") or {},
            "expires_at": (datetime.now(timezone.utc) + timedelta(seconds=INVITE_EXPIRY_SECONDS)).isoformat().replace("+00:00", "Z"),
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        db["arcade_sessions"].insert(0, sess)
        auth_security_module.send_fcm_push(
            db,
            partner["id"],
            "Game Invitation!",
            f"{sess['player1_name']} invited you to play {gtype.replace('_', ' ').title()}.",
            category="games",
            data={"type": "arcade_invite", "session_id": sess["id"]},
        )
        save_db_fn(db)
        send_json(201, {"status": "success", "session": _sanitize_session_for_viewer(sess, user["id"])})
        return True

    if path == "/api/arcade/respond":
        sid = (data.get("session_id") or "").strip()
        action = (data.get("action") or "").strip().lower()
        sess = next((s for s in db["arcade_sessions"] if s.get("id") == sid), None)
        if not sess:
            send_json(404, {"error": "Game session not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, sess.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if action not in ("accept", "decline"):
            send_json(400, {"error": "action must be accept or decline."})
            return True
        if _check_session_timeouts(sess) or sess.get("status") == "expired":
            save_db_fn(db)
            send_json(410, {"error": "This game invitation has expired."})
            return True
        if sess.get("status") != "invited":
            send_json(409, {"error": "Invitation is no longer pending."})
            return True
        sess["status"] = "active" if action == "accept" else "declined"
        if action == "accept" and sess.get("game_type") == "jigsaw_puzzle":
            sess["state"]["started_at"] = _now_iso()
        sess["version"] += 1
        sess["updated_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "session": _sanitize_session_for_viewer(sess, user["id"])})
        return True

    if path == "/api/arcade/move":
        sid = (data.get("session_id") or "").strip()
        action_id = (data.get("action_id") or "").strip()
        sess = next((s for s in db["arcade_sessions"] if s.get("id") == sid), None)
        if not sess:
            send_json(404, {"error": "Game session not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, sess.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if _check_session_timeouts(sess):
            save_db_fn(db)
            send_json(409, {"error": "Game session timed out due to inactivity."})
            return True
        if sess.get("status") != "active":
            send_json(409, {"error": "Game is not active."})
            return True
        if action_id and action_id in (sess.get("processed_actions") or []):
            send_json(200, {"status": "success", "deduplicated": True, "session": _sanitize_session_for_viewer(sess, user["id"])})
            return True
        exp_ver = data.get("expected_version")
        if exp_ver is not None and int(exp_ver) != int(sess.get("version", 1)):
            send_json(409, {"error": "State updated by partner. Syncing latest board.", "session": _sanitize_session_for_viewer(sess, user["id"])})
            return True

        ok, m_err = _apply_move(sess, user["id"], data.get("move") or {})
        if not ok:
            send_json(400, {"error": m_err})
            return True
        if action_id:
            sess.setdefault("processed_actions", []).append(action_id)
        sess["version"] += 1
        sess["updated_at"] = _now_iso()
        if sess.get("status") == "completed":
            sess.setdefault("completed_at", _now_iso())
            dur = _compute_duration_seconds(sess)
            if dur is not None:
                sess["duration_seconds"] = dur
            _update_achievements(db, sess["couple_id"])
        save_db_fn(db)
        send_json(200, {"status": "success", "session": _sanitize_session_for_viewer(sess, user["id"])})
        return True

    if path == "/api/arcade/leave":
        sid = (data.get("session_id") or "").strip()
        sess = next((s for s in db["arcade_sessions"] if s.get("id") == sid), None)
        if not sess:
            send_json(404, {"error": "Game session not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, sess.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        if sess.get("status") == "active":
            other = sess["player2_id"] if user["id"] == sess["player1_id"] else sess["player1_id"]
            sess["status"] = "forfeited"
            sess["forfeited_by"] = user["id"]
            sess["winner_id"] = other
            sess.setdefault("completed_at", _now_iso())
            dur = _compute_duration_seconds(sess)
            if dur is not None:
                sess["duration_seconds"] = dur
            _update_achievements(db, sess["couple_id"])
        else:
            sess["status"] = "left"
        sess["version"] += 1
        sess["updated_at"] = _now_iso()
        save_db_fn(db)
        send_json(200, {"status": "success", "session": _sanitize_session_for_viewer(sess, user["id"])})
        return True

    if path == "/api/arcade/rematch":
        sid = (data.get("session_id") or "").strip()
        old = next((s for s in db["arcade_sessions"] if s.get("id") == sid), None)
        if not old:
            send_json(404, {"error": "Original session not found."})
            return True
        user, code, err = chat_media_module.verify_couple_access(handler, db, old.get("couple_id"))
        if not user:
            send_json(code, {"error": err})
            return True
        p1, p2 = old["player1_id"], old["player2_id"]
        new_sess = {
            "id": f"game_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(1000, 9999)}",
            "couple_id": old["couple_id"],
            "game_type": old["game_type"],
            "player1_id": p1,
            "player1_name": old["player1_name"],
            "player2_id": p2,
            "player2_name": old["player2_name"],
            "status": "active",
            "version": 1,
            "processed_actions": [],
            "winner_id": None,
            "is_draw": False,
            "is_cooperative_win": False,
            "state": _init_game_state(old["game_type"], p1, p2, old.get("options") or {}),
            "options": old.get("options") or {},
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        db["arcade_sessions"].insert(0, new_sess)
        save_db_fn(db)
        send_json(201, {"status": "success", "session": _sanitize_session_for_viewer(new_sess, user["id"])})
        return True

    return False
