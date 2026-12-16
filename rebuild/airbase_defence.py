"""Airbase air-defence template and placement policy.

Pure planning helpers shared by the host tooling and tests. Native DCS placement
remains in the mission Lua runtime; this module deliberately does not invent
map geometry or unit types.
"""

from __future__ import annotations

import math

# Owner-approved site counts. Medium-range counts retain the proposed 1/2/3/4
# progression from the design discussion and can be tuned independently.
TEMPLATES = {
    "small":  {"long": 0, "medium": 1},
    "medium": {"long": 1, "medium": 2},
    "large":  {"long": 1, "medium": 3},
    "huge":   {"long": 2, "medium": 4},
}
SHORT_RANGE_AND_AAA = "integrated"

# Initial classification cut-offs are intentionally isolated here so they can
# be tuned against real DCS airbase snapshots without changing placement logic.
PARKING_CLASS_LIMITS = ((8, "small"), (16, "medium"), (28, "large"))


def classify_airbase(parking_count: int, runway_lengths: list[float] | tuple[float, ...]) -> str:
    """Classify an airbase from native parking capacity and runway geometry.

    Parking count is the primary capacity signal. Runway geometry is validated
    and retained as a sanity check; it does not promote a small apron to a huge
    base on runway length alone.
    """
    if type(parking_count) is not int or parking_count < 0:
        raise ValueError("Invalid parking count")
    if not isinstance(runway_lengths, (list, tuple)) or not runway_lengths:
        raise ValueError("Runway geometry unavailable")
    if any(type(n) not in (int, float) or not math.isfinite(n) or n <= 0
           for n in runway_lengths):
        raise ValueError("Invalid runway length")
    for maximum, size in PARKING_CLASS_LIMITS:
        if parking_count <= maximum:
            return size
    return "huge"


def template_for(size: str) -> dict[str, int | str]:
    if size not in TEMPLATES:
        raise ValueError("Unknown airbase size")
    row = TEMPLATES[size]
    return {
        "long": row["long"],
        "medium": row["medium"],
        "short_range_and_aaa": SHORT_RANGE_AND_AAA,
    }


def candidate_score(*, terrain_ok: bool, footprint_clear: bool,
                    runway_clear: bool, parking_clear: bool,
                    road_access: bool, distance_from_other_sites: float) -> float | None:
    """Return a deterministic suitability score, or None for a hard rejection.

    Distance is a tie-breaker/distribution preference, not a reason to force a
    placement into unsuitable terrain.
    """
    if not all((terrain_ok, footprint_clear, runway_clear, parking_clear)):
        return None
    if type(distance_from_other_sites) not in (int, float) or not math.isfinite(distance_from_other_sites):
        return None
    return (100.0 + (12.0 if road_access else 0.0)
            + min(max(distance_from_other_sites, 0.0), 5000.0) / 500.0)


def choose_candidates(candidates: list[dict], count: int, minimum_spacing: float) -> list[dict]:
    """Greedy best-first selection with balanced spacing and stable tie breaks."""
    if type(count) is not int or count < 0:
        raise ValueError("Invalid site count")
    if type(minimum_spacing) not in (int, float) or not math.isfinite(minimum_spacing) or minimum_spacing < 0:
        raise ValueError("Invalid minimum spacing")
    eligible = []
    for row in candidates:
        score = row.get("score")
        x, z = row.get("x"), row.get("z")
        if (type(score) not in (int, float) or not math.isfinite(score)
                or type(x) not in (int, float) or not math.isfinite(x)
                or type(z) not in (int, float) or not math.isfinite(z)):
            continue
        eligible.append(dict(row))
    eligible.sort(key=lambda r: (-r["score"], r["x"], r["z"]))
    selected = []
    while eligible and len(selected) < count:
        best = None
        best_key = None
        for row in eligible:
            nearest = min((math.hypot(row["x"] - p["x"], row["z"] - p["z"])
                           for p in selected), default=math.inf)
            if nearest < minimum_spacing:
                continue
            # Prefer the strongest candidate; among near-equal candidates,
            # reward separation to avoid clustering.
            key = (row["score"] + (0 if not selected else min(nearest, 5000) / 500),
                   -row["x"], -row["z"])
            if best is None or key > best_key:
                best, best_key = row, key
        if best is None:
            break
        selected.append(best)
        eligible.remove(best)
    return selected

# Redfor-only equipment catalogue. Exactly two generations per defensive role.
# These are stock DCS World systems; keep this catalogue separate from the
# airbase site-count templates so campaign progression swaps equipment in-place.
RED_FOR_EQUIPMENT = {
    "long": {
        "old": {"name": "SA-5 / S-200", "dcs_system": "S-200", "role": "long"},
        "new": {"name": "SA-10 / S-300PS", "dcs_system": "S-300PS", "role": "long"},
    },
    "medium": {
        "old": {"name": "SA-6 / 2K12 Kub", "dcs_system": "Kub", "role": "medium"},
        "new": {"name": "SA-11 / 9K37 Buk-M1", "dcs_system": "Buk", "role": "medium"},
    },
    "short": {
        "old": {"name": "SA-8 / 9K33 Osa", "dcs_system": "Osa", "role": "short"},
        "new": {"name": "SA-15 / 9K331 Tor", "dcs_system": "Tor", "role": "short"},
    },
    "aaa": {
        "old": {"name": "ZSU-23-4 Shilka", "dcs_system": "ZSU-23-4", "role": "aaa"},
        "new": {"name": "2S6 Tunguska", "dcs_system": "2S6", "role": "aaa"},
    },
}
GENERATIONS = ("old", "new")


def equipment_for(role: str, generation: str) -> dict[str, str]:
    """Return a copy of a stock Redfor system for one of the two generations."""
    if role not in RED_FOR_EQUIPMENT or generation not in GENERATIONS:
        raise ValueError("Unknown Redfor air-defence role or generation")
    return dict(RED_FOR_EQUIPMENT[role][generation])


def airbase_equipment(generation: str) -> dict[str, dict[str, str]]:
    """Resolve one consistent generation across all Redfor air-defence roles."""
    if generation not in GENERATIONS:
        raise ValueError("Generation must be 'old' or 'new'")
    return {role: equipment_for(role, generation) for role in RED_FOR_EQUIPMENT}
