# N02B.2 — Aircraft and airfield native management (revision 1)

15 December 2026. Design only, baseline main 01843457. P1 structure and P2 behaviour draft. [N02A](02a-native-foundation-pseudocode.md), [host protection](02a-host-safety-pseudocode.md), [N02B.1](02b1-native-entity-lifecycle-pseudocode.md) and [N01B native feasibility](01b-airfield-native-feasibility.md) apply. Level 4 only. DCS retains actual aircraft flight, movement, ATC, collisions and physical outcomes. Scope here is simulator lifecycle, observation, parking, noncombat airfield traffic administration and diagnostics; tactical mission decisions are outside this section. No production code, MIZ or live validation.

## 1. Source review and migration

Read AGENTS.md, LEARNED.md, docs/aircraft-manager.md, native feasibility and the consolidated entity gate. Direct source reads:
- rebuild/lua/aircraft_manager.lua: creation validation/defaults, lookup, 10/40 model-second watch, single-member retirement, four-second absence, stationary check, departure modes and field geometry. Shared creator is retained; no additional creator.
- rebuild/lua/airfield_resolver.lua: exact name then unique normalized/near geometry match; avoids some aliasing; current direct-name path lacks equivalent geometry/category checks. Coalition write plus readback is a distinct territory operation, not airfield traffic authority.
- rebuild/lua/foundation.lua:390–460 model descriptors, footprint, parking rows, native spatial search and ramp blocks. Search uses unit/static/cargo/scenery; source fallback footprint and margins are provisional heuristics, not certified clearance. Boolean search/field results need explicit unknown state rather than treating query failure as clear/outside.
- foundation.lua:2596–2625 formation retirement marks members before group destroy, retains route for surviving airborne members. N02B.1 adds original membership and exact claim fence.
- rebuild/lua/player_recovery.lua:40–165 recovery has waiting/reconnect handling, 0.5 m/s stationary check, stand-nearness checks, 10 model-second dwell, 20-second retirement deadline. Existing takeover via setTask and snapshot-based replacement require separate capability and player-adoption review; not automatically enabled. Current replacement is not evidence of exact retained loadout/damage.
- rebuild/lua/civilian_traffic.lua:121–156 civilian cleanup and 10-second scan; checks no carried ammunition before confirming readiness. Separate role rule, no paid aircraft accounting; non-ground cleanup not a generic aircraft operation.
- src/mission/campaign/fleet.lua:155–280 legacy footprint, clearance search, reserve stands, terminal compatibility, native recheck and uncontrolled parked proxies. Retain geometry concepts and reserve-space policy; reject immediate post-addGroup handle use and uncertain object destruction.
- docs/aircraft-manager.md documents seven creation boundaries consolidated through Fleet.aircraft.spawn; build asserts no remaining direct aircraft pcall addGroup. Role-specific handoff and monitoring remain distinct. This is source evidence, not exhaustive generated-runtime audit.
- N01B and LEARNED record prior Rayak desired 04 versus observed 22, silent ATC no observable benefit, wingman route loss after lead removal, landing-style option as request, direct controller speed changes associated with crashes. No causal crash proof. Keep those constraints.

Attempted direct read of rebuild/lua/parking.lua returned 404; current Parking.choose/reserve callers inspected in foundation.lua and aircraft_manager.lua but implementation location and complete prepared-runtime audit remain pending. No new public API investigation beyond existing N01B research; no actual DCS runtime available.

## 2. Ownership and invariants

Aircraft manager: typed aircraft descriptors, copied observations, identity/role verification and permitted native lifecycle hooks. Airfield manager: geometry, copied parking and movement observations, reservation eligibility checks, traffic diagnostics. Authority owns durable asset claims, resource reservations and requested operations. External worker owns derived scheduling proposals and read-only geometry analysis, not native grants. StasiGuard independently owns safety permission; supervisor owns process stop.

A01 aircraft physical identity is N02B.1 RepresentationKey + member ordinal and exact NativeId.
A02 desired state, accepted native request and observed effect are independent records.
A03 registration does not prove departure, landing, parking or delivery settlement.
A04 airfield or runway request cannot be reported as native assignment/clearance without capability evidence.
A05 physical occupancy, native parking availability and Stasi reservations are independent.
A06 unknown query or incomplete scan is not clear or free.
A07 no removal of player object, or ordinary retirement of active airborne campaign aircraft.
A08 group-wide physical removal requires every original member accounted for and every surviving member independently eligible; no removal of lead while wingman airborne.
A09 all mutations inherit N02A invocation gate and N02B.1 identity, claim and evidence contracts.
A10 no work-class bypass, artificial strategic sortie cap, or destructive load reduction for laptop protection.
A11 no new arbitrary Lua/controller task execution interface. Only bounded typed, capability-proven lifecycle operations; native combat tasks are outside this document.
A12 no source or native proof of ATC occupancy override, explicit runway clearance or arbitrary taxi assignment.

## 3. Logical types and observed aircraft state

TYPE AircraftKey = MemberKey (N02B.1)
TYPE AircraftClass = FIXED_WING | ROTARY_WING
TYPE AircraftRole = RAMP_PROXY | CAMPAIGN_AI | DELIVERY_TRANSPORT | DELIVERED_AIRFRAME | CIVILIAN | RECOVERY | DIAGNOSTIC | PLAYER
TYPE Phase = UNKNOWN | REGISTERING | GROUND_STOPPED | GROUND_MOVING | AIRBORNE | LANDED_OBSERVED | PARKED_CANDIDATE | PARKED_VERIFIED | RETIRE_PENDING | ABSENT | CONFLICT
TYPE FieldValue<T> = (Value?, Quality, ObservationSequence, ModelUs, EvidenceRef?)
TYPE AircraftObservation = (
    AircraftKey, BindingRevision, MembershipRevision, NativeGroupId?, NativeUnitId?,
    ModelCatalogId, Class, Role, Position, Velocity, InAir, Occupancy,
    Life?, Fuel?, AirfieldAssociation?, StandAssociation?, EventRefs, Coverage
)
TYPE RequestedOperation = (OperationId, RequestKey, BindingRevision, DesiredValue, Status)
TYPE NativeEffect = (ExecutionKey, NativeReceipt, ObservedEvidence, Quality)
TYPE AircraftDerivedState = (AircraftKey, Phase, PhaseEvidence, ObservedAirfield?, ObservedStand?, ObservedRunway?, UpdatedModelUs, Conflicts)

All native fields copied with individual validity and model timestamp. Host monotonic watchdog independent. Native getPoint/getVelocity/inAir/getLife/getFuel/getPlayerName are existing or candidate observations, not proof that every model exposes useful values. Fuel fraction versus mass is explicit and conversion requires model-specific verified data; no default zero. DCS map-local x/z horizontal, y altitude; route x/y convention isolated in adapter. Airfield association from geometry is inferred, not proof of landing permission or destination.

FUNCTION derive_phase(observation, lifecycle):
    if exact identity conflict: CONFLICT
    if pending registration: REGISTERING
    if required observation unreadable/stale: UNKNOWN
    if complete absence observed: ABSENT (not a loss or settled handoff)
    if inAir verified true: AIRBORNE
    if inAir verified false and movement verified: GROUND_MOVING
    if inAir verified false and stationary: GROUND_STOPPED
    refine with accepted landing event and geometry if available
    refine to PARKED_CANDIDATE only with role-specific compatible stand/ground evidence
    refine to PARKED_VERIFIED only after required dwell and fresh role proof
    if retire invocation pending: retain lifecycle RETIRE_PENDING separately from observed motion

Phase is a derived view, not a second binding state machine. A stopped aircraft on runway is not parked. Landed event, touchdown, rollout, parking and shutdown are distinct; a missing event does not invent a transition. A group can have mixed individual phases; no leader-only state substituted for all members. Returning, inbound and desired start are requested roles/intent labels, not physical observations.

## 4. Airfield identity and geometry

TYPE AirfieldKey = (CampaignSiteId?, NativeName, AirfieldCategory, GeometryRevision, SessionKey)
TYPE RunwayStrip = (AirfieldKey, StripId, NativeSourceRefs, Centre, LengthM, WidthM, AxisConvention, GeometryQuality)
TYPE RunwayEnd = (StripId, EndId, NativeLabel?, ObservedLabel?, DirectionQuality)
TYPE StandKey = (AirfieldKey, NativeTerminalIndex, TerminalType, GeometryRevision)
TYPE StandObservation = (StandKey, Position, NativeAvailability, NativeTOFlag, Coverage, ObservedModelUs)
TYPE AirfieldObservation = (AirfieldKey, NativeId, NativeCoalition, Category, Position, Strips, Stands, Coverage, GeometryVersion)

FUNCTION resolve_airfield(site_descriptor):
    read candidate by exact native name
    require verified category, position association and unique campaign binding
    if exact candidate fails: report conflict; do not silently select another field
    if no exact candidate: inspect bounded versioned list of normalized-name and geometry candidates
    if one supported candidate and no alias collision: return copied binding evidence
    else: AMBIGUOUS or UNAVAILABLE

Direct-name path now proposed to require same validation as fallback. No silent site ownership change as part of geometry discovery. Native IDs session-scoped, not persistent aliases. Airfields, FARPs and ships distinct; fixed-wing use of road bases/arbitrary locations not established and not added here. Geometry revisions invalidate stale reservation/observation interpretations, not asset identities. Native runway strips versus reciprocal ends must be canonicalized only after local geometry convention proof; duplicate rows do not imply two independent strips. No assumed true-bearing conversion or course sign across APIs.

FUNCTION read_geometry(field):
    require exact bound airfield and current capability
    copy validated finite runway/parking values using bounded read-only jobs
    if coverage incomplete: mark partial; don't publish complete replacement
    return immutable versioned geometry snapshot

Geometry is normally cached externally, refreshed on session/version changes and explicit invalidation; dynamic availability sampled separately. Terrain taxi network remains N01B discovery lead, no writable taxi interface claimed. Large geometry responses use N02A bounded chunk contract. No per-frame map scan.

## 5. Parking and reservation administration

TYPE ReservationState = PROPOSED | RESERVED | NATIVE_REQUESTED | OBSERVED_OCCUPIED | RELEASE_PENDING | HELD | RELEASED
TYPE StandReservation = (ReservationId, StandKey, RepresentationKey, MemberOrdinal, Purpose,
    ClaimRevision, GeometryRevision, State, RequestedAtModelUs, EvidenceRefs)
TYPE Occupancy = CLEAR_OBSERVED | OCCUPIED_OBSERVED | UNKNOWN
TYPE StandEligibility = (Compatibility, NativeAvailability, PhysicalOccupancy, ReservationConflict, EvidenceQuality)

One authority-owned reservation index shared by all Stasi aircraft roles; not a native ATC lock. A native terminal may become occupied between reservation and use, including by an unrelated player. Record stand type, geometry, native availability, physical observation and reservation independently. Current source terminal types 40/72/104 and TO_AC flag interpretation are candidates; verify model/field compatibility before enabling. Use model bounding geometry and existing conservative fallback only under explicit role proof; missing model/geometry never implies fit. Preserve existing arrival-space policy; exact reserve counts/compatibility and large-aircraft treatment in next refinement. No arbitrary stand count quotas.

FUNCTION assess_stand(field, aircraft, stand):
    require current geometry, model descriptor and compatibility profile
    read native availability and bounded physical occupancy evidence
    compare all current reservations with same physical space
    if any required evidence invalid: UNKNOWN
    if incompatible, occupied or reserved by other: NOT_ELIGIBLE
    else return OBSERVED_ELIGIBLE with exact evidence revision

FUNCTION reserve_stand(request):
    authority transaction:
        require exact claim/role and fresh eligibility
        require no overlapping reservation
        record reservation, original evidence and revision
    before native invocation recheck under N02A grant
    if native evidence changes: defer or release only unused reservation through authority
    do not remove occupant to satisfy reservation

Requested stand and observed parking remain separate. Existing player or unrelated AI always preserved. Reservation expiry cannot release a still-occupied or uncertain physical claim. No compatible arrival stand is not automatically delivery failure; distinguish destination storage capacity, requested parking and actual native outcome. Do not promise arrival parking assignment.

## 6. Runway observation and native ATC supervision

TYPE RunwayObservation = (StripId, GeometryRevision, ObservedObjects, Coverage, ModelUs, Quality)
TYPE Obstruction = (ObjectRef, ObservedMotion, OccupancyEvidence, OwnerClass, IdentityQuality)
TYPE TrafficIntent = (IntentId, RepresentationKey, FieldKey, RequestedOperation, RequestedRunwayEnd?, Status, EvidenceRefs)
TYPE TrafficStatus = REQUESTED | ACCEPTED_BY_ADAPTER | OBSERVED_MOVEMENT | WAITING_NATIVE | UNKNOWN | COMPLETED | HELD

FUNCTION observe_strip(field, strip):
    require exact geometry revision and supported bounded native observation
    copy relevant physical observations including player and unrelated traffic
    distinguish actual observed intersection from uncertain geometry/coverage
    return CLEAR_OBSERVED / OCCUPIED_OBSERVED / UNKNOWN
    never identify a native ATC blocker without native evidence

An observed obstacle is not necessarily the reason DCS is withholding movement. Conversely a strip with no observed physical obstacle does not prove native clearance. Taxiway/approach geometry is diagnostic only pending actual geometry and interface proof. No instruction to ignore a real collision, remove unrelated traffic, suppress damage or override native separation.

External traffic administration may maintain requests, waiting reasons and stand reservations, and issue supported typed lifecycle requests through N02A. It cannot confer native clearance. Proposed scheduler interfaces accept readiness/availability snapshots, return deferred or requested status, and reconcile actual native events. No tactical routing or flight-control algorithm here. Keep requested runway preference, native accepted route (if proven), observed runway and source quality distinct. No guessed native queue read. No duplicate route/option writes merely because movement is delayed. Radio silence is audio behaviour only; option 36 landing style and option 37 lineup are unverified capability candidates, not promises of paired landings or exact clearance.

## 7. Stalled motion and recovery diagnostics

FUNCTION classify_wait(observation, intent):
    if identity uncertain: IDENTITY_HELD
    if player occupied or occupancy unknown: PROTECTED
    if stale/missing movement evidence: OBSERVATION_UNKNOWN
    if motion consistent with waiting: WAITING_NATIVE
    if supported role-specific elapsed/dwell criteria met: STALLED_CANDIDATE
    return diagnostic with evidence and clock

A timeout alone proves neither failure nor native blocker. No automatic destruction, teleport, duplication or airborne replacement to clear a runway. Role-specific approved handoff may reuse N02B.1 retirement when exact identity, non-player status, current eligibility and physical evidence are proven. Stuck detection thresholds, recovery eligibility and any additional allowed native operations need later refinement and local evidence. No generic retry of ambiguous command. Wreckage clearance and native runway damage operations remain unavailable absent supported capability. Player recovery uses distinct adoption/checkout contract and never ordinary group retirement of an occupied player slot. Existing native controller takeover and snapshot replacement paths are source candidates, not enabled by design.

## 8. Landing, parking and formation handoff

FUNCTION assess_handoff(binding, role):
    require exact original group membership revision
    require accepted loss/survivor partition, no unresolved member
    for each surviving member:
        require fresh identity, verified unoccupied status
        require role-specific grounded/stopped/parking evidence
        require relevant original ownership and reservation proof
    if all independently eligible: propose shared N02B.1 retirement
    else hold affected representation; preserve native group

Physical touchdown does not imply completed delivery. Aircraft that landed but remain on runway are not confirmed parked. Existing role policy may permit grounded handoff without a native stand when storage/parking is unavailable; exact conditions must be defined and verified before enabling, no default removal solely on runway intersection. No individual removal to accelerate formation completion. Preserve original retirement intent before native call and require repeated sampled absence per N02B.1; native disappearance and durable settlement distinct. Existing player recovery parked dwell 10 model seconds and 20-second retirement timeout are source baselines, not universally applicable. Parked proxies, logistics transports, delivered airframes and civilian flights have distinct settlement entitlements.

## 9. Native capability catalogue

These symbolic operation IDs are not DCS API names. All default unavailable for production until exact version/context proof and N02B/N03 bounded schemas. Read-only lab can be explicitly authorised per N02A; no arbitrary invocation.

| Operation family | Class / context | Candidate source | Evidence / limit |
|---|---|---|---|
| AIRCRAFT.OBSERVE | OPTIONAL / mission | native getters and shared binding | source/API candidate; copied observations |
| AIRFIELD.RESOLVE | NORMAL / mission | Airbase.getByName/world.getAirbases | source; exact category/geometry proof needed |
| AIRFIELD.GEOMETRY | NORMAL or separately registered optional export / permitted context | getRunways/getParking | API/source; bounded read only |
| AIRFIELD.OCCUPANCY | NORMAL observation or OPTIONAL subscription, separate IDs | world search, positions | inference, not native ATC clearance |
| GROUP.CREATE_AIRCRAFT | NORMAL / mission | N02B.1 shared Fleet.aircraft.spawn | source; typed role descriptor still pending |
| GROUP.RESTORE_AIRCRAFT | NORMAL / restoring | same shared creator | N04 restore gate |
| AIRCRAFT.START_PARKED | NORMAL / mission | documented Start candidate in N01B | local effect proof pending |
| AIRCRAFT.LIFECYCLE_REQUEST | NORMAL / mission | individually typed supported operations only | no arbitrary task blob; exact contracts pending |
| AIRCRAFT.LANDING_STYLE / LINEUP | NORMAL / mission | N01B upstream option candidates | enum/model/version effect proof pending |
| AIRFIELD.RADIO_SILENCE | NORMAL / mission | setRadioSilentMode candidate | radio only, no clearance bypass |
| GROUP.REQUEST_RETIRE | NORMAL / mission | N02B.1 shared lifecycle | exact role preconditions and absence proof |
| INTERNAL.VERIFY_AIRCRAFT | ESSENTIAL / owned verifier | N02B.1 readback | existing outstanding request only |
| ATC.IGNORE_OBSTRUCTION / FORCE_CLEARANCE / EXACT_RUNWAY / TAXI_ASSIGN / ARRIVAL_STAND_ASSIGN / NATIVE_QUEUE_READ | unavailable | no supported callable established in N01B | do not implement placeholder or advertise |

Separate operation IDs for optional observation, normal read and essential existing verification; caller cannot select class. All typed commands inherit current session, identity, authority, independent AC permission, bounded scope and receipt verification. No per-frame controller writes. Previously risky direct setSpeed and airborne reroute disabled by default. Exact schemas, operation-specific verification, evidence budget and immutable classes to be refined. No new native mutation path outside N02A.

## 10. Host safety and performance

Use external immutable geometry and observation projections; native adapters only copy due fields and apply permitted bounded requests. Group add/remove serialized per advancing mission epoch. Initial active/quiet observation cadences inherited from N02B.1; exact aircraft/airfield subscription budget pending. Critical lifecycle events independent of optional telemetry. No gameplay caps to fit a bridge buffer. On DC or unknown AC stop new traffic requests/creation/retirement; bounded essential readback and controlled shutdown only. Do not attempt to save power by destroying aircraft, changing native physics or bypassing firmware. Engine replacement retains representation, reservation and pending request identities. Host supervisor remains independent.

## 11. Reference fixtures (not executed)

| ID | Input | Expected |
|---|---|---|
| AF01 | exact airfield name but wrong category | conflict, no binding |
| AF02 | two matching geometry candidates | ambiguous, no automatic selection |
| AF03 | native airfield ID from old session | reject |
| AF04 | duplicate reciprocal runway rows | no assumed separate strips |
| AF05 | invalid geometry sample | partial/unknown, no clearance claim |
| AF06 | native stand marked free but occupied by player | not eligible, preserve player |
| AF07 | two roles reserve overlapping stand | one authority reservation wins |
| AF08 | reservation becomes occupied before native grant | defer, no overwrite |
| AF09 | native stand chosen differs from request | preserve requested and observed values separately |
| AF10 | unknown physical search result | UNKNOWN, not clear |
| AF11 | no observed runway obstacle | no native clearance claim |
| AF12 | stationary object near runway but uncertain geometry | diagnostic unknown |
| AF13 | native delay with no known reason | WAITING_NATIVE / UNKNOWN |
| AF14 | radio silence accepted | no inferred occupancy override |
| AF15 | requested 04, observed 22 | report distinct ends, no false compliance |
| AF16 | landing style accepted without observed effect | request accepted only |
| AF17 | unsupported force-clearance request | unavailable, zero native calls |
| AF18 | caller labels normal creation ESSENTIAL | reject class bypass |
| AF19 | native registration but no movement evidence | registered, not departed |
| AF20 | touchdown event while still rolling | landed observed, not parked |
| AF21 | stationary aircraft on runway | not parked verified |
| AF22 | missing occupancy field | no retirement grant |
| AF23 | one formation member airborne | no ordinary whole-group handoff |
| AF24 | every surviving member eligible but unresolved loss | hold |
| AF25 | complete eligible group, current fence | shared retirement request only |
| AF26 | destroy returned, no absence proof | no stock credit |
| AF27 | civilian registration lacks required unarmed proof | no role registration success |
| AF28 | player reconnects during recovery review | protect player, no ordinary removal |
| AF29 | snapshot suggests replacement but original identity uncertain | hold, no duplicate |
| AF30 | native controller call previously risky | disabled by default |
| AF31 | battery removed during pending creation | no subsequent normal grant |
| AF32 | battery removed after grant | existing call may finish; evidence preserved |
| AF33 | engine replacement with stand reservations | same authority records, no recreated aircraft |
| AF34 | geometry revision changes during reservation | revalidate, no silent reassignment |
| AF35 | buffer capacity insufficient for complete geometry | bounded chunks or explicit incomplete coverage |
| AF36 | late death during retirement | preserve original intent; reconcile, no guessed loss |
| AF37 | absence after landing without verified handoff | hold role settlement |
| AF38 | active airborne group requested for generic cleanup | deny |
| AF39 | arrival stand unavailable | not automatic cargo failure; role evidence required |
| AF40 | unsupported wreck clearance | no mutation |

## 12. Next refinement and dependencies

P1/P2 drafted, P3 exact contracts incomplete. Next define aircraft descriptor variants and observation masks; airfield identity, strip/end and stand revision semantics; reservation transitions; typed capability/receipt matrix; role-specific readiness/handoff evidence and scheduling cost/freshness limits. Inspect actual parking implementation and complete assembled caller inventory as tooling permits. P4 failure/concurrency review and P5 consolidation after exact contracts. N01B A01–A14 live lab remains unexecuted; native geometry/occupancy/ATC and loader/ABI must be locally verified. N03 transport/cache budgets, N04 admission, N05 ledger and N06 map export remain dependencies. No claim of actual runway override, safe native task mutation, new gameplay cap, full caller audit or production readiness. AF01–AF40 unexecuted design fixtures. Proposed phase names, reservation statuses and stricter direct-name validation are engineering design choices, not changes to playable behaviour.
