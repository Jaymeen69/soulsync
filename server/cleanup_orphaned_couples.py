"""
SoulSync Database Integrity Audit & Dry-Run Cleanup Tool.
Inspects couples, user-to-couple / couple-to-user references, and dependent records.
Default mode is --dry-run (read-only). Never modifies production data without explicit --apply.
"""

import argparse
import json
import os
import sys


def audit_and_plan(data):
    users = {u["id"]: u for u in data.get("users", []) if isinstance(u, dict) and u.get("id")}
    couples = data.get("couples", [])

    # Count dependent records per couple_id across all list collections
    dep_counts = {}
    for col_key, val in data.items():
        if col_key in ("users", "couples") or not isinstance(val, list):
            continue
        for item in val:
            if isinstance(item, dict):
                cid = item.get("couple_id")
                if cid:
                    dep_counts.setdefault(cid, {})
                    dep_counts[cid][col_key] = dep_counts[cid].get(col_key, 0) + 1

    # Reverse map: couple_id -> list of user ids pointing to it
    user_refs = {}
    for uid, u in users.items():
        cid = u.get("couple_id")
        if cid:
            user_refs.setdefault(cid, []).append(uid)

    plan = {
        "valid_active": [],
        "historical_half_couple_with_refs": [],
        "archived_disconnected": [],
        "safe_orphan_delete_candidates": [],
    }

    for c in couples:
        cid = c.get("id")
        status = c.get("status", "")
        p1 = c.get("p1_id")
        p2 = c.get("p2_id")
        p1_ok = p1 in users
        p2_ok = p2 in users
        u_refs = user_refs.get(cid, [])
        deps = dep_counts.get(cid, {})

        entry = {
            "couple_id": cid,
            "status": status,
            "p1_id": p1 if p1_ok else None,
            "p2_id": p2 if p2_ok else None,
            "user_refs": u_refs,
            "dependent_records": deps,
        }

        if p1_ok and p2_ok and p1 != p2 and "Active" in status:
            plan["valid_active"].append(entry)
        elif "Archived" in status:
            plan["archived_disconnected"].append(entry)
        elif not u_refs and not deps:
            plan["safe_orphan_delete_candidates"].append(entry)
        else:
            plan["historical_half_couple_with_refs"].append(entry)

    return plan


def main():
    parser = argparse.ArgumentParser(description="SoulSync couple integrity audit & dry-run cleanup")
    parser.add_argument("--source", required=True, help="Path to backup or database JSON file")
    parser.add_argument("--apply", action="store_true", help="Apply safe orphan removal to --source (disabled by default)")
    args = parser.parse_args()

    if not os.path.exists(args.source):
        print(f"ERROR: Source file not found: {args.source}")
        sys.exit(1)

    with open(args.source, "r", encoding="utf-8") as f:
        data = json.load(f)

    plan = audit_and_plan(data)
    print("=== SOULSYNC DATABASE INTEGRITY AUDIT ===")
    print(f"Total Users                     : {len(data.get('users', []))}")
    print(f"Total Couples                   : {len(data.get('couples', []))}")
    print(f"Valid Active 2-Partner Couples  : {len(plan['valid_active'])} -> {[x['couple_id'] for x in plan['valid_active']]}")
    print(f"Archived (Disconnected)         : {len(plan['archived_disconnected'])} -> {[x['couple_id'] for x in plan['archived_disconnected']]}")
    print(f"Historical Half-Couples w/ Refs : {len(plan['historical_half_couple_with_refs'])}")
    for h in plan["historical_half_couple_with_refs"]:
        print(f"  - {h['couple_id']} ({h['status']}): users={h['user_refs']}, deps={h['dependent_records']}")
    print(f"Safe Orphan Cleanup Candidates  : {len(plan['safe_orphan_delete_candidates'])}")
    for o in plan["safe_orphan_delete_candidates"]:
        print(f"  - {o['couple_id']} ({o['status']}): users={o['user_refs']}, deps={o['dependent_records']}")

    if not args.apply:
        print("\n[DRY-RUN COMPLETE] Zero records modified. Run with --apply only after explicit approval.")
        return

    remove_ids = {x["couple_id"] for x in plan["safe_orphan_delete_candidates"]}
    data["couples"] = [c for c in data.get("couples", []) if c.get("id") not in remove_ids]
    with open(args.source, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    print(f"\n[APPLIED] Removed {len(remove_ids)} orphaned couple records: {sorted(remove_ids)}")


if __name__ == "__main__":
    main()
