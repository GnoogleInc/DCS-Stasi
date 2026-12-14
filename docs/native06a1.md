# Foundation 06a1 — maintenance before CTLD

This is a bug-fix release. 06b remains the planned CTLD increment.

## Changes
- Release-specific saves under Saved Games/DCS/StasiCampaign/Syria/06a1. No automatic migration from older versions. Import an explicitly selected verified JSON checkpoint to continue an older campaign. Existing files remain untouched.
- Prepared mission identity now includes the entire checkpoint, selected campaign slot and release; identical time/weather is not sufficient.
- Campaign tab checks the active release dynamically and displays the exact save directory, active campaign and checkpoint identifiers.
- Paid cargo interrupted by a restart is restored from its manifest and settled once without creating another supplier aircraft. Purchased airframe orders still resume a real flight.
- Standard direct AI arrival is default; compact/cinematic approach remains optional via F10. Known Rayak runway-touch events and sustained native ground observations provide landing evidence. Stationary verified airframe arrivals on a clear runway may hand off to stock after 90 seconds if parking fails.
- Arrivals preserve parked displays and release a compatible stand only when required. Ramp creation no longer requires a spare arrival stand to exist. Individual missing display handles are quarantined, not retried; uncertain native mutations still suspend ramp operations. Restore legacy distinct callsigns, native terminal alignment and scenery clearance behaviour.
- Serialize supplier native mutations and cargo settlement in the same poll.

## Legacy comparison
Reference: src/mission/campaign/suppliers.lua (direct standard arrival, route protection and delayed native observation); src/mission/campaign/fleet.lua (distinct callsigns, native alignment, object clearance); src/mission/campaign/persistence.lua (separate storage). Keep the rebuild's conservative native identity checks and absolute warehouse checkpointing, not the legacy immediate handle interrogation or sandbox edits.

## Acceptance gates
Test a fresh campaign, two autosaves and a manual save; check cash, opening fleet, no unsolicited supplier and previous files intact. Load a save with an unfinished paid cargo manifest; verify the inventory is credited exactly once and no new transport is dispatched. Load an earlier checkpoint explicitly. Spawn debug cargo and fixed-wing aircraft, watch touchdown/taxi/parking/handoff; record DCS logs for any failure. Check parking with and without incoming aircraft and a full ramp. Verify native slots and no duplicated ownership. Standard approach first; compact separately.

Archive rebuilt with its original non-runtime members unchanged, with SHA256 and runtime byte identity checked. Independent Lua grammar scan and Commander JavaScript syntax and simulated save controls passed. Regression tests cover release isolation, full checkpoint identity, no cargo replay and parking preservation; the actual Lua and Python regression suites have not been executed here. Python release script and Lua 5.1 execution require an environment with the checked-out repository; live DCS acceptance remains outstanding.
