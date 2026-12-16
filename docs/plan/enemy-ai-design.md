# Enemy AI and shared flight planning — design record

15 December 2026 · DCS-Stasi Syria · **Design, not implementation or live test evidence**

This is the living specification for the enemy commander discussion. See
[D131–D152](decisions.md) for owner requirements. The architecture and tuning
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

The [unified pseudocode specification](enemy-ai-pseudocode.md) consolidates
S01–S13 into proposed data types, calculation rules, task states, event
handling, receipts and implementation gates. Owner decisions take
precedence over provisional pseudocode and tuning.

See [external campaign engine](external-campaign-engine.md) for the consolidated
host/native authority boundary, coarse terrain cache and proposed C++
prototype/migration. The existing Python/Lua architecture remains live;
C++ adoption is pending profiling and validation.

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

## 2a. Deterministic, low-latency decision engine

Owner requirement (D138): no LLM, neural network, machine-learning model,
training loop, inference service or cloud AI dependency. Use ordinary
host Python/C++ and native Lua algorithms, with native DCS execution. Historical game
statistics may inform explicitly defined arithmetic rules; do not train
a model or modify the decision rules autonomously.

Proposed technical approach:

- Utility scoring ranks eligible game objectives using fixed, inspectable
  rules. Mandatory validity and resource gates cannot be overridden by
  a high score.
- Use bounded hierarchical task decomposition and reusable prerequisite
  graphs, not an exhaustive decision tree or unbounded search.
- Track execution with finite-state machines and small behaviour trees.
- Keep indexed snapshots and cached immutable game data; invalidate
  affected records on relevant events rather than rescanning everything.
- Separate fast local state checks from slower host planning. Use a
  priority queue, bounded work per cycle, and incremental continuation
  when a computation reaches its budget. Never block a DCS simulation tick
  waiting for the host planner.
- Stable ordering, explicit seeded variation where desired, and recorded
  decision reasons make replay and regression testing reproducible.
- Measure decision latency and native tick overhead independently. Report
  median, p95 and worst-case time on representative campaign fixtures.
  Proposed pure rule-evaluation goal is single-digit milliseconds for
  ordinary updates on the host, subject to measurement; native queries,
  route validation and full planning are separate costs.

No timings above are measured performance claims. Exact budgets, refresh
intervals and implementation details remain provisional.

## 2b. Shared faction intelligence (D144)

Use a central faction-private strategic observation database. Publish
verified reports immediately to strategic systems, persist historical
records and age them in campaign time. Native aircraft detection and
engagement remain independent. See [scenario S06](enemy-ai-scenarios.md)
for the proposed record/freshness logic and acceptance fixtures.

## 3. Strategic objectives and operations queue

D152: use bounded hierarchical decomposition and explicit task dependency
graphs for multi-stage game operations. Verify prerequisites and outcomes,
retain uncertainty, and revise affected pending tasks when evidence changes.
See [S13](enemy-ai-scenarios.md) for the proposed scheduler and acceptance
fixtures. Detailed combat tactics are not specified.

D147: maintain a rolling financial forecast based on verified income and
recurring paid expenses. Planned purchases and contingency reserves may
be revised, including exceptional drawdown; actual cash and binding
commitments are hard limits. This supersedes earlier fixed reserve-floor
policy proposals. See [scenario S09](enemy-ai-scenarios.md).

D146: after-action review separates verified objective progress, resource
cost and evidence of failure. Costly success is distinct from failure;
unchanged failed proposals are deferred pending review. See
[scenario S08](enemy-ai-scenarios.md) for proposed outcome and receipt logic.

Maintain [scenario specifications and pseudocode](enemy-ai-scenarios.md) as the owner discusses behaviours. Keep common planner interfaces consistent and mark proposed rules separately from approved behaviour.

Proposed objectives: protect existing sites and income; maintain air
presence; investigate reports; recover lost campaign territory; contest
neutral sites; replace losses; retain reserves; improve infrastructure.
Red may consider neutral expansion when reported opposition is low (D140); exact capture mechanics remain to be implemented and tested. The [scenario register](enemy-ai-scenarios.md) contains the proposed explicit utility calculations and validation gates.

An operation should have an identity, objective, priority, evidence,
assigned airframes, required stores, estimated cost, dependencies, status,
expiry/reassessment and cancellation reason. Use deterministic rules
with bounded variation, rather than a fixed purchase or sortie sequence.
Prepare replacement flights before current patrols end. Reconsider
objectives when evidence or availability changes.

## 3a. Feasibility-led strategic posture (owner direction, 15 December)

Red should pursue eventual campaign victory, but should not assume its
opening force can capture a competently defended Blue headquarters.
Use an evidence-led, conditional objective planner rather than immediate
dispatch or a scripted opening assault. Rayak is the owner's illustrative
game scenario: Blue may deploy a Hawk at startup, and the valley terrain
may make native flight assignments invalid. Neither the installation nor
other hidden Blue assets are automatically known to Red.

Represent a campaign objective as a set of abstract game prerequisites:
sufficient intelligence, acceptable native mission feasibility, available
and compatible equipment, sufficient funds and reserves, and verified
territory-control eligibility. An unmet prerequisite remains pending.
Mission outcomes and native reports, not merely an issued task, update
the objective's state. Evaluate terrain clearance through the shared
simulator route validator; unsupported or invalid routes are rejected.

Proposed strategic states, independently applicable to a game region:

| State | Meaning |
|---|---|
| Assess | Collect and refresh evidence; distinguish unknown from confirmed |
| Prepare | Retain an objective while resolving unmet game prerequisites |
| Commit | Authorize a validated, affordable operation only when readiness gates pass |
| Hold | Protect existing territory, maintain regional CAP and observation, conserve resources |
| Reassess | Review actual outcomes, changed resources and new reports; reconsider the objective |

Forecast equipment and funds needed to satisfy unmet prerequisites.
If affordable and supported by the native game catalogue, consider
procurement through the existing shared economic and inventory managers.
Otherwise defer the operation and maintain a regional defensive posture.
CAP coverage around contested regions is a desired game behavior, not
a guarantee of physical aircraft presence or complete coverage. Do not
send repeated unsupported sorties simply because an objective remains
open. Retain a deferred objective with an explicit reason and review it
when relevant evidence, stock or budget changes.

Success estimation should initially be a transparent qualitative game
readiness assessment (unknown, blocked, preparing, eligible), not an
unvalidated numerical probability of success. Exact scoring, reserve
thresholds, assessment intervals and balance are provisional.

The Commander operations view must expose objective status, evidence
age, missing prerequisites, affordability, and why Red is preparing,
holding, or committing. This is host diagnostic information, not a
source of Red intelligence.

Red capturing a Blue-held airbase is a requested eventual gameplay
capability. The current Red recapture implementation excludes airbases.
Treat symmetric airbase ownership, stock reconciliation, HQ relocation
and last-airbase defeat as a separate implementation dependency; do not
bypass native ownership validation or grant capture from an overflight.

Acceptance fixtures: unknown Blue installation stays unknown until
positive native evidence; a blocked simulator route does not authorize
a mission; an unaffordable objective changes to Hold without spending
or spawning; a newly affordable missing prerequisite can be prepared;
an issued mission does not count as success; confirmed changed game
conditions trigger reassessment; capture follows verified ownership
rules. Native DCS verification remains pending.

## 3b. Opening campaign and instant procurement (D139)

Start with an empty Red aircraft fleet rather than a scripted opening
aircraft allocation. Red identifies its capability gaps, selects its
own priorities and may gather information before expensive commitments.
Purchases of aircraft and ammunition credit local owned inventory
immediately after validated payment; no simulated supplier delivery
delay. Native readiness and flight preparation remain separate.
No fixed first aircraft, mandatory opening purchase sequence or free
fleet. Retain finite stock and native verification; reserves are revisable under D147.
See [scenario S01](enemy-ai-scenarios.md) for acceptance conditions.
Existing purchase cadence and role ordering remain unchanged until
implementation; exact decision timing is still open.

## 3c. Regional activity memory (D141)

Maintain short- and long-term verified game incident history, distinguish
expected recurring activity from unexpected incidents and uncertainty,
and review regional development and response queues accordingly. See
[scenario S03](enemy-ai-scenarios.md) for proposed classification logic.
Do not treat absent reports as clear airspace or infer hidden aircraft
positions and routes. Existing resource and native validation gates apply.

## 3d. Consequence-aware regional allocation (D142)

Evaluate competing requests against location importance, verified readiness,
finite resources and dependencies between game systems. Preserve deferred
objectives and explain trade-offs; no equal regional quota is required.
See [scenario S04](enemy-ai-scenarios.md) and the deferred adaptive regional
development note. Scoring is review-only and normalization remains open.

## 4. Aircraft lifecycle and loadout planning

D151: choose resource requirements from the proposed game assignment and
validated native task/loadout compatibility, rather than a fixed purchase
sequence. Reuse shared aircraft and inventory interfaces. See [S12](enemy-ai-scenarios.md)
for compatibility and resource review; exact combat profile parameters
are not specified.

D148: restore airborne aircraft in flight from a verified campaign
checkpoint on restart, retaining persistent identity, remaining resources
and assignment. D149 permits omission of physical damage restoration for
surviving airborne aircraft. Preserve losses and ground service records.
Reuse shared loadout representation with remaining stores, without another
paid issue. Hold unrepresentable essential state instead of silently
replenishing or duplicating assets. No offline campaign-time advancement. See [S10](enemy-ai-scenarios.md).

D145: a verified airbase incident triggers an emergency review of resident
aircraft, including native defensive assignment or relocation eligibility.
If a base becomes unavailable or is lost, review recovery of its airborne
aircraft at nearby eligible friendly airbases. Preserve identity, finite
resources and native validation; no teleportation or automatic transfer.
See [scenario S07](enemy-ai-scenarios.md).

D143: use parking/taxi at loaded airbases with nearby players; otherwise
use native runway departure and safe post-landing recovery without full
taxi. Proximity is simulation detail, not faction intelligence. Latch
native task/identity, confirm retirement before stock credit, and make
service time depend on verified condition, fuel and stores. See
[scenario S05](enemy-ai-scenarios.md); native support and coefficients
remain open.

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
ammunition issues, local base stock, receipts and
verification. Use mission-dependent compatibility and resource review
under D151, with revisable reserves under D147, not fixed tier purchases. Unsupported profiles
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

D150: no arbitrary strategic sortie cap as a performance handicap.
Optimise scheduling, caching and native boundaries; measure actual native
availability and overhead. Native capacity and registration still apply;
pending groups retain identity reservations. See [S11](enemy-ai-scenarios.md).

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
Measure native streaming costs without arbitrary strategic quotas (D150).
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

Milestone 0: build and validate a read-only AI world projection and rule
review evaluator in [the offline AI laboratory](../../tools/ai_lab/README.md).
Keep the live dispatcher unchanged. The prototype is not yet connected to
verified campaign checkpoints or native readiness; no executable plans.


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
6. Integrate native long-range game installations; verify streaming,
   capture, loss, persistence and performance under D150.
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

## 6. Open-ended force generation and formations

Owner decision D154 removes fixed campaign-side Red aircraft stock and sortie
ceilings. Former reserve targets guide the purchasing mix but do not stop
procurement. Actual prices, available treasury, Red-owned bases, native aircraft
support and confirmed losses still govern what can be fielded. There is no
artificial concurrent combat or reconnaissance aircraft cap.

For combat missions, group up to four separately purchased aircraft when they
share a base, model, assignment and paid loadout. Use one native DCS group with
separate member identities and a shared mission route. If a complete package is
not yet paid and ready, allow a short assembly window instead of launching the
first aircraft alone. Remaining aircraft may form later flights.

Red departures use available parking positions first and a verified clear
runway second. If neither path is available, the aircraft stay in reserve for a
later attempt. Above-airbase airborne spawning is not a normal or fallback
departure mode. Native group takeoff, taxi behaviour, tasking, member loss,
recovery and rehost handling must be validated in DCS before treating this
behaviour as live-tested.
