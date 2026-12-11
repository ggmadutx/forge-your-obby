#!/usr/bin/env python3
"""
Sprint 05A — deterministic certification harness (out-of-band; not Rojo-synced).

Mirrors pure logic from:
  ArchitectRecognition.luau, CourseCompetition.luau, GameConfig week/rust contracts.

Run:  python3 tests/run_certification_tests.py
Exit 0 = all PASS. Does NOT claim Studio/runtime or analytics delivery.
"""

from __future__ import annotations

import math
import sys
from typing import Any, Dict, List, Optional, Tuple

PASSED = 0
FAILED = 0
RESULTS: List[Tuple[str, str, str]] = []


def record(name: str, ok: bool, detail: str = "") -> None:
    global PASSED, FAILED
    status = "PASS" if ok else "FAIL"
    if ok:
        PASSED += 1
    else:
        FAILED += 1
    RESULTS.append((name, status, detail))
    print(f"[{status}] {name}" + (f" — {detail}" if detail else ""))


# --- Mirrors (keep in sync with Luau; certification documents divergence as FAIL) ---

RANK_ORDER = [
    "Apprentice",
    "Forgemaster",
    "CourseEngineer",
    "ArenaArchitect",
    "LegendaryArchitect",
]

THRESHOLDS = {
    "EngineerUniquePieces": 4,
    "EngineerLifeClears": 3,
    "ArenaLifeAttempts": 5,
    "LegendaryLifeClears": 12,
    "LegendaryLifeAttempts": 20,
}


def rank_index(rank: str) -> int:
    try:
        return RANK_ORDER.index(rank) + 1
    except ValueError:
        return 0


def max_rank(a: str, b: str) -> str:
    if rank_index(a) >= rank_index(b):
        return a if rank_index(a) > 0 else "Apprentice"
    return b


def evaluate_rank(ev: Dict[str, Any]) -> str:
    life_clears = max(0, int(ev.get("CompLifeClears", 0)))
    life_attempts = max(0, int(ev.get("CompLifeAttempts", 0)))
    unique = max(0, int(ev.get("UniquePieceTypes", 0)))
    legendary_clears = max(8, int(THRESHOLDS["LegendaryLifeClears"]))
    legendary_attempts = max(15, int(THRESHOLDS["LegendaryLifeAttempts"]))
    arena_attempts = max(3, int(THRESHOLDS["ArenaLifeAttempts"]))
    engineer_clears = max(2, int(THRESHOLDS["EngineerLifeClears"]))
    engineer_unique = max(3, int(THRESHOLDS["EngineerUniquePieces"]))
    legendary_clear_floor = max(2, legendary_clears // 3)

    if (
        ev.get("CourseVerified")
        and ev.get("HasManualPiece")
        and (
            life_clears >= legendary_clears
            or (
                life_attempts >= legendary_attempts
                and ev.get("HasVerifiedBestTime")
                and life_clears >= legendary_clear_floor
            )
        )
    ):
        return "LegendaryArchitect"

    if ev.get("CourseVerified") and ev.get("HasManualPiece") and life_attempts >= arena_attempts:
        return "ArenaArchitect"

    if unique >= engineer_unique or life_clears >= engineer_clears:
        return "CourseEngineer"

    if ev.get("HasHeavyPushGate") or (ev.get("CourseVerified") and ev.get("HasManualPiece")):
        return "Forgemaster"

    if int(ev.get("FtueStep", 0)) >= 5 or ev.get("HasManualPiece") or ev.get("CourseVerified"):
        return "Apprentice"

    return "Apprentice"


def get_utc_week_index(unix_now: int) -> int:
    return int(math.floor(max(0, unix_now) / (86400 * 7)))


def ensure_weekly_week(meta: Dict[str, Any], week_index: int) -> bool:
    week = int(week_index)
    if meta.get("WeeklyWeekUtc") == week:
        return False
    meta["WeeklyWeekUtc"] = week
    meta["Weekly"] = {
        "PlaceVerify": False,
        "GuestClearOther": False,
        "EditAfterGuest": False,
        "PersonalBest": False,
        "VarietyTypes": {},
        "ShowcaseOrMastery": False,
    }
    return True


def classify(provisional: str, clears: int, wipes: int, min_attempts: int = 5) -> Tuple[str, str]:
    evidence = clears + wipes
    if evidence < min_attempts:
        return provisional, "Composition"
    rate = clears / evidence
    outcome = "Easy" if rate >= 0.55 else ("Hard" if rate <= 0.25 else "Medium")
    order = {"Empty": 0, "Easy": 1, "Medium": 2, "Hard": 3, "Showcase": 2}
    p = order.get(provisional, 1)
    o = order.get(outcome, 2)
    if abs(p - o) > 1:
        o = p + (1 if o > p else -1)
    blended = "Easy" if o <= 1 else ("Hard" if o >= 3 else "Medium")
    if provisional == "Empty":
        return "Empty", "Composition"
    return blended, "Outcome"


def reset_revision(meta: Dict[str, Any], new_rev: int) -> None:
    meta["Rev"] = int(new_rev)
    meta["RevAttempts"] = 0
    meta["RevClears"] = 0
    meta["RevWipes"] = 0
    meta["RevAbandons"] = 0
    meta["FastestGuestClear"] = None
    # Lifetime preserved
    meta.setdefault("LifetimeAttempts", 0)
    meta.setdefault("LifetimeClears", 0)


def rust_mine_multiplier(enabled: bool, stacks: int, penalty: float = 0.08) -> float:
    if not enabled:
        return 1.0
    if stacks <= 0:
        return 1.0
    return max(0.5, min(1.0, 1 - stacks * penalty))


def hydrate_retention(raw: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    meta = {
        "ArchitectRank": "Apprentice",
        "WeeklyWeekUtc": -1,
        "Weekly": {
            "PlaceVerify": False,
            "GuestClearOther": False,
            "EditAfterGuest": False,
            "PersonalBest": False,
            "VarietyTypes": {},
            "ShowcaseOrMastery": False,
        },
        "LastReturnSummaryAt": 0,
    }
    if not isinstance(raw, dict):
        return meta
    rank = raw.get("ArchitectRank")
    if isinstance(rank, str) and rank_index(rank) > 0:
        meta["ArchitectRank"] = rank
    meta["WeeklyWeekUtc"] = int(raw.get("WeeklyWeekUtc", -1) or -1)
    return meta


def main() -> int:
    # Recognition hierarchy
    record(
        "REC-01 Apprentice via FTUE",
        evaluate_rank({"FtueStep": 5}) == "Apprentice",
    )
    record(
        "REC-02 Forgemaster via HeavyPushGate",
        evaluate_rank({"FtueStep": 5, "HasHeavyPushGate": True}) == "Forgemaster",
    )
    record(
        "REC-03 Forgemaster via verified+manual (overlap path)",
        evaluate_rank({"CourseVerified": True, "HasManualPiece": True}) == "Forgemaster",
    )
    record(
        "REC-04 CourseEngineer via unique pieces",
        evaluate_rank({"UniquePieceTypes": 4}) == "CourseEngineer",
    )
    record(
        "REC-05 ArenaArchitect needs verified+manual+attempts",
        evaluate_rank(
            {"CourseVerified": True, "HasManualPiece": True, "CompLifeAttempts": 5}
        )
        == "ArenaArchitect",
    )
    # Integrity: GuestCompletions alone must NOT grant Legendary
    farm = evaluate_rank(
        {
            "GuestCompletions": 999,
            "CompLifeClears": 0,
            "CompLifeAttempts": 0,
            "CourseVerified": False,
            "HasManualPiece": False,
        }
    )
    record(
        "REC-06 Legendary blocked on GuestCompletions-alone farm",
        farm != "LegendaryArchitect",
        f"got={farm}",
    )
    # Integrity: clears without verified/manual must NOT grant Legendary
    farm2 = evaluate_rank({"CompLifeClears": 50, "HasManualPiece": False, "CourseVerified": False})
    record(
        "REC-07 Legendary blocked without verified+manual",
        farm2 != "LegendaryArchitect",
        f"got={farm2}",
    )
    record(
        "REC-08 Legendary via verified+manual+clears",
        evaluate_rank(
            {
                "CourseVerified": True,
                "HasManualPiece": True,
                "CompLifeClears": 12,
            }
        )
        == "LegendaryArchitect",
    )
    # Attempts+PB without clear floor blocked
    farm3 = evaluate_rank(
        {
            "CourseVerified": True,
            "HasManualPiece": True,
            "CompLifeAttempts": 20,
            "HasVerifiedBestTime": True,
            "CompLifeClears": 0,
        }
    )
    record(
        "REC-09 Legendary blocked on attempts+PB without clear floor",
        farm3 != "LegendaryArchitect",
        f"got={farm3}",
    )
    record(
        "REC-10 Rank monotonicity MaxRank",
        max_rank("ArenaArchitect", "Forgemaster") == "ArenaArchitect"
        and max_rank("Apprentice", "CourseEngineer") == "CourseEngineer",
    )

    # Weekly period
    w1 = get_utc_week_index(0)
    w2 = get_utc_week_index(86400 * 7)
    record("WEEK-01 GetUtcWeekIndex advances by 1 per 7d", w2 == w1 + 1, f"{w1}->{w2}")
    meta = hydrate_retention(None)
    rolled = ensure_weekly_week(meta, 100)
    record("WEEK-02 EnsureWeeklyWeek first assign", rolled is True and meta["WeeklyWeekUtc"] == 100)
    meta["Weekly"]["PlaceVerify"] = True
    rolled2 = ensure_weekly_week(meta, 100)
    record("WEEK-03 Same week idempotent (flags kept)", rolled2 is False and meta["Weekly"]["PlaceVerify"] is True)
    rolled3 = ensure_weekly_week(meta, 101)
    record(
        "WEEK-04 Week rollover clears flags",
        rolled3 is True and meta["Weekly"]["PlaceVerify"] is False and meta["WeeklyWeekUtc"] == 101,
    )

    # Competitive revision vs lifetime
    comp = {"LifetimeAttempts": 9, "LifetimeClears": 4, "RevAttempts": 3, "RevClears": 1}
    reset_revision(comp, 7)
    record(
        "COMP-01 Revision reset preserves lifetime",
        comp["LifetimeAttempts"] == 9
        and comp["LifetimeClears"] == 4
        and comp["RevAttempts"] == 0
        and comp["Rev"] == 7,
    )
    cls, src = classify("Medium", 0, 0, 5)
    record("COMP-02 Composition when evidence < min", cls == "Medium" and src == "Composition")
    cls2, src2 = classify("Medium", 8, 2, 5)
    record("COMP-03 Outcome Easy blend", cls2 == "Easy" and src2 == "Outcome", f"{cls2}/{src2}")
    cls3, src3 = classify("Empty", 10, 0, 5)
    record("COMP-04 Empty stays Composition", cls3 == "Empty" and src3 == "Composition")

    # Rust flag
    record("RUST-01 Disabled ignores stacks", rust_mine_multiplier(False, 3) == 1.0)
    record("RUST-02 Enabled applies stacks", abs(rust_mine_multiplier(True, 2) - 0.84) < 1e-9)

    # Hydration
    hyd = hydrate_retention({"ArchitectRank": "ArenaArchitect", "WeeklyWeekUtc": 5})
    record("HYDR-01 Retention rank hydrate", hyd["ArchitectRank"] == "ArenaArchitect")
    hyd2 = hydrate_retention({"ArchitectRank": "NotARank"})
    record("HYDR-02 Invalid rank falls back Apprentice", hyd2["ArchitectRank"] == "Apprentice")

    # Welcome-back gate logic (mirror of client rule)
    def should_show_welcome(
        ftue: int,
        pending_offline: bool,
        gift: bool,
        comp: bool,
        rematch: bool,
        rank_label: str,
        weekly_done: int,
    ) -> bool:
        if ftue < 5:
            return False
        show_rank = rank_label != "" and rank_label != "Apprentice"
        # weekly alone must NOT open banner
        return pending_offline or gift or comp or rematch or show_rank or False

    record(
        "UI-01 WelcomeBack hidden during FTUE",
        should_show_welcome(3, True, False, False, False, "Forgemaster", 2) is False,
    )
    record(
        "UI-02 WelcomeBack not opened by weekly-only",
        should_show_welcome(5, False, False, False, False, "Apprentice", 0) is False
        and should_show_welcome(5, False, False, False, False, "Apprentice", 3) is False,
    )
    record(
        "UI-03 WelcomeBack opens for offline/comp/rank",
        should_show_welcome(5, True, False, False, False, "Apprentice", 0)
        and should_show_welcome(5, False, False, True, False, "Apprentice", 0)
        and should_show_welcome(5, False, False, False, False, "Forgemaster", 0),
    )

    # Template-only evidence (ManualPlace=false): construction signals must not elevate
    tmpl = evaluate_rank(
        {
            "FtueStep": 5,
            "HasManualPiece": False,
            "HasHeavyPushGate": False,
            "UniquePieceTypes": 0,
            "CourseVerified": False,
            "CompLifeClears": 0,
        }
    )
    record("REC-11 Template-only stays Apprentice", tmpl == "Apprentice", f"got={tmpl}")

    print()
    print(f"Summary: {PASSED} PASS / {FAILED} FAIL / {PASSED + FAILED} total")
    return 0 if FAILED == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
