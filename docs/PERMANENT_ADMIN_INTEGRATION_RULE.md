# SoulSync — Permanent User App & Admin Panel Integration Rule

**Effective Permanently (Phase 1–4 & All Future Phases 5, 6, 7+)**

## 1. Mandatory 12-Point Completion Checklist for Every Feature
No feature may be marked complete unless all 12 items are implemented and verified together as one integrated system:
1. User App UI (`lib/features/...`)
2. User App functionality & client-side validation
3. Backend APIs (`server/...`)
4. Database schema / persistence (`db.json` / PostgreSQL)
5. Applicable Admin Panel management UI (`soulsync_admin/index.html`)
6. Centralized Feature Availability flag in `admin_config_module.py` (`DEFAULT_FEATURES` + `ROUTE_FEATURE_MAP`)
7. Shared field validation synchronization between User App, Backend, and Admin Panel
8. Security, RBAC, and strict privacy redaction (never expose passwords, OTPs, tokens, private chats, private media, precise GPS, mood notes, love letters, private quiz Q&As, or private drawings to admins)
9. Operational monitoring & audit logging (`admin_audit_logs`)
10. Automated integration & widget tests
11. Previous-phase regression tests
12. Updated Requirement Traceability Matrix & QA documentation

## 2. Protected Controls (Never Disableable via Ordinary Feature Toggles)
- `account_deletion`
- `consent_enforcement`
- `privacy_controls`
- `sos_emergency`

## 3. Standardized 13-Module Admin Sidebar Structure
Every future feature must be placed under its appropriate primary module (no new top-level sidebar items):
1. Dashboard
2. Users & Couples
3. Authentication
4. Communication
5. SoulSafe
6. Couple Activities
7. Quiz & Games
8. Memories & Gifts
9. Music Management
10. Notifications
11. Feature Management
12. Security & Administration
13. Application Settings

## 4. Disabled Components Register
- **Flat Legacy 17-Button Sidebar & APK Download Card (`soulsync_admin/index.html` lines 110–130):** Disabled via `<!-- DISABLED: Admin Panel Restructuring — Retained for potential future use. -->` and replaced by `ADMIN_MENU` collapsible 13-module navigation. Restoration: uncomment legacy nav block and disable `renderSidebarNav()`.
- **Static Hardcoded Memories/Letters Counters (`soulsync_admin/index.html` `#tab-memories`):** Replaced by live `/api/admin/phase5/overview` database metrics.
