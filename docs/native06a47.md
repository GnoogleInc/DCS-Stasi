# Red AI air campaign improvements — 06a47

This is the accepted gameplay direction for the next Red air campaign increment. It supersedes the finite Red aircraft allowance and the current single-aircraft response pattern. It does not claim that the changes are already implemented or live-tested.

## 1. No fixed Red aircraft allowance

Remove the fixed campaign-wide and per-role aircraft targets that stop Red procurement. Red should keep acquiring aircraft as operational demand requires, including after sustained losses. Do not gate aircraft availability behind territory progression. Keep real campaign costs and recorded aircraft losses meaningful unless the owner changes those rules separately.

Unlimited availability is not unlimited simultaneous native spawning. The scheduler must pace launches, check model and payload compatibility, verify each native spawn, reserve airfield capacity, and retain uncertain aircraft in quarantine rather than duplicate them. These safeguards protect the mission and are not an AI fleet cap.

## 2. Multi-aircraft operations

Replace default one-aircraft responses with coordinated packages. Starting defaults:

- Routine CAP/patrol: two aircraft.
- QRF: two to four aircraft, based on urgency and available force.
- Strike: two to four aircraft initially; larger packages can be added when coordinated routing, payloads and recovery are proven.

Aircraft in a package share an operation and coordinated route/formation. Every aircraft still has a unique identity, native group/unit registration, loadout grant, sortie result, loss state and recovery. A lost wingman must not cause surviving members to be lost or counted twice. Do not use the single-aircraft retirement path on a multi-unit formation.

## 3. Ground launches from hostile bases

The normal path should be native takeoff from a compatible free parking stand or a cleared runway at the assigned Red base. Reserve enough space for the whole package, prevent overlapping aircraft, and stagger launches when required. Verify that the native group and all units actually register before counting the aircraft as active.

The current Red departure default is airborne. This was intentional after the 06a30 live test: DCS accepted ground addGroup requests at multiple Red bases but no native group/unit appeared, while airborne creation above the same bases verified. Do not simply flip the default to parking and assume it works. Investigate the DCS mission payload, airbase IDs, parking metadata, unit placement and native registration. Prove ground departures on several representative airfields and package sizes. Airborne start may remain as an explicit logged fallback if ground launch cannot be verified safely; it must not be silent or the ordinary path.

## Implementation areas

- `rebuild/enemy06.py`: Red procurement targets, progression tiers and reserve accounting.
- `rebuild/lua/enemy_flights.lua`: CAP/QRF/strike scheduling, package creation and recovery.
- `rebuild/lua/enemy_delivery.lua`: separate supplier/delivery flight behaviour; do not accidentally turn delivery aircraft into combat formations.
- `rebuild/lua/aircraft_manager.lua`: shared native spawn and departure boundary. Its retirement helper currently rejects groups containing more than one unit, so package lifecycle needs explicit per-unit handling.
- `tests/enemy06.py`, `tests/enemy_departure.py`, and the related `tests/enemy_*.py` suites.

## Acceptance checks

1. Red procurement can exceed the former total and role targets, with no territorial unlock ceiling.
2. Repeated aircraft losses do not permanently exhaust Red's ability to respond; procurement and dispatch remain cost-aware.
3. Separate threat regions can receive independent responses, while the dispatcher safely paces native launches.
4. Routine/QRF/strike examples produce multi-aircraft packages with shared tasking and distinct unit identities.
5. Destroying one member records only that aircraft's loss; surviving members continue and recover independently.
6. Ground parking/runway departures register successfully at representative Red bases, with no taxiway/runway collision or overlapping stands.
7. Airborne fallback is explicitly logged and only used after a safe ground launch is unavailable or fails verification.
8. Offline tests, generated mission compilation under Lua 5.1, packaging/checksum and regression suites pass; native DCS tests confirm the real launch and formation behaviour.

## Current status

The design amendment is recorded in [decisions.md](plan/decisions.md), and implementation work is tracked in [GitHub issue #2](https://github.com/GnoogleInc/DCS-Stasi/issues/2). The previous Foundation 06a46 mission remains the current diagnostic build until source changes are implemented, packaged and live-tested.
