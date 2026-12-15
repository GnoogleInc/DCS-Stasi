# N02B.2 — Aircraft and airfield native management (revision 2)

15 December 2026. Design only, baseline main 01843457. P1 structure/P2 behaviour and P3 logical contract draft. Sections 13–21 refine and take precedence over earlier draft contracts. [N02A](02a-native-foundation-pseudocode.md), [host protection](02a-host-safety-pseudocode.md), [N02B.1](02b1-native-entity-lifecycle-pseudocode.md) and [N01B native feasibility](01b-airfield-native-feasibility.md) apply. Level 4 only. DCS retains actual aircraft flight, movement, ATC, collisions and physical outcomes. Scope here is simulator lifecycle, observation, parking, noncombat airfield traffic administration and diagnostics; tactical mission decisions are outside this section. No production code, MIZ or live validation.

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

Revision 1 attempted rebuild/lua/parking.lua (404). Revision 2 located Parking implementation in foundation.lua:65–122; see section 13. Complete prepared-runtime audit remains pending. No new public API investigation beyond existing N01B research; no actual DCS runtime available.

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
| AIRFIELD.GEOMETRY | NORMAL / mission; optional export has distinct ID | getRunways/getParking | API/source; bounded read only |
| AIRFIELD.OCCUPANCY | NORMAL / mission; optional subscription has distinct ID | world search, positions | inference, not native ATC clearance |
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

P1/P2 drafted; P3 logical contracts refined in sections 13–21. Concrete native encodings and live proof remain open. Next define aircraft descriptor variants and observation masks; airfield identity, strip/end and stand revision semantics; reservation transitions; typed capability/receipt matrix; role-specific readiness/handoff evidence and scheduling cost/freshness limits. Inspect actual parking implementation and complete assembled caller inventory as tooling permits. P4 failure/concurrency review and P5 consolidation after exact contracts. N01B A01–A14 live lab remains unexecuted; native geometry/occupancy/ATC and loader/ABI must be locally verified. N03 transport/cache budgets, N04 admission, N05 ledger and N06 map export remain dependencies. No claim of actual runway override, safe native task mutation, new gameplay cap, full caller audit or production readiness. AF01–AF40 unexecuted design fixtures. Proposed phase names, reservation statuses and stricter direct-name validation are engineering design choices, not changes to playable behaviour.


---

## 13. Revision 2 source findings

Baseline main 8216c4c8; re-read AGENTS.md, LEARNED.md, system map and relevant current source. No native test.

- foundation.lua:65–122 contains actual local Parking pure functions, not a separate parking.lua. Existing compatibility: universal terminal 104 for all three internal modes, terminal 72 for plane, terminal 40 for helicopter; large mode only universal. Selection uses preferred terminal, neighbor cost, dedicated terminal preference, stable ID ordering, then physical clear check. Current separation and default radii are heuristics, not certified real-aircraft requirements. Preserve these source inputs as candidates, not an assurance of native terminal compatibility. Existing reserve function seeks a large stand and optionally a plane stand; no hard new quota in this contract. Its reservation is a transient layout result, not a durable shared native lock.
- foundation.lua:470–539 ramp candidate is rechecked against fresh availability, then registered later; source postcheck may retire an unsuitable display. New design requires exact role entitlement, verified native identity, bounded request and separate retirement evidence.
- foundation.lua:1256–1312 arrival parking helper distinguishes runway stop, off stand and nearby stand. Airborne inbound traffic can dispatch without a reserved stand. Current ramp preparation can request removal of a compatible owned display only, not a third-party object. Any such removal remains a separate normal retirement operation.
- foundation.lua:2730–2794 has a significant comment/code mismatch: comment states stock-only handoff outside runway, actual reserveStop also accepts reason "runway stop", and early dwell branch can retire there. Current origin-bearing supplier also has a specific outbound removal path. These are legacy role behaviours, not generally valid parking/removal evidence. Preserve as explicit unresolved role contracts; do not silently make runway-stop equivalent to parked, or extend the exception to ordinary campaign aircraft. Production runway-stop and airborne supplier exit handoff disabled pending dedicated review and native proof. No playable rule changed.
- foundation.lua:1606–1635 existing direction label function is Rayak-specific (04/22); detection uses rolling motion and runway geometry. Do not copy the labels or local thresholds to every field. Native labels/axis mapping require versioned validation; no true bearing guessed.
- player_recovery.lua:47–105 uses existing stand-nearness, stationary dwell and reconnect handling; civilian_traffic.lua:121–156 uses separate unarmed proof. Both source contracts are candidates, not live verification. Legacy immediate native handle read rejected by N02B.1.
- world04.py:52–67 existing saved stands map validates unique terminal indices but is not a general multi-field reservation ledger. Stand identity must be scoped to field and geometry, not global terminal number.

Remaining blocker: no assembled MIZ or complete source-tree caller inventory through this connector. No current gameplay or native acceptance result inferred from comments.

## 14. Stable identity, geometry revisions and observation facts

Replace section 4 composite AirfieldKey with stable session binding plus separate geometry revision. No identity changes merely because a geometry record refreshes.

TYPE FieldBindingKey = (SessionKey, FieldBindingId: Id128, BindingGeneration)
TYPE FieldBinding = (FieldBindingKey, CampaignSiteId?, NativeAirbaseId, ExactNativeName,
    Category, BindingEvidence, GeometryRevision)
TYPE GeometryKey = (FieldBindingKey, GeometryRevision)
TYPE StripKey = (GeometryKey, StripLocalId)
TYPE EndKey = (StripKey, EndLocalId)
TYPE StandKey = (GeometryKey, NativeTerminalIndex, TerminalType)
TYPE GeometryManifest = (GeometryKey, SourceBuild, SourceContext, ExpectedChunkCount,
    ExpectedRecordCounts, SnapshotDigest, Completeness)
TYPE FieldFact<T> = (Value?, Quality, SourceKind, ModelUs?, ObservationSequence,
    BindingGeneration, GeometryRevision?, EvidenceRef?)
TYPE SourceKind = NATIVE_GETTER | NATIVE_EVENT | DERIVED | REQUESTED | AUTHORITY_RESERVATION

A native airbase ID is scoped to native object namespace and session, never a campaign primary key. Source name, category and spatial binding verified consistently whether direct or fallback lookup. On conflict, do not alias another field. Native geometry chunks have exact manifest, unique index and bounded lengths. Publish new complete geometry atomically only after all expected chunks and digest match. Partial snapshots diagnostic only; keep previous complete geometry labelled stale, not current permission. Identity binding or revision mismatch invalidates operational use. Reciprocal labels/end identities independent of physical strip identity; do not count duplicate source records as extra strip capacity. If canonicalization ambiguous, hold related eligibility, not arbitrary merge.

Field binding refresh with identical verified content retains geometry revision. Changed or unverified geometry increments/invalidate revision through owner; existing reservations move HELD for revalidation, never silently free or relocate aircraft. Stable FieldBindingKey retained only when original native identity proven. Rehost creates fresh binding. Requested end label never authoritative observed end. No generalization of Rayak-specific runwayLabel. Native coordinate transformation and height reference proof required in N06. No real-world taxi or flight planning contract.

## 15. Exact logical observation masks and state separation

TYPE AircraftObservationHeader = (AircraftKey, BindingRevision, MembershipRevision,
    ModelCatalogRevision, ObservationSequence, ModelUs, ValidityMask, Coverage)
TYPE AircraftFieldMask = IDENTITY | MOTION | GROUND | OCCUPANCY | LIFE | FUEL |
    FIELD_ASSOCIATION | STAND_ASSOCIATION | EVENT_REFERENCES
TYPE Motion = (PositionMapXYZ_M, VelocityMapXYZ_MPS, InAir)
TYPE OccupancyFact = UNOCCUPIED_VERIFIED | OCCUPIED | UNKNOWN | NOT_APPLICABLE
TYPE AircraftView = (BindingState, MotionState, LandingEvidenceState, ParkingEvidenceState,
    IntentState, CurrentConflicts, LatestFacts)
TYPE MotionState = UNKNOWN | ABSENT_OBSERVED | GROUND_STOPPED | GROUND_MOVING | AIRBORNE
TYPE LandingEvidenceState = NONE | TOUCH_OBSERVED | LAND_EVENT_OBSERVED | GROUND_OBSERVED | CONFLICT
TYPE ParkingEvidenceState = NONE | CANDIDATE | VERIFIED | INVALIDATED

These are independent axes; do not flatten them into a single state whose update erases pending retirement or actual motion. Registration and claim states are N02B.1-owned. AircraftView is a derived external projection only. Unknown occupancy is never interpreted as vacant. Fuel records are explicitly typed native fraction or mass and include unit/provider validity; no arbitrary conversion. Life and fuel not required for every UI sample; role verifier requests only necessary fields. Private player identity excluded from ordinary traffic projection; occupancy yes/no/unknown suffices. No new combat telemetry or target interface in this section.

FUNCTION update_view(fact, previous):
    require exact session, identity generation and accepted observation ordering
    if stale or conflicting: mark affected fields unavailable/conflict; retain historical facts
    else apply only independently valid fields
    update motion from complete current physical observation
    update landing evidence from exact native event or approved corroboration
    update parking only through role-specific verifier; invalidate on movement/identity/geometry change
    preserve independent binding, retirement intent and ownership states
    publish source kind and age with every derived status

Normal read, optional subscription and essential existing verification are separate registry entries, not caller flags. Sample per-field age in model time; wall clock tracks bridge freshness. At pause, label simulation paused and telemetry stale in real time where relevant; no model progression or catch-up burst. Final mutation eligibility requires fresh native check, never cached UI values.

## 16. Typed aircraft creation descriptor boundary

No new creation function. All variants materialized only via N02B.1 GROUP.CREATE_AIRCRAFT / RESTORE_AIRCRAFT and N02A invoke_once. Exact native task/route construction is restricted to separately approved capability contracts; no arbitrary task, script, combat payload or route table through this boundary.

TYPE AircraftDescriptor = (GroupCreateHeader, MemberDefinitions[], AircraftVariant,
    ModelCatalogueRevision, RoleContractRevision, ApprovedNativeTemplateRef,
    PlacementReservationRefs[], RoleEvidenceRequirements)
TYPE AircraftVariant = PARKED_PROXY | PARKED_NATIVE | ARRIVAL_ROLE | CIVILIAN_ROLE |
    RECOVERY_ROLE | DIAGNOSTIC_ROLE
TYPE AircraftMemberFields = (MemberOrdinal, ModelCatalogId, Class, DisplayIdentityRef?,
    ApprovedTemplateRef, StandReservationRef?, RoleResourceRef?)
TYPE ApprovedNativeTemplateRef = (TemplateId, Revision, Digest, CapabilityProofKey)

Template ref denotes a typed, validated local descriptor owned by capability registry, not remotely executable text. Role resources (airframe entitlement, cargo manifest, test isolation) are separate authority claims, not inferred from template or native group. Creation variant cannot invent new aircraft inventory. Actual placement and native template properties verified by model/version-specific contract. Parking proxy uses existing persistent claim and must not be a second usable physical airframe; uncontrolled state request not proof of actual engine state. Civilian/test roles never gain stock. Recovery is an adoption/checkout workflow dependency in N08; do not implement automatic replacement using last snapshot alone.

N02B.1 11,264 B request = 256 B common header + 2,048 B member definitions + up to 8,960 B variant data. Proposed aircraft variant partition inside existing 8,960 B: 256 B shared role/template refs, 32 x 128 B bounded member extras = 4,096 B, 4,608 B reserved typed native variant content. Total 8,960 B. This does not establish exact C++ layout, template expansion memory, or fit of actual legacy native descriptors. Registry disables variant if native materialization, role verifier or bounded scratch/evidence cannot fit. No group splitting. Use approved bounded read-only geometry export separately, not attach entire airfield to creation request. Callsign/tail presentation identities are not unique native identities; retain existing generator only after exact role proof.

## 17. Durable stand reservation and evidence rules

TYPE StandReservation = (ReservationId, ClaimRef or RoleReservationRef, MemberKey?,
    FieldBindingKey, GeometryKey, StandKey, PhysicalSpaceKey, Purpose,
    ReservationRevision, State, EvidenceRefs, OriginalExecutionKey?)
TYPE ReservationState = PROPOSED | RESERVED | DISPATCH_FENCED | OBSERVED_MATCH |
    RELEASE_PENDING | HELD | RELEASED
TYPE StandEligibility = (ModelCompatibility, NativeAvailability, PhysicalOccupancy,
    ConflictCheck, Coverage, ObservedModelUs, EvidenceRevision)
TYPE PhysicalOccupancy = CLEAR_OBSERVED | OCCUPIED_OBSERVED | UNKNOWN
TYPE NativeAvailability = REPORTED_AVAILABLE | REPORTED_UNAVAILABLE | UNKNOWN

One authority-owned index for all roles; distinguish a general arrival capacity preference from a reservation for an exact aircraft/member. No native reservation setter assumed. PhysicalSpaceKey is validated geometry association, not just terminal index. Neighboring overlapping stand footprints must conflict even when terminal IDs differ. Different fields may reuse native terminal index without conflict. Preserve source compatibility candidates 40/72/104 and large universal-only, existing preference/arrival reserve concept; exact selection policy and local geometry acceptance deferred. No automated tactical scheduling algorithm in this contract.

| Current | Evidence / event | Next |
|---|---|---|
| PROPOSED | current role claim and fresh eligibility, atomic authority commit | RESERVED |
| RESERVED | exact bound native intent and current grant fence | DISPATCH_FENCED |
| RESERVED | canceled before dispatch, verified no possible effect | RELEASE_PENDING |
| DISPATCH_FENCED | exact observed member/stand association | OBSERVED_MATCH |
| DISPATCH_FENCED | actual different stand, conflict or unknown effect | HELD |
| any unresolved | geometry or identity invalidated | HELD |
| OBSERVED_MATCH | verified physical departure or retirement plus durable role disposition | RELEASE_PENDING |
| HELD | exact reconciliation proves compatible existing reservation | RESERVED or OBSERVED_MATCH as applicable |
| HELD | exact reconciliation proves release safe | RELEASE_PENDING |
| RELEASE_PENDING | authority commits release, no conflicting unresolved scope | RELEASED |

No other transition by time alone. Expiry is diagnostic/review trigger, never a release of physically occupied or uncertain reservation. Native arrival assignment differs from reservation: report observed stand independently; hold original reservation until safe settlement and record occupancy of actual stand even if unrelated reservation conflict. No automatic reassignment, deletion, or removal of another object's claim. Verified physical departure from stand does not release aircraft ownership; stand resource and airframe claim independent. Rehost invalidates old physical geometry proof and reconciles via N04/N05; engine swap preserves reservation state. A pending native grant freezes reservation against incompatible reuse. N02A permission, fresh identity and native evidence checked before any creation/retirement grant. A role without compatible arrival stand can record NO_RESERVED_STAND without inventing a reservation or cargo failure; no guarantee DCS will land or park.

## 18. Readiness, handoff and native capability receipt matrix

| Role | Registration / readiness evidence candidate | Handoff condition and entitlement |
|---|---|---|
| Ramp proxy | exact identity, verified grounded placement and role-specific unoccupied observation | approved representation removal only; same airframe remains owned, no new stock |
| Campaign AI | exact identity and role-required verified native state | shared eligible ground handoff only; no active-airborne retirement |
| Delivery transport | exact physical identity and approved transport role proof | separate manifest settlement under N05/N08, never count transport as delivered airframe by name |
| Delivered airframe | exact identity plus existing delivery entitlement | verified role handoff and durable claim/receipt settlement once |
| Civilian | exact identity and existing source unarmed proof | no stock entitlement; special non-ground cleanup disabled pending proof |
| Recovery | exact original checkout/adoption proof and current player exclusion | N08-specific ownership transfer; current parked dwell/retire timing candidate |
| Diagnostic | exact isolated test identity and no paid claim | test-only approved cleanup; cannot credit campaign inventory |
| Player | observed exact slot/crew association | no ordinary native group retirement or transfer |

Landing/touch/ground/parking evidence stored independently. A stopped aircraft on runway is not PARKED_VERIFIED. Legacy runway-stop stock handoff and supplier outbound removal are distinct exceptions that require separate owner-compatible role contract, exact non-player protection and local native proof; disabled until resolved, not substituted with a tactical method or silently removed from future gameplay. Current source contradicts comment; record explicitly. No generic stuck aircraft timeout grants destruction. Group retirement follows original membership, every surviving member eligible under approved role, fresh identity/occupancy and no unresolved loss. Physical absence verified per N02B.1; accounting N05.

| Symbolic ID | Work class | Input / scope | Native proof / terminal outcome |
|---|---|---|---|
| AIRCRAFT.OBSERVE | OPTIONAL | exact binding, bounded field mask | copied facts or explicit partial/unknown |
| AIRFIELD.RESOLVE | NORMAL | field binding candidate | exact identity/geometry evidence |
| AIRFIELD.GEOMETRY | NORMAL | exact field and revision | complete manifest or explicit incomplete |
| AIRFIELD.GEOMETRY_EXPORT | OPTIONAL | approved read-only bulk job | bounded chunk completion, not mutation |
| AIRFIELD.OCCUPANCY_READ | NORMAL | exact field/geometry and coverage descriptor | observed occupancy or UNKNOWN |
| AIRFIELD.OCCUPANCY_SUBSCRIBE | OPTIONAL | bounded subscription | observation only |
| AIRCRAFT.START_PARKED | NORMAL | exact group, role and requested start capability | verified effect defined by future local proof; call return alone insufficient |
| AIRCRAFT.LANDING_STYLE | NORMAL | exact group and allowlisted semantic option | verified setting readback if available; actual landing remains separate observation |
| AIRCRAFT.LINEUP | NORMAL | exact group and allowlisted semantic option | verified setting readback if available; actual movement separate |
| AIRFIELD.RADIO_SILENCE | NORMAL | exact airfield, requested audio setting | audio/setting evidence only; never clearance |
| INTERNAL.VERIFY_AIRCRAFT | ESSENTIAL | exact outstanding or held intent | bounded readback only |

All mission context unless separately verified read-only geometry export context. Option values, types, supported model/build, readback semantics and mutation availability not assumed. If effect cannot be verified per N02A, receipt remains VERIFYING or UNCERTAIN as appropriate; no repeated setting write to force response. Native API acceptance, verified option setting and observed movement remain distinct. No generic AIRCRAFT.LIFECYCLE_REQUEST enabled; individual typed registry entries only. Previously risky controller changes, exact runway/clearance, ignore obstruction, taxi/arrival stand assignment, native ATC queue and wreck clearance unavailable. No route/control code or tactical algorithms added.

## 19. Bounded sampling and external scheduling interfaces

Preserve N02A 1 ms soft budget, max 8 service steps and 32 MiB provisional arena. One native call can overrun; never preempt. Candidate cadence: active aircraft routine 2 model s, quiet/parked 10 s, civilian routine 10 s; active role verification separate N02B.1 schedule. Geometry cache refresh on session/revision invalidation, not each tick. Field occupancy subscriptions proposed 2 model s when actively requested, otherwise 10 s or unsubscribed. These are diagnostic targets, not guarantees or ATC clearance. No fixed active aircraft/flight cap. Actual spatial queries and returned object coverage can exceed budget; if supported bounded observation cannot establish full coverage, return UNKNOWN rather than claim clear. Do not attempt unbounded enumeration inside callback. No stale sample can grant a mutation.

TYPE TrafficProjection = (FieldBindingKey, GeometryRevision, ObservationRefs,
    ReservationRevision, IntentRefs, Coverage, Validity)
TYPE TrafficRequestStatus = PROPOSED | DEFERRED | REQUEST_ACCEPTED | EFFECT_VERIFIED |
    OBSERVED_MOVEMENT | UNKNOWN | HELD
TYPE TrafficReason = IDENTITY_CONFLICT | COVERAGE_UNKNOWN | RESERVATION_CONFLICT |
    NATIVE_EFFECT_UNVERIFIED | PERMISSION_RESTRICTED | CAPABILITY_UNAVAILABLE | WAITING_OBSERVED

External scheduling interface consumes immutable projection and produces typed lifecycle proposals only; no direct native clearance, flight control or movement assignment. Reasons are Stasi diagnostic classifications, not native ATC queue data. Do not equate delayed motion with native obstruction reason. Group-level requested action and per-member observed state separate. Do not repeatedly submit accepted/uncertain operations. Native verification uses bounded essential lane only for outstanding requests. Optional telemetry dropped/coalesced per N02A; critical evidence independent. Cache/dictionary/airfield geometry budgets require explicit N03 sizing; no hidden memory claim. Guard AC restriction independently denies new normal work even when scheduler has pending reservations; existing physical aircraft are not deleted for load reduction.

## 20. Additional reference fixtures (not executed)

| ID | Input | Expected |
|---|---|---|
| AF41 | same terminal index at two distinct fields | distinct StandKeys; no false collision |
| AF42 | same field geometry refreshed with identical verified content | retain revision |
| AF43 | geometry changes with live reservation | HELD and revalidate; no release |
| AF44 | geometry manifest missing final chunk | incomplete; no complete snapshot replacement |
| AF45 | direct airfield name matches but position/category conflicts | hold binding |
| AF46 | reciprocal source rows cannot be canonicalized | geometry ambiguity; no extra capacity |
| AF47 | Rayak label function considered for different field | reject unverified convention |
| AF48 | moving aircraft with pending retirement intent | preserve motion and intent separately |
| AF49 | old model time sample after newer valid sample | no state regression |
| AF50 | unknown occupancy on otherwise valid identity | no retirement grant |
| AF51 | cached parking evidence invalidated by new geometry | no current PARKED_VERIFIED permission |
| AF52 | caller includes arbitrary native task table | reject; no mutation |
| AF53 | approved template revision/digest missing | defer/unavailable |
| AF54 | variant layout arithmetic | 256+4096+4608=8960 B; layout proof pending |
| AF55 | valid native descriptor exceeds provisional variant capacity | revise schema/budget; no split/truncate |
| AF56 | separate stand reservations overlap physical space | one compatible authority reservation only |
| AF57 | reserved stand expires but physical effect uncertain | retain HELD; no free |
| AF58 | observed arrival on different stand | record actual occupancy, reconcile reservation |
| AF59 | physical departure from stand verified | stand release eligible; airframe claim remains |
| AF60 | cancellation races native grant | retain dispatch fence until exact disposition |
| AF61 | legacy runway stop with landed evidence | not PARKED_VERIFIED; special role handoff disabled pending proof |
| AF62 | source comment says outside runway but predicate includes runway stop | explicit discrepancy, no generic assumption |
| AF63 | origin supplier airborne exit cleanup request | unavailable pending separate role proof |
| AF64 | civilian lacking unarmed evidence | role registration not verified |
| AF65 | diagnostic group attempts paid inventory credit | reject accounting |
| AF66 | native option accepted, no readback | no verified setting or movement claim |
| AF67 | radio silence readback verified | audio setting only |
| AF68 | request for undefined lifecycle operation | unavailable; no arbitrary task execution |
| AF69 | occupancy search coverage incomplete | UNKNOWN, not clearance |
| AF70 | optional observations missed during pause | no catch-up backlog |
| AF71 | existing reservation survives engine swap | preserve revision and scope |
| AF72 | battery revocation with pending traffic intent | no new normal grant; retain evidence |
| AF73 | full geometry cache or subscription budget | defer explicitly, no hidden allocation |
| AF74 | native clearance unknown but observed runway empty | no native clearance claim |

## 21. Revision 2 status

P3 logical schemas, observation axes, geometry binding/revisions, reservation state machine, role evidence, receipt matrix and sampling profile drafted. AF01–AF74 are design fixtures, not executed tests. Source parking implementation located; comment/code runway handoff mismatch identified. Exact native template/variant layout, model and field proof, spatial coverage, cache budget, actual assembled-runtime call inventory and role exception decisions remain open. Next P4: review reservation/grant races, geometry invalidation, role evidence and terminal outcome conflicts, authority restart, incomplete scans and battery shutdown, then P5 consolidation. No production code, runtime build, playable change or native validation. Provisional memory split, cadence and state names chosen for refinement; no owner gameplay rule changed.
