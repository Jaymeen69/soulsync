import copy
import random
from datetime import datetime, timezone

import auth_security_module
import chat_media_module
import quiz_module

PROTECTED_SECURITY_FEATURES = {
    "account_deletion",
    "consent_enforcement",
    "privacy_controls",
    "sos_emergency",
}

DEFAULT_FEATURES = [
    {"key": "registration", "name": "User Registration", "module": "Authentication", "description": "Allow new users to create accounts.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Registration is temporarily paused by administrators.", "allowed_roles": ["user"]},
    {"key": "google_signin", "name": "Google Sign-In", "module": "Authentication", "description": "OAuth login with Google accounts.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Google Sign-In is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "partner_pairing", "name": "Partner Pairing & QR", "module": "Couples", "description": "Manual invitation codes and QR partner connection.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Partner pairing is temporarily under maintenance.", "allowed_roles": ["user"]},
    {"key": "couple_chat", "name": "Couple Chat", "module": "Communication", "description": "Private real-time messaging between connected partners.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Couple Chat is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "chat_media", "name": "Chat Image & Audio Uploads", "module": "Communication", "description": "Image and voice note sharing in Couple Chat.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Media uploads are temporarily disabled.", "allowed_roles": ["user"]},
    {"key": "voice_calling", "name": "Voice Calling", "module": "Communication", "description": "WebRTC voice calling between partners.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Voice calling is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "video_calling", "name": "Video Calling", "module": "Communication", "description": "WebRTC video calling between partners.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Video calling is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "soulsafe_location", "name": "SoulSafe Live Location", "module": "SoulSafe", "description": "Consent-based live location & Safe Zones.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Location sharing is temporarily paused.", "allowed_roles": ["user"]},
    {"key": "driving_mode", "name": "Driving Mode & Speed Alerts", "module": "SoulSafe", "description": "Driving safety alerts and speed threshold monitoring.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Driving Mode is temporarily disabled.", "allowed_roles": ["user"]},
    {"key": "love_pulse", "name": "Love Pulse", "module": "Couple Activities", "description": "Send instant Love Pulses to your partner.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Love Pulse is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "mood_sync", "name": "Mood Sync", "module": "Couple Activities", "description": "Share current mood check-ins with partner.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Mood Sync is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "daily_questions", "name": "Daily Questions", "module": "Couple Activities", "description": "Daily couple reflection prompts.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Daily Questions are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "together_mode", "name": "Together Mode", "module": "Couple Activities", "description": "Truth or Dare, Would You Rather, Guess Your Partner.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Together Mode is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "custom_quizzes", "name": "Private Couple Quizzes", "module": "Quizzes", "description": "Partner-to-partner custom questionnaires.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Custom Quizzes are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "public_quizzes", "name": "Public Admin Quizzes", "module": "Quizzes", "description": "Curated public relationship quizzes.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Public Quizzes are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "game_arcade", "name": "Multiplayer Game Arcade", "module": "Games", "description": "Real-time multiplayer couple games.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Game Arcade is temporarily under maintenance.", "allowed_roles": ["user"]},
    {"key": "shared_memories", "name": "Shared Memories & Love Letters", "module": "Memories", "description": "Shared memory timeline, love letters & time capsules.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Shared Memories are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "photo_albums", "name": "Couple Photo Albums", "module": "Memories", "description": "Shared couple photo albums and galleries.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Photo Albums are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "love_letters", "name": "Private & Scheduled Love Letters", "module": "Memories", "description": "Digital love letter composer and scheduled delivery.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Love Letters are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "time_capsule", "name": "Time Capsule", "module": "Memories", "description": "Server-locked future unlock time capsules.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Time Capsule is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "virtual_gifts", "name": "Virtual Gift Shop", "module": "Memories", "description": "Send virtual gifts from the SoulSync catalog.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Virtual Gift Shop is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "surprise_box", "name": "Surprise Box", "module": "Memories", "description": "Personalized digital surprise boxes.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Surprise Box is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "appreciation_box", "name": "Appreciation Box", "module": "Memories", "description": "Partner appreciation notes and gratitude box.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Appreciation Box is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "memory_reminders", "name": "Memory Anniversary Reminders", "module": "Memories", "description": "On This Day and anniversary memory reminders.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Memory Reminders are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "listen_together", "name": "Listen Together Music Room", "module": "Music", "description": "Synchronized YouTube music rooms & playlists.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Listen Together is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "song_dedications", "name": "Song Dedications", "module": "Music", "description": "Dedicate songs with personal notes to your partner.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Song Dedications are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "shared_playlists", "name": "Shared Couple Playlists", "module": "Music", "description": "Collaborative couple playlists.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Shared Playlists are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "music_reactions", "name": "Music Reactions", "module": "Music", "description": "Live reactions in Listen Together rooms.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Music Reactions are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "music_discovery", "name": "Music Discovery", "module": "Music", "description": "Curated romantic categories and playlists.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Music Discovery is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "reunion_planner", "name": "Reunion Planner", "module": "Couple Activities", "description": "Plan physical meetings with partner confirmation.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Reunion Planner is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "meeting_countdown", "name": "Meeting Countdown", "module": "Couple Activities", "description": "Live countdown to next confirmed reunion.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Meeting Countdown is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "bucket_list", "name": "Shared Couple Bucket List", "module": "Couple Activities", "description": "Shared couple experiences and progress tracking.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Bucket List is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "our_little_world", "name": "Our Little World", "module": "Couple Activities", "description": "Personalized shared couple space.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Our Little World is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "relationship_wrapped", "name": "Relationship Wrapped", "module": "Couple Activities", "description": "Monthly, yearly, and custom relationship activity summaries.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Relationship Wrapped is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "couple_calendar", "name": "Couple Calendar", "module": "Couple Activities", "description": "Shared calendar for anniversaries, reunions, and dates.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Couple Calendar is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "shared_todo", "name": "Shared To-Do List", "module": "Couple Activities", "description": "Collaborative task management for couples.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Shared To-Do List is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "relationship_goals", "name": "Relationship Goals", "module": "Couple Activities", "description": "Shared goals and milestone progress.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Relationship Goals are temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "daily_checkin", "name": "Daily Check-In", "module": "Couple Activities", "description": "Optional daily relationship check-in integrated with Mood Sync.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Daily Check-In is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "couple_journal", "name": "Couple Journal", "module": "Memories", "description": "Private shared journal with drafts and favourites.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Couple Journal is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "virtual_date_planner", "name": "Virtual Date Planner", "module": "Couple Activities", "description": "Plan virtual dates linked with games and music.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Virtual Date Planner is temporarily unavailable.", "allowed_roles": ["user"]},
    {"key": "help_support", "name": "Help & Support", "module": "Application Settings", "description": "FAQs and user support tickets.", "enabled": True, "maintenance_mode": False, "unavailable_message": "Help & Support is temporarily unavailable.", "allowed_roles": ["user"]},
]

DEFAULT_GAME_CATALOG = [
    {"id": "tic_tac_toe", "title": "Tic-Tac-Toe", "category": "Quick Games", "enabled": True, "description": "3x3 online duel with winning line detection.", "instructions": "Take turns placing X and O. Align 3 to win!", "difficulties": ["standard"], "invite_expiry_sec": 600, "achievement_rules": "First Game Together"},
    {"id": "rock_paper_scissors", "title": "Rock Paper Scissors", "category": "Quick Games", "enabled": True, "description": "Single, Best-of-3, or Best-of-5 sealed reveal.", "instructions": "Choose Rock, Paper, or Scissors secretly. Both reveal simultaneously.", "difficulties": ["best_of_1", "best_of_3", "best_of_5"], "invite_expiry_sec": 600, "achievement_rules": "Game Night Champion"},
    {"id": "connect_four", "title": "Connect Four", "category": "Strategy Games", "enabled": True, "description": "7x6 gravity token drop & 4-in-a-row.", "instructions": "Drop discs into columns. Connect 4 horizontally, vertically, or diagonally.", "difficulties": ["standard"], "invite_expiry_sec": 600, "achievement_rules": "Game Night Champion"},
    {"id": "memory_match", "title": "Memory Match", "category": "Quick Games", "enabled": True, "description": "Shared randomized card pairs.", "instructions": "Flip 2 cards per turn to find matching pairs.", "difficulties": ["easy", "medium"], "invite_expiry_sec": 600, "achievement_rules": "First Game Together"},
    {"id": "dots_and_boxes", "title": "Dots & Boxes", "category": "Strategy Games", "enabled": True, "description": "Claim boxes & earn bonus turns.", "instructions": "Draw edges between dots. Completing a box grants a point and bonus turn.", "difficulties": ["3x3"], "invite_expiry_sec": 600, "achievement_rules": "Game Night Champion"},
    {"id": "draw_and_guess", "title": "Draw & Guess", "category": "Creative Games", "enabled": True, "description": "Shared sketch canvas, timer & word guessing.", "instructions": "Set a secret word and draw within 90s while your partner guesses.", "difficulties": ["90s"], "invite_expiry_sec": 600, "achievement_rules": "First Game Together"},
    {"id": "jigsaw_puzzle", "title": "Couple Jigsaw", "category": "Cooperative Games", "enabled": True, "description": "Cooperative drag-and-drop puzzle (3x3-5x5).", "instructions": "Drag puzzle pieces onto matching slots together.", "difficulties": ["easy", "medium", "hard"], "invite_expiry_sec": 600, "achievement_rules": "Puzzle Partners"},
    {"id": "ludo", "title": "Two-Player Ludo", "category": "Strategy Games", "enabled": True, "description": "4 tokens, safe cells, captures & server dice.", "instructions": "Roll 6 to enter from base. Capture opponent tokens outside safe cells. Reach Home with all 4 tokens.", "difficulties": ["standard"], "invite_expiry_sec": 600, "achievement_rules": "Game Night Champion"},
    {"id": "truth_or_dare", "title": "Truth or Dare", "category": "Together Mode", "enabled": True, "description": "Romantic couple Truth or Dare prompts.", "instructions": "Pick Truth or Dare and answer honestly together.", "difficulties": ["classic"], "invite_expiry_sec": 600, "achievement_rules": "Together Mode"},
    {"id": "would_you_rather", "title": "Would You Rather", "category": "Together Mode", "enabled": True, "description": "Fun couple dilemma choices.", "instructions": "Choose between two playful scenarios.", "difficulties": ["classic"], "invite_expiry_sec": 600, "achievement_rules": "Together Mode"},
    {"id": "guess_your_partner", "title": "Guess Your Partner", "category": "Together Mode", "enabled": True, "description": "How well do you know each other?", "instructions": "Predict your partner's answer and compare.", "difficulties": ["classic"], "invite_expiry_sec": 600, "achievement_rules": "Together Mode"},
]

DEFAULT_GIFT_CATALOG = [
    {"id": "gift_rose", "name": "Rose", "category": "Romantic", "emoji": "🌹", "description": "A timeless digital rose for your partner.", "display_order": 1, "featured": True, "enabled": True},
    {"id": "gift_heart", "name": "Heart", "category": "Affection", "emoji": "💖", "description": "Send a glowing pulse of love.", "display_order": 2, "featured": True, "enabled": True},
    {"id": "gift_teddy", "name": "Teddy Bear", "category": "Cozy", "emoji": "🧸", "description": "A soft cuddle to keep them company.", "display_order": 3, "featured": False, "enabled": True},
    {"id": "gift_chocolate", "name": "Chocolate", "category": "Sweet", "emoji": "🍫", "description": "Sweetest treat for your favourite person.", "display_order": 4, "featured": False, "enabled": True},
    {"id": "gift_letter", "name": "Love Letter", "category": "Romantic", "emoji": "💌", "description": "A sealed token of heartfelt words.", "display_order": 5, "featured": False, "enabled": True},
    {"id": "gift_hug", "name": "Warm Hug", "category": "Affection", "emoji": "🫂", "description": "A tight virtual embrace across any distance.", "display_order": 6, "featured": True, "enabled": True},
    {"id": "gift_kiss", "name": "Sweet Kiss", "category": "Affection", "emoji": "💋", "description": "A gentle kiss sent straight to their screen.", "display_order": 7, "featured": False, "enabled": True},
    {"id": "gift_bouquet", "name": "Bouquet", "category": "Romantic", "emoji": "💐", "description": "A fresh hand-tied bouquet of blooms.", "display_order": 8, "featured": False, "enabled": True},
    {"id": "gift_box", "name": "Gift Box", "category": "Celebration", "emoji": "🎁", "description": "A wrapped mystery token of care.", "display_order": 9, "featured": False, "enabled": True},
    {"id": "gift_cake", "name": "Anniversary Cake", "category": "Celebration", "emoji": "🎂", "description": "Celebrate milestones together.", "display_order": 10, "featured": False, "enabled": True},
    {"id": "gift_surprise", "name": "Romantic Surprise", "category": "Dreams", "emoji": "✨", "description": "A sparkling moment just for two.", "display_order": 11, "featured": True, "enabled": True},
]

DEFAULT_APP_SETTINGS = {
    "auth": {
        "allow_registration": True,
        "allow_login": True,
        "allow_google_signin": True,
        "otp_expiry_minutes": 5,
        "otp_resend_cooldown_sec": 60,
        "max_otp_resends": 5,
        "global_daily_email_limit": 400,
    },
    "chat": {
        "max_message_length": 2000,
        "max_image_kb": 650,
        "max_audio_kb": 1536,
        "max_storage_mb_per_couple": 250,
    },
    "safety": {
        "max_safe_zones": 5,
        "min_speed_threshold_kmh": 40,
        "max_speed_threshold_kmh": 140,
        "location_retention_days": 30,
        "sos_enabled": True,
    },
    "activities": {
        "mood_options": ["Happy", "Romantic", "Cozy", "Missing You", "Grateful", "Tired", "Stressed", "Excited"],
        "streak_grace_hours": 36,
        "milestone_days": [7, 30, 100, 365],
    },
    "quizzes": {
        "max_questions": 50,
        "max_title_len": 100,
        "default_pass_pct": 60,
    },
    "memories": {
        "max_memories_per_couple": 250,
        "max_photo_kb": 650,
        "max_attachments": 5,
        "max_albums": 30,
        "max_photos_per_album": 50,
        "max_letter_len": 4000,
        "min_capsule_hours": 1,
        "max_capsule_days": 1825,
        "max_appreciation_len": 500,
        "time_capsule_enabled": True,
    },
    "music": {
        "search_enabled": True,
        "playback_sync_enabled": True,
        "max_playlist_tracks": 100,
    },
    "notifications": {
        "categories": ["messages", "calls", "love_pulse", "mood_sync", "games", "safety", "anniversary", "system"],
        "templates": {
            "love_pulse": {"title": "Love Pulse!", "body": "Your partner sent you a Love Pulse.", "enabled": True},
            "games": {"title": "Game Invitation!", "body": "Your partner invited you to play.", "enabled": True},
            "safety": {"title": "SoulSafe Alert", "body": "Important safety update from your partner.", "enabled": True},
        },
    },
    "general": {
        "app_name": "SoulSync",
        "tagline": "Intimate Luminescence for Two",
        "supported_themes": ["light", "dark", "system"],
        "maintenance_mode": False,
        "maintenance_message": "SoulSync is undergoing scheduled maintenance. Please try again shortly.",
        "min_app_version": "1.0.0",
        "latest_app_version": "1.4.0",
        "update_announcement": "",
        "terms_url": "https://soulsync.app/terms",
        "privacy_url": "https://soulsync.app/privacy",
        "support_email": "support@soulsync.app",
    },
}


def _now_iso():
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def ensure_admin_config_db(db):
    flags = db.setdefault("feature_flags", [])
    existing_keys = {f.get("key") for f in flags}
    for df in DEFAULT_FEATURES:
        if df["key"] not in existing_keys:
            rec = copy.deepcopy(df)
            rec["updated_at"] = _now_iso()
            rec["updated_by"] = "system"
            rec["history"] = []
            flags.append(rec)

    settings = db.setdefault("app_settings", {})
    for sec_k, sec_v in DEFAULT_APP_SETTINGS.items():
        if sec_k not in settings or not isinstance(settings[sec_k], dict):
            settings[sec_k] = copy.deepcopy(sec_v)
        else:
            for k, v in sec_v.items():
                settings[sec_k].setdefault(k, copy.deepcopy(v))

    games = db.setdefault("game_catalog", [])
    g_ids = {g.get("id") for g in games}
    for dg in DEFAULT_GAME_CATALOG:
        if dg["id"] not in g_ids:
            games.append(copy.deepcopy(dg))

    gifts = db.setdefault("gift_catalog", [])
    gift_ids = {g.get("id") for g in gifts}
    for dgi in DEFAULT_GIFT_CATALOG:
        if dgi["id"] not in gift_ids:
            gifts.append(copy.deepcopy(dgi))

    db.setdefault("public_quizzes", [])
    db.setdefault("public_quiz_attempts", [])
    db.setdefault("admin_audit_logs", [])


def record_audit(db, admin_email, action, target, summary):
    ensure_admin_config_db(db)
    db["admin_audit_logs"].insert(0, {
        "id": f"aud_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
        "admin": admin_email or "admin",
        "action": action,
        "target": target,
        "details": summary,
        "created_at": _now_iso(),
    })
    db["admin_audit_logs"] = db["admin_audit_logs"][:300]


def is_feature_enabled(db, feature_key):
    ensure_admin_config_db(db)
    if db["app_settings"]["general"].get("maintenance_mode"):
        return False, db["app_settings"]["general"].get("maintenance_message") or "System under maintenance."
    f = next((x for x in db["feature_flags"] if x.get("key") == feature_key), None)
    if not f:
        return True, None
    if not f.get("enabled", True) or f.get("maintenance_mode", False):
        return False, f.get("unavailable_message") or f"{f.get('name', feature_key)} is currently disabled."
    return True, None


def enforce_feature(db, feature_key, send_json):
    ok, msg = is_feature_enabled(db, feature_key)
    if not ok:
        send_json(503, {"error": msg, "feature_disabled": True, "feature": feature_key})
        return False
    return True


ROUTE_FEATURE_MAP = [
    ("/api/register", "registration"),
    ("/api/auth/google", "google_signin"),
    ("/api/couple/request", "partner_pairing"),
    ("/api/couple/qr-connect", "partner_pairing"),
    ("/api/chat/upload-media", "chat_media"),
    ("/api/chat/", "couple_chat"),
    ("/api/calls/end", None),  # Never block ending an active call
    ("/api/calls/", "voice_calling"),
    ("/api/safety/sos", None),  # Protected SOS emergency cannot be disabled
    ("/api/safety/consent", None),  # Never block consent withdrawal
    ("/api/safety/driving", "driving_mode"),
    ("/api/safety/", "soulsafe_location"),
    ("/api/music/dedications", "song_dedications"),
    ("/api/music/playlists", "shared_playlists"),
    ("/api/music/room/reaction", "music_reactions"),
    ("/api/music/discovery", "music_discovery"),
    ("/api/music/", "listen_together"),
    ("/api/pulse", "love_pulse"),
    ("/api/mood", "mood_sync"),
    ("/api/questions", "daily_questions"),
    ("/api/memories/reminders", "memory_reminders"),
    ("/api/memories", "shared_memories"),
    ("/api/albums", "photo_albums"),
    ("/api/timeline", "shared_memories"),
    ("/api/letters", "love_letters"),
    ("/api/capsules", "time_capsule"),
    ("/api/surprises", "surprise_box"),
    ("/api/appreciations", "appreciation_box"),
    ("/api/gifts", "virtual_gifts"),
    ("/api/games/", "together_mode"),
    ("/api/reunions", "reunion_planner"),
    ("/api/countdown", "meeting_countdown"),
    ("/api/bucket-list", "bucket_list"),
    ("/api/our-world", "our_little_world"),
    ("/api/wrapped", "relationship_wrapped"),
    ("/api/calendar", "couple_calendar"),
    ("/api/todos", "shared_todo"),
    ("/api/goals", "relationship_goals"),
    ("/api/checkins", "daily_checkin"),
    ("/api/journal", "couple_journal"),
    ("/api/virtual-dates", "virtual_date_planner"),
    ("/api/faqs", "help_support"),
    ("/api/support", "help_support"),
]


def enforce_route_feature(path, db, send_json):
    if path.startswith("/api/admin") or path in ("/health", "/api/health", "/api/app-config"):
        return True
    for prefix, fkey in ROUTE_FEATURE_MAP:
        if path.startswith(prefix):
            if fkey is None:
                return True
            return enforce_feature(db, fkey, send_json)
    return True


def is_game_enabled(db, game_type):
    ensure_admin_config_db(db)
    g = next((x for x in db["game_catalog"] if x.get("id") == game_type), None)
    if g and not g.get("enabled", True):
        return False, f"{g.get('title', game_type)} is currently disabled by administrators."
    return True, None


def get_public_app_config(db):
    ensure_admin_config_db(db)
    features_map = {
        f["key"]: {
            "enabled": bool(f.get("enabled", True)),
            "maintenance_mode": bool(f.get("maintenance_mode", False)),
            "unavailable_message": f.get("unavailable_message") or "",
        }
        for f in db["feature_flags"]
    }
    pub_quizzes = [q for q in db["public_quizzes"] if q.get("status") == "published"]
    return {
        "status": "success",
        "features": features_map,
        "settings": db["app_settings"],
        "games": [g for g in db["game_catalog"] if g.get("enabled", True)],
        "gifts": [g for g in db["gift_catalog"] if g.get("enabled", True)],
        "public_quizzes_count": len(pub_quizzes),
    }


def _validate_settings_patch(section, patch):
    if section == "auth":
        exp = int(patch.get("otp_expiry_minutes", 5))
        if exp < 1 or exp > 5:
            return "OTP expiry cannot exceed the approved 5-minute security limit (1-5 min)."
        cd = int(patch.get("otp_resend_cooldown_sec", 60))
        if cd < 60 or cd > 300:
            return "OTP resend cooldown must be at least 60 seconds (60-300s)."
        mr = int(patch.get("max_otp_resends", 5))
        if mr < 1 or mr > 5:
            return "Max OTP resends cannot exceed 5 attempts."
        gd = int(patch.get("global_daily_email_limit", 400))
        if gd < 1 or gd > 400:
            return "Global 24-hour email limit cannot exceed 400 emails."
    elif section == "chat":
        ml = int(patch.get("max_message_length", 2000))
        if ml < 100 or ml > 4000:
            return "Max message length must be between 100 and 4000."
        img = int(patch.get("max_image_kb", 650))
        aud = int(patch.get("max_audio_kb", 1536))
        if img < 50 or img > 650:
            return "Image upload limit cannot exceed the approved 650 KB safety limit."
        if aud < 100 or aud > 1536:
            return "Voice message limit cannot exceed the approved 1.5 MB (1536 KB) limit."
    elif section == "safety":
        sz = int(patch.get("max_safe_zones", 5))
        if sz < 1 or sz > 10:
            return "Max safe zones must be between 1 and 10."
        lo = int(patch.get("min_speed_threshold_kmh", 40))
        hi = int(patch.get("max_speed_threshold_kmh", 140))
        if lo < 20 or hi > 200 or lo >= hi:
            return "Speed threshold bounds must satisfy 20 <= min < max <= 200."
        ret = int(patch.get("location_retention_days", 30))
        if ret < 1 or ret > 90:
            return "Location retention days must be between 1 and 90."
    elif section == "quizzes":
        mq = int(patch.get("max_questions", 50))
        if mq < 1 or mq > 50:
            return "Max quiz questions must be between 1 and 50."
    return None


def handle_admin_config_get(handler, path, query, db, verify_admin_fn, send_json):
    ensure_admin_config_db(db)

    if path == "/api/app-config":
        send_json(200, get_public_app_config(db))
        return True

    if path == "/api/public-quizzes":
        if not enforce_feature(db, "public_quizzes", send_json):
            return True
        cat = (query.get("category", [""])[0] or "").strip().casefold()
        published = []
        for q in db["public_quizzes"]:
            if q.get("status") != "published":
                continue
            if cat and (q.get("category") or "").casefold() != cat:
                continue
            sanitized = quiz_module._sanitize_quiz_for_viewer(q, "__public_user__")
            published.append(sanitized)
        send_json(200, {"status": "success", "quizzes": published})
        return True

    if path == "/api/admin/config":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        send_json(200, {
            "status": "success",
            "features": db["feature_flags"],
            "settings": db["app_settings"],
            "games": db["game_catalog"],
            "gifts": db["gift_catalog"],
            "audit_logs": db["admin_audit_logs"][:50],
        })
        return True

    if path == "/api/admin/public-quizzes":
        admin = verify_admin_fn(handler, db)
        if not admin:
            send_json(401, {"error": "Admin authentication required."})
            return True
        status_f = (query.get("status", [""])[0] or "").strip().lower()
        search = (query.get("q", [""])[0] or "").strip().casefold()
        items = db["public_quizzes"]
        if status_f:
            items = [q for q in items if q.get("status") == status_f]
        if search:
            items = [q for q in items if search in (q.get("title") or "").casefold() or search in (q.get("category") or "").casefold()]
        send_json(200, {"status": "success", "quizzes": items, "total_attempts": len(db["public_quiz_attempts"])})
        return True

    return False


def handle_admin_config_post(handler, path, data, db, save_db_fn, verify_admin_fn, send_json):
    ensure_admin_config_db(db)

    if path == "/api/public-quizzes/submit":
        if not enforce_feature(db, "public_quizzes", send_json):
            return True
        user, err = auth_security_module.verify_user_session_token(handler, db)
        if not user:
            send_json(401, {"error": err or "Authentication required."})
            return True
        qid = (data.get("quiz_id") or "").strip()
        quiz = next((q for q in db["public_quizzes"] if q.get("id") == qid and q.get("status") == "published"), None)
        if not quiz:
            send_json(404, {"error": "Published public quiz not found."})
            return True
        qs = quiz.get("published_snapshot") or quiz.get("questions") or []
        scored = quiz_module._score_attempt(qs, data.get("answers") or {}, set(data.get("hints_used") or []))
        att = {
            "id": f"pqatt_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
            "quiz_id": qid,
            "user_id": user["id"],
            **scored,
            "submitted_at": _now_iso(),
        }
        db["public_quiz_attempts"].insert(0, att)
        quiz["attempts_count"] = int(quiz.get("attempts_count", 0)) + 1
        save_db_fn(db)
        send_json(200, {"status": "success", "attempt": att})
        return True

    if not path.startswith("/api/admin/"):
        return False

    admin = verify_admin_fn(handler, db)
    if not admin:
        send_json(401, {"error": "Admin authentication required."})
        return True
    admin_email = admin.get("email") or "admin"

    if path == "/api/admin/features/update":
        key = (data.get("key") or "").strip()
        if key in PROTECTED_SECURITY_FEATURES:
            send_json(403, {"error": "Essential security and consent protections cannot be disabled."})
            return True
        feat = next((f for f in db["feature_flags"] if f.get("key") == key), None)
        if not feat:
            send_json(404, {"error": "Feature not found."})
            return True
        prev = {"enabled": feat.get("enabled"), "maintenance_mode": feat.get("maintenance_mode")}
        if "enabled" in data:
            feat["enabled"] = bool(data["enabled"])
        if "maintenance_mode" in data:
            feat["maintenance_mode"] = bool(data["maintenance_mode"])
        if "unavailable_message" in data:
            feat["unavailable_message"] = str(data["unavailable_message"]).strip()[:200]
        if isinstance(data.get("allowed_roles"), list):
            feat["allowed_roles"] = data["allowed_roles"]
        feat["updated_at"] = _now_iso()
        feat["updated_by"] = admin_email
        feat.setdefault("history", []).insert(0, {"at": _now_iso(), "by": admin_email, "from": prev, "to": {"enabled": feat["enabled"], "maintenance_mode": feat["maintenance_mode"]}})
        feat["history"] = feat["history"][:20]
        record_audit(db, admin_email, "feature_toggle", key, f"enabled={feat['enabled']}, maintenance={feat['maintenance_mode']}")
        save_db_fn(db)
        send_json(200, {"status": "success", "feature": feat})
        return True

    if path == "/api/admin/settings/update":
        section = (data.get("section") or "").strip()
        patch = data.get("values") or {}
        if section not in db["app_settings"] or not isinstance(patch, dict):
            send_json(400, {"error": "Invalid settings section."})
            return True
        v_err = _validate_settings_patch(section, patch)
        if v_err:
            send_json(400, {"error": v_err})
            return True
        db["app_settings"][section].update(patch)
        record_audit(db, admin_email, "settings_update", section, f"Updated {list(patch.keys())}")
        save_db_fn(db)
        send_json(200, {"status": "success", "section": section, "values": db["app_settings"][section]})
        return True

    if path == "/api/admin/games/update":
        gid = (data.get("id") or "").strip()
        game = next((g for g in db["game_catalog"] if g.get("id") == gid), None)
        if not game:
            send_json(404, {"error": "Game not found in catalog."})
            return True
        for field in ("enabled", "title", "description", "instructions", "difficulties", "invite_expiry_sec", "achievement_rules"):
            if field in data:
                game[field] = data[field]
        record_audit(db, admin_email, "game_update", gid, f"enabled={game.get('enabled')}")
        save_db_fn(db)
        send_json(200, {"status": "success", "game": game})
        return True

    if path == "/api/admin/gifts/upsert":
        gid = (data.get("id") or "").strip() or f"gift_{random.randint(1000, 9999)}"
        name = (data.get("name") or "").strip()
        if not name:
            send_json(400, {"error": "Gift name is required."})
            return True
        existing = next((g for g in db["gift_catalog"] if g.get("id") == gid), None)
        rec = {
            "id": gid,
            "name": name[:60],
            "category": (data.get("category") or "Romantic").strip()[:40],
            "emoji": (data.get("emoji") or "🎁").strip()[:8],
            "description": (data.get("description") or "").strip()[:200],
            "enabled": bool(data.get("enabled", True)),
        }
        if existing:
            existing.update(rec)
        else:
            db["gift_catalog"].append(rec)
        record_audit(db, admin_email, "gift_upsert", gid, name)
        save_db_fn(db)
        send_json(200, {"status": "success", "gift": rec})
        return True

    if path == "/api/admin/gifts/delete":
        gid = (data.get("id") or "").strip()
        before = len(db["gift_catalog"])
        db["gift_catalog"] = [g for g in db["gift_catalog"] if g.get("id") != gid]
        if len(db["gift_catalog"]) == before:
            send_json(404, {"error": "Gift not found."})
            return True
        record_audit(db, admin_email, "gift_delete", gid, "Deleted gift")
        save_db_fn(db)
        send_json(200, {"status": "success"})
        return True

    if path == "/api/admin/public-quizzes/upsert":
        qid = (data.get("id") or "").strip()
        title = (data.get("title") or "").strip()
        category = (data.get("category") or "Relationship").strip()
        desc = (data.get("description") or "").strip()
        status_req = (data.get("status") or "draft").strip().lower()
        questions = data.get("questions") or []
        if status_req == "published" and not title:
            send_json(400, {"error": "Quiz title is required before publishing."})
            return True
        ok_q, q_err = quiz_module.validate_questions(questions, require_complete=(status_req == "published"))
        if not ok_q:
            send_json(400, {"error": q_err})
            return True
        norm_qs = []
        for idx, q in enumerate(questions):
            qc = copy.deepcopy(q)
            qc["id"] = qc.get("id") or f"pq_{idx + 1}_{random.randint(100, 999)}"
            norm_qs.append(qc)

        existing = next((q for q in db["public_quizzes"] if q.get("id") == qid), None) if qid else None
        if existing:
            existing["title"] = title or existing["title"]
            existing["category"] = category
            existing["description"] = desc
            existing["questions"] = norm_qs
            existing["status"] = status_req if status_req in ("draft", "published", "archived") else existing["status"]
            if existing["status"] == "published":
                existing["published_snapshot"] = copy.deepcopy(norm_qs)
            existing["updated_at"] = _now_iso()
            rec = existing
        else:
            rec = {
                "id": f"pquiz_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}",
                "title": title or "Untitled Public Quiz",
                "category": category,
                "description": desc,
                "questions": norm_qs,
                "published_snapshot": copy.deepcopy(norm_qs) if status_req == "published" else None,
                "status": status_req if status_req in ("draft", "published", "archived") else "draft",
                "attempts_count": 0,
                "created_by": admin_email,
                "created_at": _now_iso(),
                "updated_at": _now_iso(),
            }
            db["public_quizzes"].insert(0, rec)
        record_audit(db, admin_email, "public_quiz_upsert", rec["id"], f"{rec['title']} ({rec['status']})")
        save_db_fn(db)
        send_json(200 if existing else 201, {"status": "success", "quiz": rec})
        return True

    if path == "/api/admin/public-quizzes/status":
        qid = (data.get("id") or "").strip()
        action = (data.get("action") or "").strip().lower()
        quiz = next((q for q in db["public_quizzes"] if q.get("id") == qid), None)
        if not quiz:
            send_json(404, {"error": "Public quiz not found."})
            return True
        if action == "publish":
            ok_q, q_err = quiz_module.validate_questions(quiz.get("questions") or [], require_complete=True)
            if not ok_q:
                send_json(400, {"error": q_err})
                return True
            quiz["status"] = "published"
            quiz["published_snapshot"] = copy.deepcopy(quiz["questions"])
        elif action == "unpublish":
            quiz["status"] = "draft"
        elif action == "archive":
            quiz["status"] = "archived"
        elif action == "duplicate":
            dup = copy.deepcopy(quiz)
            dup["id"] = f"pquiz_{int(datetime.now(timezone.utc).timestamp())}_{random.randint(100, 999)}"
            dup["title"] = f"{quiz['title']} (Copy)"[:100]
            dup["status"] = "draft"
            dup["attempts_count"] = 0
            dup["created_at"] = _now_iso()
            db["public_quizzes"].insert(0, dup)
            record_audit(db, admin_email, "public_quiz_duplicate", dup["id"], dup["title"])
            save_db_fn(db)
            send_json(201, {"status": "success", "quiz": dup})
            return True
        elif action == "delete":
            db["public_quizzes"] = [q for q in db["public_quizzes"] if q.get("id") != qid]
            record_audit(db, admin_email, "public_quiz_delete", qid, "Deleted public quiz")
            save_db_fn(db)
            send_json(200, {"status": "success"})
            return True
        else:
            send_json(400, {"error": "Unsupported quiz action."})
            return True
        quiz["updated_at"] = _now_iso()
        record_audit(db, admin_email, f"public_quiz_{action}", qid, quiz["title"])
        save_db_fn(db)
        send_json(200, {"status": "success", "quiz": quiz})
        return True

    return False
