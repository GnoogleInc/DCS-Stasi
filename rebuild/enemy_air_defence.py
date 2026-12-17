"""Deterministic Redfor airbase defence slot planner.

This module provides game-only defence presets and native DCS unit identifiers.
Opening garrison profiles consume the full-strength preset; the native runtime
streams each site as one persistent group.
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
    return dict(_catalogue_item(PAIRINGS[role][0 if generation == "old" else 1]))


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

def runtime_readiness() -> dict:
    """Report whether selected systems have complete, runtime-ready recipes.

    Native DCS type IDs are researched below, but catalogue recipes remain
    enemy_integration_pending until group composition, placement and live
    save/load behaviour have been validated. Do not spawn on partial evidence.
    """
    missing = []
    for role, pair in PAIRINGS.items():
        for generation, unit_id in zip(("old", "new"), pair):
            row = _catalogue_item(unit_id)
            if row.get("status") != "runtime_ready" or not row.get("native"):
                missing.append({
                    "role": role,
                    "generation": generation,
                    "id": unit_id,
                    "reason": "complete group composition and live runtime behaviour not verified",
                })
    return {"ready": not missing, "missing": missing}


def classify_airbase(parking_count: int, runway_lengths: list[float]) -> str:
    """Classify using parking capacity; runway data must be present and valid."""
    import math
    if type(parking_count) is not int or parking_count < 0:
        raise ValueError("Invalid parking count")
    if not isinstance(runway_lengths, (list, tuple)) or not runway_lengths:
        raise ValueError("Runway geometry unavailable")
    if any(type(n) not in (int, float) or not math.isfinite(n) or n <= 0
           for n in runway_lengths):
        raise ValueError("Invalid runway geometry")
    if parking_count <= 8:
        return "small"
    if parking_count <= 16:
        return "medium"
    if parking_count <= 28:
        return "large"
    return "huge"


def candidate_is_clear(*, terrain_ok: bool, runway_clear: bool,
                       parking_clear: bool, footprint_clear: bool,
                       slope_ok: bool) -> bool:
    """Hard safety gate for a complete formation footprint."""
    return all((terrain_ok, runway_clear, parking_clear, footprint_clear, slope_ok))

# Actual DCS unit type IDs (the strings required by coalition.addGroup),
# cross-checked against pydcs/dcs/vehicles.py. These are NOT pydcs Python
# class names. A battery composition still needs operational validation.
DCS_UNIT_TYPES = {
    "s200": {
        "search_radar": ["P14_SR"],
        "search_radar_alternate": ["RLS_19J6"],
        "tracking_radar": ["RPC_5N62V"],
        "launchers": ["S-200_Launcher"],
        "power": ["generator_5i57"],
    },
    "s300ps": {
        "command": ["S-300PS 54K6 cp"],
        "search_radar": ["S-300PS 64H6E sr"],
        "tracking_radar": ["S-300PS 40B6M tr"],
        "tracking_radar_alternate": ["S-300PS 5H63C 30H6_tr"],
        "search_radar_alternate": ["S-300PS 40B6MD sr", "S-300PS 40B6MD sr_19J6"],
        "launchers": ["S-300PS 5P85C ln", "S-300PS 5P85D ln"],
    },
    "kub": {"radar": ["Kub 1S91 str"], "launchers": ["Kub 2P25 ln"]},
    "buk_m1": {
        "search_radar": ["SA-11 Buk SR 9S18M1"],
        "command": ["SA-11 Buk CC 9S470M1"],
        "launchers": ["SA-11 Buk LN 9A310M1"],
    },
    "osa": {
        "launchers": ["Osa 9A33 ln"],
    },
    "tor_m1": {"launchers": ["Tor 9A331"]},
    "shilka": {"aaa": ["ZSU-23-4 Shilka"]},
    "tunguska": {"aaa": ["2S6 Tunguska"]},
}

EARLY_WARNING_RADARS = {
    "1L13 EWR": "1L13 EWR",
    "55G6 EWR": "55G6 EWR",
    "Dog Ear": "Dog Ear radar",
}


def native_unit_types(system_id: str) -> dict:
    """Return actual DCS coalition.addGroup type IDs for a system."""
    if system_id not in DCS_UNIT_TYPES:
        raise ValueError(f"No researched stock DCS unit types for {system_id}")
    return {component: list(types) for component, types in DCS_UNIT_TYPES[system_id].items()}


def native_type_ids() -> set[str]:
    """Flatten all researched type IDs for validation and export."""
    result = set(EARLY_WARNING_RADARS.values())
    for components in DCS_UNIT_TYPES.values():
        for types in components.values():
            result.update(types)
    return result


# Full-strength simulator presets. Multiple component models in each recipe
# share the existing native site group; no new terrain or placement algorithm.
OPENING_SYSTEMS = {
    "airbase": ("s300ps", "buk_m1", "tor_m1", "tunguska", "shilka"),
    "sam": ("s300ps", "buk_m1", "tor_m1", "tor_m1", "tunguska", "shilka"),
    "outpost": ("tor_m1", "tunguska"),
    "factory": ("tor_m1", "tunguska"),
    "oil": ("tor_m1", "tunguska"),
}


def opening_units(kind: str) -> tuple[str, ...]:
    """Flatten the bounded DCS game presets into stable native slot order.

    Only existing researched model IDs are used. Native model availability
    and actual operation still need to be verified by DCS.
    """
    recipes = {
        "s300ps": ("command", "search_radar", "tracking_radar", "launchers", "launchers"),
        "buk_m1": ("command", "search_radar", "launchers", "launchers"),
        "tor_m1": ("launchers",),
        "tunguska": ("aaa",),
        "shilka": ("aaa",),
    }
    models = []
    for system in OPENING_SYSTEMS[kind]:
        _catalogue_item(system)
        components = native_unit_types(system)
        for component in recipes[system]:
            models.append(components[component][0])
    if kind == "sam":
        models.append(EARLY_WARNING_RADARS["55G6 EWR"])
    return tuple(models)
