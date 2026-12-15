# N02B.2 — Aircraft and airfield native management (revision 4, consolidated)

15 December 2026. Design only. Baseline main c954c5f4. Replaces revisions 1–3 retained in [Git history](https://github.com/GnoogleInc/DCS-Stasi/blob/c954c5f4046be7acb008ba78413d402248681e18727eace4b80a7b3e4f54e3ce/docs/plan/mission-next/02b2-aircraft-airfield-pseudocode.md). [N02A](02a-native-foundation-pseudocode.md), [N02B.1](02b1-native-entity-lifecycle-pseudocode.md), [host protection](02a-host-safety-pseudocode.md) and [N01B](01b-airfield-native-feasibility.md) apply. Level 4, native pilot/physical authority, AC-only simulation. No production approval or live verification.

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

Baseline main 8216c4c8; re-read AGENTS.md, LEARNED.md, system map and relevant current source. No native test.

- foundation.lua:65–122 contains actual local Parking pure functions, not a separate parking.lua. Existing compatibility: universal terminal 104 for all three internal modes, terminal 72 for plane, terminal 40 for helicopter; large mode only universal. Selection uses preferred terminal, neighbor cost, dedicated terminal preference, stable ID ordering, then physical clear check. Current separation and default radii are heuristics, not certified real-aircraft requirements. Preserve these source inputs as candidates, not an assurance of native terminal compatibility. Existing reserve function seeks a large stand and optionally a plane stand; no hard new quota in this contract. Its reservation is a transient layout result, not a durable shared native lock.
- foundation.lua:470–539 ramp candidate is rechecked against fresh availability, then registered later; source postcheck may retire an unsuitable display. New design requires exact role entitlement, verified native identity, bounded request and separate retirement evidence.
- foundation.lua:1256–1312 arrival parking helper distinguishes runway stop, off stand and nearby stand. Airborne inbound traffic can dispatch without a reserved stand. Current ramp preparation can request removal of a compatible owned display only, not a third-party object. Any such removal remains a separate normal retirement operation.
- foundation.lua:2730–2794 has a significant comment/code mismatch: comment states stock-only handoff outside runway, actual reserveStop also accepts reason "runway stop", and early dwell branch can retire there. Current origin-bearing supplier also has a specific outbound removal path. These are legacy role behaviours, not generally valid parking/removal evidence. Preserve as explicit unresolved role contracts; do not silently make runway-stop equivalent to parked, or extend the exception to ordinary campaign aircraft. Production runway-stop and airborne supplier exit handoff disabled pending dedicated review and native proof. No playable rule changed.
- foundation.lua:1606–1635 existing direction label function is Rayak-specific (04/22); detection uses rolling motion and runway geometry. Do not copy the labels or local thresholds to every field. Native labels/axis mapping require versioned validation; no true bearing guessed.
- player_recovery.lua:47–105 uses existing stand-nearness, stationary dwell and reconnect handling; civilian_traffic.lua:121–156 uses separate unarmed proof. Both source contracts are candidates, not live verification. Legacy immediate native handle read rejected by N02B.1.
- world04.py:52–67 existing saved stands map validates unique terminal indices but is not a general multi-field reservation ledger. Stand identity must be scoped to field and geometry, not global terminal number.

Remaining blocker: no assembled MIZ or complete source-tree caller inventory through this connector. No current gameplay or native acceptance result inferred from comments.

Revision 3 audit baseline a33f87e6. Re-read AGENTS.md, LEARNED.md, N02A revision 6 and N02B.1 revision 4. Reviewed current aircraft_manager.lua and airfield_resolver.lua alongside the source ranges already recorded in section 13. The current Fleet.aircraft.onField returns false after unsuccessful/invalid runway and parking queries; false is not sufficient proof of being outside all field geometry. Current resolver direct-name lookup returns without fallback's category/geometry checks. The source's native searches, geometric margins and stationarity checks are candidates only; no guarantee of complete native coverage, collision clearance or native ATC reasoning. The prepared runtime was not built and no live DCS test was performed.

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

TYPE AircraftKey = MemberKey (N02B.1)
TYPE AircraftClass = FIXED_WING | ROTARY_WING
TYPE AircraftRole = RAMP_PROXY | CAMPAIGN_AI | DELIVERY_TRANSPORT | DELIVERED_AIRFRAME | CIVILIAN | RECOVERY | DIAGNOSTIC | PLAYER

Aircraft/airfield observations do not confer ownership, native clearance or physical control. N02B.1 owns shared representation lifecycle and N05 owns accounting. StasiGuard permission is independent. The external scheduler is a consumer/proposer only.

## 3. Aircraft observation and derived state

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



TYPE FactOrder = (SessionKey, ProducerStream, ProducerGeneration, ObservationSequence)
FUNCTION accept_fact(new, current):
    require exact session, binding generation and producer identity
    if duplicate exact sequence/content: return NO_CHANGE
    if same sequence with different content: fault; hold affected scope; return CONFLICT
    if incomparable streams: store separately; return NEEDS_CORROBORATION
    if older sequence: retain history if needed; return HISTORICAL
    if current identity conflict: hold exact scope; invalidate affected facts; return CONFLICT
    if latest current required read invalid: mark that fact unknown; return INVALIDATED
    else update valid fields and explicit quality; return UPDATED
    never combine stale independent fields into a fresh grant snapshot

Native timestamps are model time, not cross-context causal order. A repeated timestamp does not provide a second dwell sample. Event and observation sequences remain separate. An older invalid sample cannot erase a newer current value; a new failed required query cannot retain an older value as current permission. Clock reset or producer generation mismatch invalidates evidence according to N02A. Routine display may retain last known value with age/quality, never treat it as current eligibility.



TYPE AircraftObservation = (AircraftObservationHeader, NativeGroupId?, NativeUnitId?, ModelCatalogId,
    AircraftClass, AircraftRole, Motion?, Occupancy?, Life?, Fuel?,
    FieldAssociation?, StandAssociation?, EventRefs, FieldValidity)
TYPE FieldFact<T> = (Value?, Quality, SourceKind, ModelUs?, FactOrder,
    BindingGeneration, GeometryRevision?, EvidenceRef?)
TYPE SourceKind = NATIVE_GETTER | NATIVE_EVENT | DERIVED | REQUESTED | AUTHORITY_RESERVATION

FUNCTION update_view(new_fact, previous):
    result = accept_fact(new_fact, appropriate_current_stream_fact)
    if result in {NO_CHANGE, HISTORICAL}: return previous
    derive motion only from valid current physical facts
    if required identity or motion unknown: motion UNKNOWN
    else if complete absence proof: ABSENT_OBSERVED (not a settled loss)
    else if inAir verified true: AIRBORNE
    else if grounded and movement verified: GROUND_MOVING
    else if grounded and stationary verified: GROUND_STOPPED
    else UNKNOWN
    keep landing events as separate evidence history; invalidate current parking on movement/conflict
    preserve pending retirement, claim and request state independently
    if incomparable evidence: do not infer chronology or merge into a grant snapshot
    publish per-field source, validity and age

Native getter availability and semantics are version/model proof gates. Map-local x/z horizontal, y vertical; native route x/y conversion stays in adapter. No true-bearing assumption. Fuel unit/fraction/mass explicitly typed, life and fuel optional where not required. Landing, touchdown, ground movement, parking and engine shutdown are distinct; registration is not departure. No full host census exported as player knowledge. Normal, optional and essential observation separate immutable classes. Real freshness distinct from model time; no pause catch-up. Final native pre-grant check uses coherent current required evidence, never cached UI facts.

## 4. Airfield binding and geometry publication

TYPE FieldBindingKey = (SessionKey, FieldBindingId: Id128, BindingGeneration)
TYPE FieldBinding = (FieldBindingKey, CampaignSiteId?, NativeAirbaseId, ExactNativeName,
    Category, BindingEvidence, GeometryRevision)
TYPE GeometryKey = (FieldBindingKey, GeometryRevision)
TYPE StripKey = (GeometryKey, StripLocalId)
TYPE EndKey = (StripKey, EndLocalId)
TYPE StandKey = (GeometryKey, NativeTerminalIndex, TerminalType)
TYPE RunwayStrip = (StripKey, NativeSourceRefs, CentreMapXYZ, LengthM, WidthM, AxisConvention, GeometryQuality)
TYPE RunwayEnd = (EndKey, NativeLabel?, DirectionEvidence, DirectionQuality)
TYPE StandGeometry = (StandKey, PositionMapXYZ, TerminalType, NativeTOFlag?, GeometryQuality)
TYPE GeometryManifest = (GeometryCaptureKey, SourceBuild, ExpectedChunkCount, ExpectedRecordCounts, SnapshotDigest, Completeness)
A manifest describes a capture, not a new complete geometry revision before validation. Native airbase IDs use N02B.1 AIRFIELD native namespace.

FUNCTION resolve_airfield(site_descriptor):
    query exact native name and validate identity, category, spatial association and unique binding
    if exact candidate exists but conflicts: hold; no fallback alias
    if no exact candidate: check bounded versioned list of normalized-name and geometry candidates
    require one supported candidate and no alias conflict
    return copied binding evidence or AMBIGUOUS/UNAVAILABLE

FUNCTION read_geometry(field):
    require exact binding and supported read-only context
    stage bounded copied validated finite geometry under unique capture identity
    if source coherence or coverage unproven: return incomplete diagnostics
    submit manifest/chunks for authority publication; do not update current geometry here

TYPE FieldGeometryStatus = VALID | STALE | INVALID | AMBIGUOUS
TYPE GeometryCaptureKey = (FieldBindingKey, CaptureId, SourceRevision, SourceContext)
TYPE GeometryValidity = (FieldBindingKey, LastCompleteGeometryRevision?, ValidityRevision, Status, Reason)
TYPE GeometryCapture = (GeometryCaptureKey, ExpectedCount, ManifestDigest, StagedChunks, SourceCoherenceProof, ExpectedValidityRevision, RefreshToken)

FieldBindingKey identifies a native airfield binding in one session. GeometryRevision identifies a complete validated content version, not individual refresh attempts. ValidityRevision increases on invalidation or reinstatement even if complete content is unchanged. A manifest must identify one coherent source capture; individual chunks carry exact CaptureKey/index/digest. Geometry cannot be stitched from independent reads taken across changing source contexts. If the native API cannot provide coherent capture within supported bounded staging, publish incomplete diagnostics only. No claim of an atomic simulator snapshot beyond proven native semantics.

FUNCTION publish_geometry_capture(capture):
    require current field binding, source context and capture identity
    if refresh token superseded or authority validity revision differs:
        retain historical diagnostics only; no invalidation of newer current geometry
    require all expected unique bounded chunks, valid record counts and matching digest
    require supported coherent source evidence and valid geometry mapping
    if any proof absent:
        compare-and-invalidate in authority only if exact binding and refresh token still current;
        retain prior complete geometry as historical
        return INCOMPLETE
    transaction in authority:
        compare current field binding, refresh token and expected validity revision
        if stale capture: retain history; no current publication
        if complete content changed:
            increment complete geometry revision
            fence affected traffic intents and reservation scopes
        if status previously invalid/stale OR content changed: advance validity revision
        install current immutable snapshot and VALID status
        retain identical valid complete content/revision on no-op refresh
    publish new geometry and corresponding reservation-hold projection together

ON geometry_or_binding_invalidated(field):
    close affected new grants before any new reservation use
    invalidate cached parking evidence, field associations and occupancy coverage
    retain old reservation footprints and immutable evidence
    if old geometry cannot map into current physical space:
        hold affected field resource scope conservatively
    require verified reconciliation and current bounded authority scope projection before resume

A native field disappearing or changing name cannot be rebound merely from a nearby field. Direct exact-name and fallback candidates must satisfy identical uniqueness/category/position proof. If a moving field's geometry cannot be represented coherently (ship or unsupported mobile site), its relevant operations unavailable; do not assume fixed-world geometry. No new road-base or mobile-airfield support claimed. Reciprocal runway records may reference one physical strip; preserve ambiguity rather than create extra independent capacity. No exact native runway or taxi assignment asserted.

At most one current operational refresh token per field. New refresh supersedes older staged work without permitting stale failure to invalidate newer data. An actual validity loss closes new grants; routine refresh does not erase valid geometry unless invalidation or supported freshness rules require it. Geometry revision and validity revision checked at final grant. Native write of airfield coalition is a separate territory operation, not traffic control. No generalized Rayak labels, fixed-wing roadbase or writable taxi interfaces. Geometry chunks use N02A bounded read-only transfer, N06 owns external map cache.

## 5. Runway and stand occupancy evidence

TYPE CoverageKey = (FieldBindingKey, GeometryRevision, ValidityRevision, CoverageRevision, QueryContractId)
TYPE CoverageStatus = COMPLETE | PARTIAL | INVALID | STALE
TYPE FieldIntersection = INSIDE_OBSERVED | OUTSIDE_OBSERVED | UNKNOWN
TYPE OccupancyResult = (CoverageKey, CoverageStatus, PositiveEvidenceRefs, NegativeEvidenceRef?, ModelUs, FactOrder)

TYPE RunwayObservation = (StripKey, CoverageKey, ObservedObjects, ModelUs, Quality)
TYPE Obstruction = (ObjectRef, ObservedMotion, OccupancyEvidence, OwnerClass, IdentityQuality)
TYPE StandObservation = (StandKey, NativeAvailability, PhysicalOccupancy, CoverageKey, ModelUs)

FUNCTION interpret_occupancy(result):
    if exact current positive intersection evidence exists:
        report OCCUPIED_OBSERVED with explicit coverage status
    else if full current supported query coverage AND verified negative evidence:
        report CLEAR_OBSERVED
    else:
        report UNKNOWN
    never report native ATC clearance or native blocker identity

An early-terminated search after finding a positively identified obstacle can establish that obstacle, not complete field coverage. Search budget exhaustion, invalid object reads, unsupported categories, callback error or geometry mismatch cannot establish clear. Old positive observations remain historical after freshness expires; absence of a fresh positive is not a clear result. A strip or parking area observed clear is not a guarantee against movement between observation and invocation. If field intersection cannot be classified using complete valid geometry, return UNKNOWN rather than OUTSIDE_OBSERVED. Ordinary parking/handoff cannot depend on an unknown runway/stand association. This corrects the Boolean false ambiguity in existing Fleet.aircraft.onField.



FUNCTION assess_stand(field, aircraft, stand):
    require current binding, valid geometry, model catalogue and compatibility proof
    read bounded current native availability and physical occupancy
    compare current authority reservation projection across relevant geometry revisions
    if any confirmed incompatibility/occupancy/conflict: NOT_ELIGIBLE with evidence
    else if any required fact unknown or coverage incomplete: UNKNOWN
    else: OBSERVED_ELIGIBLE with exact evidence revisions

Positive obstruction evidence must refer to exact current geometry and identity; partial coverage does not make it negative evidence. Source terminal compatibility 40/72/104, universal-only large mode, footprint margin and arrival capacity preference are existing heuristics requiring proof. Native availability, physical occupancy, and Stasi reservation independent. Neither clear nor reserved means native clearance. A field intersection of UNKNOWN is never ordinary off-runway proof. Taxiway and runway geometry diagnostic only; no native blocker cause inferred.

## 6. Aircraft descriptor and capability registry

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

GROUP.CREATE_AIRCRAFT / GROUP.RESTORE_AIRCRAFT / GROUP.REQUEST_RETIRE remain the N02B.1 registry entries, not duplicate operation IDs. INTERNAL verifier only for exact outstanding/held lifecycle record. AIRFIELD.GEOMETRY_EXPORT optional, bounded read-only context only when verified. Each candidate remains unavailable for production until precise native effect evidence, input size and proof gates satisfied. Start, landing-style, lineup and radio setting are separate typed operations; no generic task blob. No private engine access.

## 7. Single durable reservation lifecycle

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
| DISPATCH_FENCED | verified no-effect/unused or role occupancy release disposition | RELEASE_PENDING |
| any allocated unresolved state | geometry or identity invalidated | HELD |
| OBSERVED_MATCH | verified physical departure or retirement plus durable role disposition | RELEASE_PENDING |
| HELD | exact reconciliation proves compatible existing reservation | RESERVED or OBSERVED_MATCH as applicable |
| HELD | exact reconciliation proves release safe | RELEASE_PENDING |
| RELEASE_PENDING | new contradictory evidence or unresolved fence | HELD |
| RELEASE_PENDING | authority commits release, no conflicting unresolved scope | RELEASED |



TYPE ReservationFence = (ReservationId, ReservationRevision, ClaimRefOrRoleRef,
    FieldBindingKey, GeometryRevision, ValidityRevision, ScopeRevision, IntentKey?)
TYPE ReservationFootprint = (ReservationId, OriginalGeometryKey, ValidatedPhysicalSpaceRef, MappingQuality)
TYPE ResourceDisposition = UNUSED_VERIFIED | OCCUPANCY_RELEASE_VERIFIED | HELD_UNCERTAIN

Reservation index is authority-owned and contains all allocated nonreleased reservations, including HELD and RELEASE_PENDING, across old geometry versions; PROPOSED records are not allocated resources. Geometry revision is not a resource namespace that can evade existing physical conflicts. Physical space association requires proven mapping; unknown mapping holds the conservative affected field/overlap scope. Do not invent cross-field disjointness from different names or terminal indices. Different fields may be independent only when bindings and physical spaces proven distinct. Native adapter checks exact bounded authority scope projection before grant; projection overflow closes scope instead of truncating claims (N02A).

FUNCTION commit_reservation(proposal):
    transaction in sole authority:
        require current asset/role claim and field binding
        compare expected geometry, validity, reservation and scope revisions
        require complete fresh eligibility for this proposal
        require no overlapping unresolved physical reservation under any relevant revision
        require current operational permission and no conflicting request fence
        insert durable reservation and immutable footprint evidence
        commit new reservation/scope revision
    return reservation identity; not native parking assignment

FUNCTION fence_for_dispatch(reservation, intent):
    transaction in sole authority:
        compare exact reservation/claim/geometry/validity/scope revisions
        require RESERVED and no incompatible intent
        bind immutable intent and original reservation
        enter DISPATCH_FENCED
    N02A pre-grant checks exact current projection and fresh native identity/eligibility
    restriction before grant denies; after grant at most already-granted call may finish
    no lock held across native call; no claim of distributed atomicity

FUNCTION request_release(reservation, evidence):
    if request assigned but potentially dispatched and no terminal disposition:
        use N02A exact withdrawal/disposition; retain original fence; return PENDING
    if terminal no-effect proven for intent AND reservation created by intent AND unused verified:
        mark only this reservation RELEASE_PENDING
    else if role occupancy release verified with exact original evidence:
        mark eligible reservation RELEASE_PENDING
    else:
        HELD, retain scope
    existing occupied or unrelated reservation never released by this cancellation

FUNCTION commit_release(reservation, expected_revision, release_decision):
    transaction in sole authority:
        validate immutable release decision identity and evidence reference
        if already RELEASED for same immutable release decision: return previous outcome
        compare exact reservation version and current scope/evidence disposition
        require state RELEASE_PENDING
        if conflicting new evidence or unresolved intent: HELD; no release
        if release_decision.disposition in {UNUSED_VERIFIED, OCCUPANCY_RELEASE_VERIFIED}:
            mark RELEASED; retain historical footprint and transaction evidence
            publish new reservation revision atomically with relevant claim disposition
        else HELD
    released reservation does not itself certify physical space clear

Any unresolved state retains exclusion until durable release; PROPOSED is not an allocated resource. RELEASED immutable history; late contradictory evidence opens separate reconciliation and a current affected-scope hold (not resurrection of a historical reservation). Claim of an occupied aircraft is retained on canceled retirement. Verified departure from a stand may release stand allocation without retiring airframe. Native unrelated occupancy remains observed separately, even after release of our unused reservation; a new allocation always reassesses fresh coverage. Different actual stand: hold original reservation as appropriate, record observed occupancy and resolve conflicts without evicting another aircraft. No automatic reassignment or replacement.

If field invalidation occurs after a grant, the original request may have applied. Preserve its original reservation/geometry revision, accept evidence in original identity, then reconcile to new geometry. Never reinterpret old coordinates as current stand proof without validated mapping. Authority may close a field scope without globally stopping unrelated verified fields; if identity/cross-field overlap unknown, conservative larger hold allowed. No gameplay capacity quota introduced.

Transition table is normative; unallocated proposal cancellation creates no resource release. RELEASED cannot transition; reconcile late contradictory evidence separately. Expiry only requests review. For arrival roles permitted without reserved stand, record NO_RESERVED_STAND and defer to native outcome and approved role evidence; no implied capacity, clearance or delivery success. Retain source arrival-capacity preference without introducing a fixed gameplay quota.

## 8. Parking, readiness and handoff evidence

TYPE ParkingWatch = (AircraftKey, MembershipRevision, FieldBindingKey, GeometryRevision,
    ValidityRevision, RoleRevision, FirstSampleModelUs?, LastSampleModelUs?, EvidenceRefs, Status)

FUNCTION update_parking_watch(watch, observation):
    require exact aircraft/session and ordered fact attribution
    if accepted as historical or duplicate: return unchanged watch
    if sample timestamp older than last accepted: return HISTORICAL; do not reset current watch
    if current role, membership or geometry/validity revision changed OR
       conflicting identity, movement, relevant event gap, unknown player occupancy,
       or incomplete required ground/stationary/stand evidence:
        reset/invalidate watch; return INCOMPLETE
    else if duplicate model timestamp: do not advance
    else if first sample or gap exceeds approved role maximum:
        begin new sample run
    else append bounded distinct sample evidence
    verify only if role dwell and all required fresh facts are satisfied
    retain prior landing/touchdown evidence separately; never infer engine shutdown

Role-specific dwell thresholds and maximum sample gap require actual native proof. The existing player recovery 10 model-second parked dwell is a source candidate, not a universal threshold. N02B.1 retirement absence proof remains a separate post-invocation verifier (three complete distinct samples spanning at least four model seconds, maximum adjacent gap three seconds, no unresolved relevant event gap). Parking dwell cannot substitute for that absence proof. A later departure or takeoff invalidates parking eligibility, not historical landing evidence. Final native pre-grant check cannot use watch alone.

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



FUNCTION assess_handoff(binding, role):
    require approved role contract and exact original representation/claim/membership revision
    require accepted live/loss partition and no unresolved members
    for each surviving member:
        require current complete identity, verified player exclusion and required role evidence
        require approved ground/stationary/parking evidence for ordinary retirement
    if any required evidence absent: HOLD
    else propose N02B.1 shared group retirement, not a direct removal
    final pre-grant checks in supported native callback; no native effect from this proposal

All role evidence pinned to original invocation; parking watch is precondition only, not a terminal native handoff receipt. Native ground/parking verification cannot be retroactively supplied by an unrelated cached fact. All ordinary campaign airborne aircraft and player occupied/unknown objects protected. Existing special role exceptions explicitly unresolved, not a removal or alteration of playable behaviour.

## 9. Native requests, evidence and accounting

TYPE TrafficOperationKey = (RequestKey, ExecutionKey?, RepresentationKey?, FieldBindingKey?, OperationId)
TYPE EffectRecord = (TrafficOperationKey, DesiredRevision, InvocationBoundaryCrossed,
    NativeReceiptVersion, SettingEvidence?, MovementEvidence?, ScopeDisposition)
TYPE RoleHandoffCase = (OriginalExecutionKey, RepresentationKey, RoleContractRevision,
    FrozenMembershipRevision, ClaimRefsDigest, ReservationRefs, EntitlementRef?, EvidenceRefs)

Request acceptance, supported setting readback and actual native movement are separate. A successful API return with no effect proof does not terminalize as VERIFIED; follow N02A VERIFYING or UNCERTAIN. If an option-setting verifier proves a supported setting, terminal VERIFIED is limited to that setting, not aircraft behaviour. If no readback or approved effect verifier exists, capability remains test-only/unavailable for production. Desired value equality with old cached setting is not a new native observation. No setter reissue just because native movement delayed. A later incompatible desired operation requires a new authority intent only after original effect scope resolved; no in-flight mutation by replacing its payload. Native state may change independently; report observed drift, do not silently overwrite or repeat setting.

FUNCTION accept_aircraft_evidence(case, evidence):
    require original immutable identity, exact request/member/role and source revision
    if duplicate: return previous evidence disposition
    if late evidence contradicts terminal receipt or role accounting:
        append separate reconciliation case; hold affected current scopes; return HELD
    if required role proof incomplete:
        preserve original claims, reservation and entitlement; return PENDING
    else request existing N02B.1/N05 atomic disposition
    never apply cargo or aircraft accounting directly in aircraft/airfield manager

A physical registration receipt does not settle delivery. A touchdown or landing event alone does not settle cargo or airframe. A subsequent disappearance alone does not prove verified handoff. Formation eligibility must use frozen original membership and current accepted survivor/loss partition, with every surviving member independently verified. No partial settlement assumed for a group; any role requiring per-member cargo/asset outcomes must explicitly define N05 contract. A late casualty after a completed settlement may affect successor claims; do not silently reverse accounting, delete successor or repeat delivery. Use immutable evidence and separate authority correction. Distinct supplier runway-stop, outbound supplier and civilian non-ground cleanup role exceptions stay disabled pending separate proof and owner-compatible contracts; no replacement behaviour introduced. Existing player recovery needs N08 adoption proof; last known snapshot is not proof original native aircraft gone or unoccupied.

When contradictory late evidence arrives, stop ordinary settlement in that call. A reconciliation disposition is separate, with its own evidence/claim revision. No duplicate physical or ledger execution.

## 10. Traffic diagnostics and scheduling interface

Preserve N02A 1 ms soft budget, max 8 service steps and 32 MiB provisional arena. One native call can overrun; never preempt. Candidate cadence: active aircraft routine 2 model s, quiet/parked 10 s, civilian routine 10 s; active role verification separate N02B.1 schedule. Geometry cache refresh on session/revision invalidation, not each tick. Field occupancy subscriptions proposed 2 model s when actively requested, otherwise 10 s or unsubscribed. These are diagnostic targets, not guarantees or ATC clearance. No fixed active aircraft/flight cap. Actual spatial queries and returned object coverage can exceed budget; if supported bounded observation cannot establish full coverage, return UNKNOWN rather than claim clear. Do not attempt unbounded enumeration inside callback. No stale sample can grant a mutation.

TYPE TrafficProjection = (FieldBindingKey, GeometryRevision, ObservationRefs,
    ReservationRevision, IntentRefs, Coverage, Validity)
TYPE TrafficRequestStatus = PROPOSED | DEFERRED | REQUEST_ACCEPTED | EFFECT_VERIFIED |
    OBSERVED_MOVEMENT | UNKNOWN | HELD
TYPE TrafficReason = IDENTITY_CONFLICT | COVERAGE_UNKNOWN | RESERVATION_CONFLICT |
    NATIVE_EFFECT_UNVERIFIED | PERMISSION_RESTRICTED | CAPABILITY_UNAVAILABLE | WAITING_OBSERVED

External scheduling interface consumes immutable projection and produces typed lifecycle proposals only; no direct native clearance, flight control or movement assignment. Reasons are Stasi diagnostic classifications, not native ATC queue data. Do not equate delayed motion with native obstruction reason. Group-level requested action and per-member observed state separate. Do not repeatedly submit accepted/uncertain operations. Native verification uses bounded essential lane only for outstanding requests. Optional telemetry dropped/coalesced per N02A; critical evidence independent. Cache/dictionary/airfield geometry budgets require explicit N03 sizing; no hidden memory claim. Guard AC restriction independently denies new normal work even when scheduler has pending reservations; existing physical aircraft are not deleted for load reduction.

FUNCTION classify_wait(observation, intent):
    if identity uncertain: IDENTITY_HELD
    if player occupied or occupancy unknown: PROTECTED
    if stale/missing movement evidence: OBSERVATION_UNKNOWN
    if motion consistent with waiting: WAITING_NATIVE
    if supported role-specific elapsed/dwell criteria met: STALLED_CANDIDATE
    return diagnostic with evidence and clock

A timeout alone proves neither failure nor native blocker. No automatic destruction, teleport, duplication or airborne replacement to clear a runway. Role-specific approved handoff may reuse N02B.1 retirement when exact identity, non-player status, current eligibility and physical evidence are proven. Stuck detection thresholds, recovery eligibility and any additional allowed native operations need later refinement and local evidence. No generic retry of ambiguous command. Wreckage clearance and native runway damage operations remain unavailable absent supported capability. Player recovery uses distinct adoption/checkout contract and never ordinary group retirement of an occupied player slot. Existing native controller takeover and snapshot replacement paths are source candidates, not enabled by design.

Requested runway/end and observed end are separate facts. No automatic retry, removal, native flight control or assertion of clearance from stalled motion. Traffic statuses are projection labels, not an alternative receipt state machine. Exact identity/occupancy unknown protects affected object.

## 11. Recovery, bounded work and host safety

Worker replacement reloads a read-only projection of durable reservations, geometry validity, traffic intents and unresolved claims. It cannot clear HELD, reset native observations, create duplicate aircraft or resend uncertain requests. Authority incarnation replacement closes mutation grants, reconciles exact current link, claim/reservation revisions, outstanding receipts, event gaps and geometry validity, then publishes bounded affected-scope projection before reopening (N02A/N05). If durable index missing or geometry/identity unmappable, retain hold; do not construct new free capacity by examining visible aircraft alone. Rehost creates new physical binding generations; old native IDs and physical proof are historical only. N04/N05 restore authority controls rebind and verified settlement.

Native observation jobs own bounded cursor and capture identity, do not hold DCS handles across callbacks. Large incomplete geometry/occupancy jobs explicitly return PARTIAL/UNKNOWN; no multi-tick snapshot coherence claim unless supported. External worker may index copied geometry; no native API from background thread. Native scheduler uses existing N02A rotating lanes and 1 ms/8-step soft budget; one native call can overrun. Keep one bounded due job per subscription, no catch-up backlog. Failed query or full evidence cache records reason and defers with bounded retry policy; no unbounded repeated scan. Fairness conditional on callbacks returning and budget availability. No new memory arena allocation: exact geometry staging, subscription/cache and evidence limits require N03 layout and actual native source proof. If unrelated field requests can proceed with known nonoverlapping scope, do so; no global blockage merely because one stand is uncertain. Unknown scope may conservatively block larger area.

Battery/thermal stop revokes NORMAL and OPTIONAL grants independent of engine, including normal aircraft retirement, new occupancy reads and geometry exports. Bounded essential existing verification/evidence/close only when host policy and context permit. Stop coordinator does not wait indefinitely for field reconciliation or parking availability. Do not try to finish all flights, remove occupied aircraft or clear runways to reduce workload. Original claims and pending receipts preserved through verified checkpoint when possible; uncertainty if interrupted. Guard/supervisor absolute deadlines remain authoritative; native callback hang does not block process stop request. Replug does not cancel latched stop. No automatic mission restart.

## 12. Audit and downstream gates

| Finding | Failure mode | Corrected design |
|---|---|---|
| C-AF01 | late observation invalidates newer fact | reject older/duplicate per-stream facts; current invalid sample explicitly invalidates |
| C-AF02 | native IDs reused or field alias changes | stable session binding, generation fence, explicit conflict |
| C-AF03 | chunks from different geometry captures combined | one capture identity and complete immutable source manifest |
| C-AF04 | partial geometry refresh changes revision and appears valid | separate operational validity revision; no fabricated complete geometry |
| C-AF05 | old reservation disappears from index on new geometry | retain physical footprint claims across revisions; conservative field hold if unmappable |
| C-AF06 | overlap check only compares same terminal ID | authority transaction covers physical resource scope, geometry generation and claim version |
| C-AF07 | two fields/aliases claim same physical area | canonical binding and conservative cross-field overlap scope where geometry intersects |
| C-AF08 | geometry changes or occupancy arrives after precheck | exact current fence plus fresh native read before grant; after grant preserve uncertainty |
| C-AF09 | reserve canceled after dispatch, or failed before invocation | exact durable no-effect disposition; release only operation-owned resources |
| C-AF10 | release pending races a new request or changed occupancy | compare-and-commit reservation release and occupancy projection; no eligibility inferred |
| C-AF11 | incomplete search reports clear | positive observation survives partial coverage; negative result requires full proven coverage |
| C-AF12 | unknown field intersection treated as outside runway | tri-state geometry classification; unknown denies ordinary parking proof |
| C-AF13 | repeated stationary sample/old landing evidence authorizes handoff | distinct fresh sampled dwell, movement/event invalidation and role proof |
| C-AF14 | native option request accepted but effect not verified | separate call receipt, actual setting proof and physical observation |
| C-AF15 | older option/traffic intent superseded while invocation unresolved | freeze affected scope; no repeated native writes |
| C-AF16 | late casualty contradicts verified handoff or cargo receipt | immutable receipt, authority reconciliation; no automatic stock reversal |
| C-AF17 | engine/authority replacement loses reservation or scans | worker rebuilds projection only; authority reconciles durable scopes before resume |
| C-AF18 | host stop arrives mid-flight operation | revoke new grants; no battery-specific physical removal |
| C-AF19 | missing identity/occupancy coverage on civilian or recovery cleanup | explicit role proof gate; no generic non-ground exception |
| C-AF20 | scan/cache backlog grows or one field blocks all observation | bounded per-job storage, conditional fair service, explicit gaps/holds |

Revision 4 removes superseded flat aircraft phase, duplicate geometry and reservation models, and competing handoff routines. Additional corrections: observation acceptance returns explicitly before state change on historical/duplicate facts; coherent geometry capture uses refresh token and expected validity revision; incomplete capture invalidation compare-and-commits; request release cannot proceed while dispatch disposition pending; release requires RELEASE_PENDING and exact immutable decision; contradictory late evidence returns HELD instead of falling through to normal settlement. These are design-level findings.

| Gate | Required proof/contract | Default until satisfied |
|---|---|---|
| N02B | assembled runtime inventory and caller ownership, concrete typed variants, role and operation evidence, special supplier/civilian/recovery exception review | affected production capabilities disabled |
| N01B / native lab | build/context-specific geometry, occupancy coverage, supported options and observed native behaviour | no clearance, runway/stand/taxi override or native queue support |
| N03 | exact wire and ABI, capture coherence and bounded staging, dictionary/cache/subscription budget, fenced projection | no production cutover |
| N04 | session binding, restoration, single startup gate | no implicit restoration |
| N05 | claim/reservation and entitlement settlement, release, correction and reconciliation | no ledger cutover |
| N06 | immutable map geometry and native coordinate convention proof | no unverified spatial binding |
| N08 | player adoption and supplier logistics role policies | no automatic replacement or unsupported special handoff |
| N10 | offline fixture execution, local native verification, unchanged-client acceptance, actual host sensor/stop tests | no playable release |

Remaining source discrepancy: supplier stock-only runway-stop versus comment, outbound supplier retirement and civilian non-ground removal must have approved role-specific contracts and native proof. No substitute behaviour or tactical method selected. Complete generated-runtime inventory and local testing not performed. P5 local design gate is complete for downstream specification only, not production readiness. Reopen baseline if later contract conflicts.

## 13. Reference fixtures (not executed)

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
| AF75 | older invalid fact arrives after newer valid fact | no current regression |
| AF76 | same fact sequence with different content | conflict; affected scope held |
| AF77 | facts from incomparable producers | preserve separately; no invented causal ordering |
| AF78 | latest required query fails after older valid fact | current field unknown, older value historical |
| AF79 | chunks from different source captures | no complete geometry publication |
| AF80 | partial refresh after prior complete revision | invalidate operational validity, no fabricated geometry revision |
| AF81 | identical complete content after invalidation | same geometry revision, new validity revision |
| AF82 | native field ID reused with different binding generation | conflict; no old reservation grant |
| AF83 | old geometry reservation overlaps new revision stand | retain exclusion across revisions |
| AF84 | old footprint cannot map into new geometry | affected field scope held |
| AF85 | two aliases overlap physical resource | canonical conflict; no independent reservations |
| AF86 | competing reservations share expected scope revision | one commit; other reassesses |
| AF87 | geometry changes before dispatch grant | defer; exact old fence invalid |
| AF88 | geometry changes after grant | original effect may finish; preserve evidence and reconcile |
| AF89 | fenced request proven no effect | unused operation-owned reservation eligible for release |
| AF90 | cancellation while aircraft already occupies stand | preserve physical claim and occupancy |
| AF91 | new conflict during RELEASE_PENDING | HELD, no release |
| AF92 | duplicate immutable release decision | same result; no double release |
| AF93 | unused reservation released while unrelated aircraft occupies space | reservation released, physical occupancy remains; no free claim |
| AF94 | late evidence contradicts released reservation | historical record immutable; new affected-scope hold |
| AF95 | positive intersection found during incomplete scan | observed occupied with partial coverage |
| AF96 | search times out without positive evidence | UNKNOWN, not clear |
| AF97 | runway lookup and parking lookup both fail | field intersection UNKNOWN, not outside |
| AF98 | same model timestamp repeated during parking dwell | no additional dwell evidence |
| AF99 | new movement or event gap during dwell | invalidate parking watch |
| AF100 | parking watch verified but post-removal absence not verified | no physical handoff settlement |
| AF101 | native setting verified but actual movement differs | setting receipt remains scoped; observed effect separate |
| AF102 | desired option changes while prior invocation uncertain | hold overlapping intent; no repeat setter |
| AF103 | group registration verified, delivery entitlement unresolved | no delivery credit |
| AF104 | late loss contradicts completed role accounting | separate reconciliation, preserve original receipt/history |
| AF105 | worker restarts while reservations held | projection rebuilt; claims and fences unchanged |
| AF106 | authority restarts with missing durable reservation map | hold affected scope; no inferred free capacity |
| AF107 | one field scan exceeds budget | incomplete coverage, other independent eligible jobs can proceed |
| AF108 | geometry cache full of pinned records | backpressure; no eviction of required evidence |
| AF109 | battery stop during pending field export | suspend optional export, no catch-up |
| AF110 | DCS callback hangs during handoff | external stop deadline remains; unresolved intent held |
| AF111 | unsupported civilian airborne cleanup request | unavailable pending role proof |
| AF112 | old-session field receipt matches new terminal number | historical only; no new reservation mutation |
| AF113 | superseded incomplete geometry capture arrives after successful newer refresh | historical only; do not invalidate current geometry |
| AF114 | repeated exact release after scope revision advanced | return previous outcome before comparing mutable revisions |
| AF115 | historical observation rejected by ordering check | derived view unchanged |
| AF116 | old refresh fails while newer capture already committed | compare-and-invalidate fails; newer validity preserved |
| AF117 | routine identical valid geometry refresh | no content or validity revision churn |
| AF118 | request_release while exact dispatch disposition pending | return pending; retain exclusion |
| AF119 | release decision presented for reservation not RELEASE_PENDING | no release |
| AF120 | contradictory late evidence otherwise contains complete role proof | return HELD; separate reconciliation, no ordinary settlement |
| AF121 | unallocated PROPOSED candidate abandoned | no allocated resource or physical claim released |
| AF122 | stale parking sample predates current valid watch | history only; no current dwell regression |

## 14. Worked paper traces (not executed)

AFT01: reserve stand A at geometry revision 7; revision 8 changes its index. Old reservation stays HELD with original footprint; new proposal overlapping that space blocked until verified mapping/disposition.
AFT02: two proposals pass cached eligibility; authority compares common resource revision and commits one reservation. Other proposal recomputes; native occupancy may still change, requiring final fresh check.
AFT03: native spawn grant crosses before cancel; reservation remains DISPATCH_FENCED. Exact cancellation TOO_LATE; observed different stand recorded; unresolved original reservation retained until authority settlement.
AFT04: query finds exact obstruction before scan completes. OCCUPIED_OBSERVED with PARTIAL coverage. Next scan times out with no positive evidence; UNKNOWN, not clear or native clearance.
AFT05: aircraft stationary, landing event recorded; then geometry invalidates or aircraft moves. Parking watch resets; no generic retirement grant. Existing landing history preserved.
AFT06: setting request returns success but no supported readback; no VERIFIED setting. Delayed movement is not a retry signal. Hold original scope pending evidence/disposition.
AFT07: native handoff verified, authority crashes before accounting. Original claims and reservations survive; recovered exact receipt settles once. If evidence unavailable, hold.
AFT08: unplug during active verifier. Normal/optional work denied on revocation/expiry; bounded essential evidence allowed only when host policy permits. Supervisor stops process without waiting for parking or traffic completion.
AFT09: geometry capture chunks from different source revisions arrive under same field. Manifest/capture validation fails; prior complete data historical, operational validity held.
AFT10: old observation arrives after newer valid motion fact. It remains historical; no parking state regression. Current invalid query instead marks required field unknown.

AFT11: superseded capture fails after newer complete capture committed. Its invalidation compare fails; no state regression. Original capture remains historical.
AFT12: reservation cancellation arrives with dispatched intent unresolved. request_release returns pending; reservation remains excluded. After exact no-effect disposition, RELEASE_PENDING and commit_release can proceed; physical occupancy independently reassessed.

## 15. Acceptance and continuation

AF01–AF122, AFT01–AFT12 specified, not executed. Check identities, class, context, scope, size, evidence and native outcome for every concrete operation; no parallel invocation or inventory path. Candidate 32-member profile, 32 MiB native arena, 1 ms/8-step budget, sampling targets and geometry validity rules remain provisional. No production code or MIZ changed. Next N02B.3: ground and static native entity interfaces (creation, identity, observation, placement and retirement), then remaining warehouse, terrain, player, and mission-setting families. Continue staged refinement and do not select N03 transport until N02B catalogue gate complete.
