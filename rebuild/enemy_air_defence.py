"""Deterministic Redfor airbase defence slot planner.

This module plans persistent site identities and campaign equipment generations.
It uses only Redfor air-defence entries present in GroundCatalogue.json. Native
DCS spawning/persistence is deliberately left to the mission runtime integration.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

CATALOGUE_PATH = Path(__file__).resolve().parents[1] / "src" / "Commander" / "GroundCatalogue.json"
_RECIPES = json.loads(CATALOGUE_PATH.read_text(encoding="utf-8"))["recipes"]
_RED_AIR_DEFENCE = {
    row["id"]: row for row in _RECIPES
    if row.get("category") == "Air defence" and row.get("faction") == "red"
}

# Old/new pairings are intentionally restricted to stock Redfor entries already
# represented in the project's DCS ground catalogue.
PAIRINGS = {
    "long": ("s200", "s300ps"),
    "medium": ("kub", "buk_m1"),
    "short": ("osa", "tor_m1"),
    "aaa": ("shilka", "tunguska"),
}
TEMPLATES = {
    "small": {"long": 0, "medium": 1},
    "medium": {"long": 1, "medium": 2},
    "large": {"long": 1, "medium": 3},
    "huge": {"long": 2, "medium": 4},
}


def _catalogue_item(unit_id: str) -> dict:
    row = _RED_AIR_DEFENCE.get(unit_id)
    if row is None:
        raise ValueError(f"Missing Redfor DCS air-defence catalogue item: {unit_id}")
    return row


def equipment(role: str, generation: str) -> dict:
    if role not in PAIRINGS or generation not in ("old", "new"):
        raise ValueError("Unknown role or generation")
    return dict(_catalogue_item(PAIRINGS[role][generation]))


def _new_generation(airbase_id: str, slot_id: str, progress: float) -> bool:
    """Stable hash threshold: rising progress upgrades a rising share of slots."""
    digest = hashlib.sha256((airbase_id + ":" + slot_id).encode("utf-8")).digest()
    percentile = int.from_bytes(digest[:8], "big") / float(2**64)
    return percentile < progress


def plan_airbase(airbase_id: str, size: str, progress: float) -> list[dict]:
    """Build deterministic slots; progress 0 means all old, 1 means all new.

    Each long/medium site is a formation slot with short-range and AAA support.
    Bases also receive one local short-range/AAA group, even if no SAM sites
    exist. Site IDs are stable and independent of the selected generation.
    """
    if not isinstance(airbase_id, str) or not airbase_id or len(airbase_id) > 128:
        raise ValueError("Invalid airbase identity")
    if size not in TEMPLATES:
        raise ValueError("Unknown airbase size")
    if type(progress) not in (int, float) or not 0 <= progress <= 1:
        raise ValueError("Progress must be between 0 and 1")

    slots = []
    for role in ("long", "medium"):
        for index in range(1, TEMPLATES[size][role] + 1):
            slot_id = f"{role}-{index:02d}"
            generation = "new" if _new_generation(airbase_id, slot_id, progress) else "old"
            slots.append({
                "id": slot_id,
                "role": role,
                "generation": generation,
                "primary": equipment(role, generation),
                "support": {
                    "short": equipment("short", generation),
                    "aaa": equipment("aaa", generation),
                },
            })

    # Local point-defence slot is present at every airbase. It remains a stable
    # slot when the site's technology generation changes.
    slot_id = "local-point-defence"
    generation = "new" if _new_generation(airbase_id, slot_id, progress) else "old"
    slots.append({
        "id": slot_id,
        "role": "local",
        "generation": generation,
        "primary": None,
        "support": {
            "short": equipment("short", generation),
            "aaa": equipment("aaa", generation),
        },
    })
    return slots


def validate_slots(slots: list[dict]) -> None:
    """Reject duplicate/malformed slot identities before persistence or spawn."""
    if not isinstance(slots, list):
        raise ValueError("Invalid slot plan")
    seen = set()
    for slot in slots:
        if not isinstance(slot, dict) or slot.get("id") in seen:
            raise ValueError("Duplicate or invalid air-defence slot")
        seen.add(slot["id"])
        if slot.get("generation") not in ("old", "new"):
            raise ValueError("Invalid equipment generation")
        if slot.get("role") not in ("long", "medium", "local"):
            raise ValueError("Invalid slot role")
        if slot.get("primary") is not None:
            unit_id = slot["primary"].get("id")
            if unit_id not in _RED_AIR_DEFENCE:
                raise ValueError("Primary equipment is not a Redfor DCS catalogue item")
        for support in slot.get("support", {}).values():
            if support.get("id") not in _RED_AIR_DEFENCE:
                raise ValueError("Support equipment is not a Redfor DCS catalogue item")


def fingerprint() -> str:
    """Version the planner together with its source DCS unit catalogue."""
    digest = hashlib.sha256()
    digest.update(Path(__file__).read_bytes())
    digest.update(CATALOGUE_PATH.read_bytes())
    return digest.hexdigest()
