# Airbase air-defence implementation

## Policy and templates

- Long-range SAM counts: small 0, medium 1, large 1, huge 2.
- Medium-range SAM counts: small 1, medium 2, large 3, huge 4.
- Every base receives local short-range and AAA point defence.
- Each long/medium SAM site is modelled as a formation slot with integrated
  short-range and AAA support.
- Slots have stable IDs independent of equipment generation.

## Redfor equipment: exactly two generations

`rebuild/enemy_air_defence.py` resolves equipment from the existing
`src/Commander/GroundCatalogue.json` entries, requiring Redfor faction
and Air defence category. Native component type references are recorded separately in `DCS_UNIT_TYPES`. The values are the exact DCS unit type IDs (not Python class names), cross-checked against the pydcs vehicle catalogue generated from DCS export data.

| Role | Old | New |
|---|---|---|
| Long-range | S-200 (SA-5) | S-300PS (SA-10) |
| Medium-range | Kub (SA-6) | Buk-M1 (SA-11) |
| Short-range | Osa (SA-8) | Tor-M1 (SA-15) |
| AAA / close defence | ZSU-23-4 Shilka | Tunguska (SA-19) |

These IDs are the project's existing Redfor catalogue IDs: `s200`,
`s300ps`, `kub`, `buk_m1`, `osa`, `tor_m1`, `shilka`, and
`tunguska`. No Bluefor or non-catalogued system is returned by the planner.

## Campaign progression planner

`plan_airbase(airbase_id, size, progress)` creates a deterministic plan:
- progress 0.0 selects the old generation for every slot;
- progress 1.0 selects the new generation for every slot;
- intermediate progress upgrades a deterministic share of slots using a
  stable hash of airbase ID and slot ID;
- equipment changes do not change slot IDs, so a future runtime can replace
  equipment in place rather than add extra sites;
- a repeat call with the same inputs returns the same plan.

The policy fingerprint is included in campaign identity so a save prepared
with a different air-defence policy cannot silently masquerade as the same
campaign.

## Current implementation boundary

Implemented now:
- pure policy/template and deterministic generation planner;
- catalogue-backed Redfor equipment validation;
- stable long/medium/local defence slot identities;
- tests for template counts, catalogue restrictions, and progression
  determinism.

Not yet implemented:
- DCS Lua terrain candidate scanning and formation footprint placement;
- actual spawn/observe/loss/persistence lifecycle for these new defence slots;
- reading a live campaign progression value and applying it to the planner;
- migration of existing generic airbase garrisons to the new formation slots.

The existing ground manager already has terrain, runway/parking clearance and
ground-spawn primitives, but the new slots are not wired into its live
garrison lifecycle yet. I am keeping that boundary explicit rather than
silently replacing existing defenders or risking duplicate spawns.

## Next integration

1. Export actual runway and parking snapshots for all 44 Syria airbases and
   tune the provisional size classification.
2. Add a native Lua candidate scanner that rejects runway, taxiway, parking,
   building, slope and footprint conflicts.
3. Spawn complete formations under stable slot IDs and persist their state.
4. Connect campaign progression to the deterministic generation planner.
5. Verify capture, destruction, save/load and respawn behaviour in DCS before
   enabling automatic deployment.


## Runtime integration safety gate

The current DCS mission Lua garrison manager is a generic finite garrison:
it spawns named ground units, observes exact group/unit identities, records
losses, and checkpoints those losses. It does not yet know about air-defence
formations or replace equipment in-place.

The ground catalogue currently labels all eight selected Redfor recipes
`enemy_integration_pending`. Exact native DCS type IDs have now been
researched and recorded, but complete group compositions and live runtime
behaviour are not yet validated. Therefore the planner exposes
`runtime_readiness()`, which checks those eight entries and fails closed.
It must not call `coalition.addGroup` for a selected SAM until each unit type
and composition has been verified against the DCS runtime.

Added host-side helpers:
- `classify_airbase(parking_count, runway_lengths)` using the agreed
  provisional parking thresholds;
- `candidate_is_clear(...)` requiring terrain, runway, parking, slope and
  full formation footprint checks;
- `runtime_readiness()` reporting every missing native system mapping.

This increment deliberately does not alter the existing generic garrison
profile or claim that live SAM groups are deployed. The next required data is
the native DCS unit type and battery composition for each selected recipe,
then a dedicated persistent slot lifecycle can be added alongside the generic
garrison without corrupting its loss tokens or capture rules.


## Native DCS component research

The stock DCS vehicle catalogue identifies these S-200/SA-5 components:
- P-14 search radar: `P14_SR`
- ST-68U search radar: `RLS_19J6`
- Square Pair tracking radar: `RPC_5N62V`
- S-200 launcher: `S-200_Launcher` (six launchers are represented in the catalogue recipe)
- S-200 power station: `generator_5i57`

This confirms the S-200 old long-range pairing. Earlier notes that replaced it
with S-125 were incorrect and have been reversed. The component list is a
reference only; it does not yet mean a complete battery composition or live
spawn is runtime-ready.

Additional Redfor early-warning radar unit IDs confirmed in the stock
catalogue are `1L13 EWR`, `55G6 EWR` and `Dog Ear radar`. These are
recorded as optional base-level warning assets, not counted as SAM sites in
the airbase templates.

Other selected-system component IDs now recorded:
- S-300PS: `S-300PS 54K6 cp`, `S-300PS 64H6E sr`,
  `S-300PS 40B6M tr`, `S-300PS 5H63C 30H6_tr`,
  `S-300PS 5P85C ln`, `S-300PS 5P85D ln`.
- Kub: `Kub 1S91 str`, `Kub 2P25 ln`.
- Buk-M1: `SA-11 Buk SR 9S18M1`, `SA-11 Buk CC 9S470M1`,
  `SA-11 Buk LN 9A310M1`.
- Osa: `Osa 9A33 ln`.
- Tor-M1: `Tor 9A331`.
- Shilka: `ZSU-23-4 Shilka`.
- Tunguska: `2S6 Tunguska`.

The stock type list also contains support and alternative radar variants;
the mapping records known relevant components, not a mandatory complete
formation recipe.

Source cross-checks: pydcs' DCS vehicle catalogue and the Eagle Dynamics
Mission Editor unit-type list. Component IDs still require in-game validation
against the target DCS build before live spawning is enabled.
