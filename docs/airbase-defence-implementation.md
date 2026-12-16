# Airbase air-defence implementation — first increment

This increment introduces a pure host-side airbase defence policy module at
`rebuild/airbase_defence.py`.

## Implemented in this increment

- Owner-approved long-range SAM counts: small 0, medium 1, large 1, huge 2.
- Proposed medium-range counts retained from the design discussion: 1, 2, 3, 4.
- Short-range/AAA is represented as integrated support at every base.
- Airbase classification helper uses native parking capacity as its primary
  signal and validates runway lengths before classification.
- Candidate suitability rejects failed terrain, footprint, runway or parking
  checks and gives a modest preference to road access.
- Deterministic best-first candidate selection prefers spacing and stable
  coordinate tie-breaks rather than random placement.

## Important boundary

This is the first policy/planning slice. It does **not** yet change live DCS
spawning, garrison profiles, enemy SAM group composition, persistence or the
campaign equipment upgrade system. The current native garrison code has a
separate generic site-garrison path; replacing that safely requires stable
airbase defence slot identities and a native group lifecycle that does not
conflict with existing garrison loss/capture handling.

The current size thresholds (8/16/28 parking positions) are provisional
tuning values, not owner-approved balance decisions. They should be checked
against exported DCS airbase snapshots before enabling automatic deployment.

## Next integration steps

1. Export native airbase snapshots containing runway geometry and parking
   positions for each theatre.
2. Tune size classification against actual bases.
3. Add a DCS Lua candidate-area scanner using the existing runway/parking
   clearance and terrain sampling helpers.
4. Plan complete SAM formations as stable slots, then add native spawn,
   observation, loss and persistence handling.
5. Wire the airbase template to faction-specific available equipment and
   campaign progression without respawning destroyed slots.
6. Verify on a live DCS mission before enabling it by default.
