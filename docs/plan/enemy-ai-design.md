# Enemy AI and shared flight planning — design record

15 December 2026 · DCS-Stasi Syria · **Design, not implementation or live test evidence**

This is the living specification for the enemy commander discussion. See
[D131–D136](decisions.md) for owner requirements. The architecture and tuning
suggestions below are provisional unless explicitly approved. All behaviour
concerns the fictional DCS campaign and native simulator tasks.

## 1. Owner requirements

- Red takes the initiative rather than waiting for player attacks. It aims
  to keep patrols airborne whenever its finite fleet, stock and funds allow.
- Plan ahead: choose missions, assign aircraft, select compatible loadouts,
  forecast needs and purchase equipment to support future assignments.
- CAP and QRF are interchangeable assignments. A patrol already airborne
  can receive a new task when another campaign site comes under attack.
  Consider actual fuel, remaining stores, aircraft readiness and ability
  to recover before changing its assignment.
- Airborne aircraft may observe, engage, remain distant, disengage or
  return; they should not automatically engage every contact.
- Make SA-5 (S-200) available as a native game long-range air-defence
  installation, with meaningful regional presence.
- Reconnaissance is passive and persistent where feasible. Observation
  missions should not require an overflight of every area of interest.
- Add enemy AWACS, with rotating shifts and observation assignments in
  suitable game airspace. Consider terrain obstruction when evaluating
  observation coverage. If no acceptable observation area exists, do not
  force an assignment.
- A shared waypoint planner must distinguish mission roles, aircraft and
  native weapon/task compatibility rather than generate identical routes.
  The owner discussed high-altitude AWACS, different native strike,
  rocket/bombing, suppression and cruise-missile mission profiles.
  Exact route parameters and native task support remain to be validated.

## 2. Architecture proposal

| Layer | Responsibility |
|---|---|
| Strategic commander (Python) | Objectives, budget forecasts, fleet and stock procurement, regional priorities |
| Operational planner (Python) | Future mission queue, dependencies, aircraft and loadout allocation, coverage rotation |
| Shared flight manager (Lua and Python) | Readiness, validated mission profiles, route assignment, telemetry, lifecycle and recovery |
| Native DCS | Flying, sensing, engagement, weapons and landing |

Extend the existing aircraft, ground, terrain, warehouse, economy and
intelligence managers. Do not create parallel spawning or accounting
systems for new aircraft roles. Keep faction knowledge and financial
ledgers separate. The host census is never an intelligence source.

## 3. Strategic objectives and operations queue

Proposed objectives: protect existing sites and income; maintain air
presence; investigate reports; recover lost campaign territory; contest
neutral sites; replace losses; retain reserves; improve infrastructure.
The neutral expansion mechanics remain to be agreed and tested.

An operation should have an identity, objective, priority, evidence,
assigned airframes, required stores, estimated cost, dependencies, status,
expiry/reassessment and cancellation reason. Use deterministic rules
with bounded variation, rather than a fixed purchase or sortie sequence.
Prepare replacement flights before current patrols end. Reconsider
objectives when evidence or availability changes.

## 4. Aircraft lifecycle and loadout planning

Proposed lifecycle: reserve → assigned → preparing → departing →
performing assignment → returning → servicing → reserve. Confirm native
identity, loss and recovery independently of the intended assignment.
An in-flight reassignment changes the mission, not ownership or serial.
Do not grant new fuel or stores merely because a task changed.

Use actual native fuel readings and remaining stores for readiness and
recovery checks. Missing or unreliable telemetry is unknown, not full
readiness. Fuel is unlimited at the economic level (D23), but onboard
fuel remains finite. Forecast future flight demand and service gaps.

Expand the existing validated DCS loadout catalogue to support more
compatible combinations, fuel tanks, countermeasures and gun ammunition
where native support and accounting are established. Preserve paid
ammunition issues, local base stock, receipts, reserve floors, and
verification. Use progression commitment settings in selection rather
than always choosing the cheapest eligible profile. Unsupported profiles
stay unavailable. Do not silently treat a requested payload as verified.

## 5. Continuous air operations and reassignment

Maintain a desired patrol and surveillance presence. The requested
behaviour is a continuous objective, not a guarantee of aircraft in the
air when resources are exhausted.

CAP, QRF and reconnaissance may be retasked during a verified flight.
Use the shared manager and native DCS mission assignment interfaces.
Bound task updates and avoid churn; record the old assignment, new
assignment, reason and outcome. Do not recreate an aircraft to retask it.
Native engagement behaviour remains within the simulator.

Proposed starting targets (not owner-approved balance and not native caps):

| Tier | Desired CAP | Desired recon | Additional QRF capacity |
|---|---:|---:|---:|
| 1 | 2 | 1 | 1 |
| 2 | 3 | 1 | 2 |
| 3 | 4 | 2 | 2 |
| 4 | 6 | 2 | 3 |
| 5 | 8 | 3 | 4 |

Actual simultaneous native limits must be established with performance
tests; pending and uncertain native groups count against relevant caps.

## 6. Intelligence, reconnaissance and AWACS

All Red sources feed one faction-private intelligence store: native
aircraft and ground sensors, passive reconnaissance, AWACS and own-unit
reports. Record source, timestamp, confidence, classification and expiry.
Separate positive detections, incomplete reports and unknown information.
No exact information about a hidden opponent from the omniscient host
census. Combat events are evidence of an engagement, not automatically
a precise location or identity.

Add a dedicated AWACS role; A-50 is the proposed initial DCS model,
subject to catalogue, descriptor, native task and parking verification.
Two owned airframes with one on assignment and one available for rotation
are a suggested starting target, not a guaranteed opening fleet.

Maintain an observation coverage representation: observed, partial,
obstructed, stale, unknown or unavailable. Native terrain visibility can
inform whether a game observation assignment is useful, but does not
prove radar or optical detection. Only native sensor evidence becomes
a contact. Cache terrain information and bound queries. Unknown areas
are not automatically safe. No suitable game assignment means defer.

## 7. Shared waypoint planner

One planner should serve enemy CAP/QRF, reconnaissance, AWACS, supported
native strike roles, transports, suppliers, civilians and disconnected
player recovery. Role policy and permissions remain separate.

Planner interfaces should accept mission identity, aircraft model,
native-compatible loadout, altitude/speed preferences, terrain data,
fuel/readiness state and recovery destination. Validate aircraft limits,
terrain clearance, route/task schema and recovery feasibility. Respect
native DCS mission task requirements; an incompatible or unvalidated
mission must remain unavailable. Replan on assignment changes or relevant
state changes, without continuously resetting the native controller.

Use mission-specific configurable simulation profiles for AWACS, recon,
CAP, QRF, bombing, rockets, SEAD, cruise missile tasks, transport and
recovery. Exact profile values are open; do not assume the same route
works for all aircraft. Prefer tested DCS task templates, bounded route
generation and a shared native route-assignment interface.

## 8. Long-range air defence

SA-5 is already in GroundCatalogue.json as s200, with
enemy_integration_pending. Current dedicated SAM garrisons use mostly
short-range native equipment. Integrate appropriate native simulator
battery components, preserve finite equipment and destruction, and
verify native behaviour. The ordinary local garrison stream budget must
not silently prevent long-range game air-defence sites from functioning.
A separate bounded allocation for long-range installations is proposed.
Exact numbers, sites, prices, availability timing and support rules
remain open. Retain the existing capture and ownership rules unless
the owner changes them.

## 9. Commander and economy

Proposed AI operations view: active and planned assignments, coverage,
aircraft readiness, loadouts, local inventory, expected costs, pending
purchases, intelligence age, delays and explicit decision explanations.
Keep host-only diagnostic knowledge separate from the player-facing
intelligence view. Forecast expenditure over a provisional 10–30
campaign-minute window; preserve treasury limits and finite aircraft
and ammunition. Do not advance during stopped sessions.

## 10. Implementation order and acceptance

1. Establish reliable native aircraft lifecycle, sustained patrols and
   live readiness reporting. Reproduce the short MiG-21 flight and UAV
   ammo-readback issue against a known build.
2. Add a shared mission assignment and validated route interface; test
   native in-flight task changes and unchanged aircraft ownership.
3. Add forecast-driven mission/loadout planning and paid procurement,
   including duplicate-receipt prevention and insufficient-stock handling.
4. Add continuous rotation and reassessment. Verify no double assignment,
   no artificial replenishment, no excess native groups and correct
   recovery or cancellation.
5. Extend the faction-private intelligence and observation coverage
   system; validate missing/obstructed observations, stale contacts,
   isolation between factions, and native AWACS role support.
6. Integrate native long-range game installations and separate streaming
   budgets; verify capture, loss, persistence and performance.
7. Extend validated mission profiles one at a time, then compare sustained
   multiplayer campaign performance and balance.

Offline fixtures are not native DCS proof. Test each playable increment
under the normal release workflow with a fresh campaign and preserved
older releases/saves. No runtime changes, generated MIZ or implementation
status are implied by this design record.

## 11. Current baseline and remaining uncertainty

At the time of this discussion, Red uses fixed paid loadout profiles,
limited simultaneous combat/recon sorties, checkpoint procurement, a
shared aircraft manager, basic sensor reporting and native mission tasks.
The user observed a MiG-21 take off and return quickly and a Predator
held for missing ammunition readback. The subsequent source change added
longer timed orbits, clean UAV nil-ammo handling and live phase/fuel
diagnostics; live verification is outstanding. Continuous patrols,
dynamic assignment, AWACS, SA-5 integration and the new waypoint planner
are not established as working features.

Update this document as the owner makes further decisions. Record
confirmed outcomes in LEARNED.md separately; keep proposals distinct
from observed behaviour.
