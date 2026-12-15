# N02B.3 — Ground units, field infrastructure and decorative statics

15 December 2026 · Design only · Source baseline [593a0923](https://github.com/GnoogleInc/DCS-Stasi/tree/593a09238361fea64b82f5abe3edeb33e5edfce97e0c1d2a68fb8a76c76588c2). No native capability enabled.

[Invocation](02a-native-foundation-pseudocode.md), [HostGuard](02a-host-safety-pseudocode.md), [entity lifecycle](02b1-native-entity-lifecycle-pseudocode.md) and [airfield geometry](02b2-aircraft-airfield-pseudocode.md) govern this section. D71, D73–74, D88, D91–97, D118, D123 and D153 apply. The adapter answers what exists, where it is and which physical change it witnessed. Authority alone spends supplies, records loss, authorises capture or releases a claim.

## 1. Migration audit

Paths below are relative to the repository root. This is a source audit. Prepared mission parity remains a build gate.

| Evidence | Retain | Change and reason |
|---|---|---|
| tools/build.py, src/mission/order.txt, src/mission/legacy/zone_handler.lua 1012/1121 and ctld.lua 1718/2153/2374 | linked site objects and distinct cargo identity | Legacy MIST static calls remain reference material. Running both cargo owners could spend the same supplies twice. |
| rebuild/world04.py 189–197, ground06.py 199–233, enemy07.py 87–136, site_scenery.py 14–25, ground_manager.py 21–77 | check assembled caller graph and unique patch anchors | Raw foundation.lua still contains direct calls rewritten on preparation. A text search for addGroup cannot prove static, service or removal coverage. |
| rebuild/lua/ground_manager.lua 3–39, 40–98 | Fleet.ground.spawn, idle route, exact enumeration, terrain, field exclusions and capture primitives | Shared delayed identity verification adds IDs, control and freshness. Keep policy out of the manager. |
| foundation.lua 733–921 and enemy_counter.lua 22–69 under rebuild/lua | persistent garrison tokens, delayed checks, landed team using same manager | Three missing reads prompt review. They cannot distinguish unload from destruction. A group handle alone cannot grant presence. |
| ground_construction.lua 93–259, 563–614, 741–836 | independent footprint search, stable component order, movement and survivor restore | Remove immediate partial-group cleanup and blind retry after ambiguous invocation. Stop global construction only when scope cannot be bounded. |
| ground_construction.lua 274–394, 395–515 | explicit service eligibility, shared support and included FARP children | A missing unit on first poll cannot earn salvage. Replace string-based repair path with a disabled typed capability pending proof. |
| supply_transport.lua 103–142, 325–335 | already-paid cargo, destination link and local field balance | Mass change precedes creation. Persist both outcomes separately so restart between calls cannot duplicate cargo. |
| site_scenery.lua 40–245 and docs/site-scenery.md | independent decorative slots and deterministic layout | Replace same-frame readback and repeated destroy attempts with one watched request per slot. |
| rebuild/ground06.py 9–69, 106–112 and src/Commander/GroundCatalogue.json | original and versioned packages, component cost allocation, field and service variants | Pin package revision and exact ordered component list. Re-expanding the current build alias on restore could add components. |

## 2. Stable identities and ownership

```text
PackageKey = (CampaignId, PackageId:Id128)
SlotKey = (PackageKey, OriginalOrdinal:U16)
PackageRevision = (PackageKey, Revision, RecipeRevision, OrderedSlotDigest,
                   OwnerRevision, LocationRevision, FundingRef)
Slot = (SlotKey, EntityKey, ModelCatalogId, CostShare, ConditionRevision,
        Status, LastVerifiedPose?, HealthBasisPoints?, EvidenceRef?)
SlotStatus = INTACT | LOST | RECOVERED | CONVERTED | UNRESOLVED
BindingMap = (RepresentationKey, OriginalDefinitionsDigest,
              PackageRevisionAtAllocation, ordered pairs(MemberOrdinal, SlotKey))
PropKey = (SessionKey, SiteId, LayoutRevision, SlotNumber)
FieldLink = (SlotKey, RepresentationKey, StaticNativeId, FieldBindingKey,
             WarehouseBindingRef, ServiceRevision)
```

Every durable component has one EntityKey, including zero-cost support. Garrison slots use immutable site, profile generation and loss token to allocate those keys. Replacing the desired profile cannot rewrite an active binding. A prop uses a session-scoped synthetic EntityKey and the shared physical claim mechanism. Keep its serial and destruction record through worker changes. A new mission has its own decorative history. A field is one asset with multiple native views, never a second spendable entity.

Keep the complete package manifest across every representation. Allocate dense native ordinals only at **new** representation creation, mapping surviving slots in original order. Never compact an active binding. For slots [1 lost, 2 intact, 3 recovered, 4 intact], a new binding maps 1→2 and 2→4. Registration expects two exact native members. Original slot 4 keeps its cost share. A missing original record, duplicate token, unresolved previous effect or mixed version blocks allocation. An empty survivor set records a no-work decision without issuing a native request.

Use N02B.1 serial allocation for all objects. Static candidate name STS- plus 32 uppercase token hex digits, hyphen and 16 serial hex digits (53 bytes). Burn the serial even on collision. Check group, unit, static and airbase namespaces before grant. No inferred adoption. A static has a dedicated identity (RepresentationKey, name, exact STATIC ID, model, side, kind, registration evidence, optional field link). Never fabricate a group ID. Field and static numeric IDs belong to distinct namespaces. Equality alone establishes no link.

## 3. Operation registry and layout

All mutations are one N02A invoke_once under current scope, session, authority revision, lifecycle, capability and independent guard. No caller can upgrade its work class. Disabled means reject before native grant. Verification, event capture and held-case reconciliation use existing internal operations only.

| Operation | Class and phase | Subject and proof |
|---|---|---|
| GROUP.CREATE_GROUND / GROUP.RESTORE_GROUND | NORMAL READY / NORMAL RESTORING | N02B.1 header, member definitions, GroundV1, restore permit where applicable |
| GROUP.REQUEST_RETIRE | NORMAL READY | all eligible surviving members, frozen revision and handoff |
| STATIC.CREATE_PROP / STATIC.RETIRE_PROP | OPTIONAL READY | one decorative slot, current layout and footprint or exact registered identity |
| STATIC.CREATE_FIELD / STATIC.RESTORE_FIELD | NORMAL READY / NORMAL RESTORING | one helicopter field, independent warehouse evidence required |
| GROUND.RECOVER_MEMBER | NORMAL READY | one eligible component of a multi-survivor registered group, disabled pending survivor proof |
| GROUND.REPAIR_MEMBER | NORMAL READY | one living component, typed setter and same-ID readback required, disabled pending proof |
| ENTITY.RESOLVE / ENTITY.SAMPLE | inherited | ground uses shared member observer, static uses the exact view observer below |

No general static destroy, field demolition, arbitrary task, script text, native handle or per-role spawn endpoint. Single remaining member recovery uses whole-group retirement. A prop can be skipped before admission. Once granted it has the same receipt and evidence obligations as other physical effects.

```text
GroundV1 fixed prefix (256 bytes)
    package, plan, funding, scope, geometry-set, restore references   6 × 16
    package, plan, coverage, role digests                           4 × 32
    package, plan and coverage revisions                           3 × 8
    routeProfile U16, role U16, anchorOrdinal U16, flags U16
GroundEntry (64 bytes, parallel to corresponding shared member definition)
    Xmm I64, Zmm I64, HeightMm I64, HeadingMicrorad U32, RadiusMm U32
    OriginalOrdinal U16, controlProfile U16, skillProfile U16, flags U16
    ConditionRevision U64, PlacementProofId Id128
StaticV1 (512 bytes total, mutually exclusive with GroundV1)
    256-byte common identity prefix (representation, reservation, request,
        authority, role, namespace and descriptor digests with bounded refs)
    128-byte pose/profile (one GroundEntry, type/shape/category/side profile
        IDs 4 × U32, layout/slot/field references 3 × Id128)
    128-byte extension (placement, field, funding and restore digests)
```

Ground request maximum 256 + 32×64 + 256 + 32×64 = 4,608 B inside 11,264 B. Shared evidence 128 + 32×48 + 384 = 2,048 B. The 384 B extension comprises six 32 B digests (plan, mapping, role, coverage, condition, handoff), eight 16 B immutable evidence references, four U64 revisions and 32 B validity/status masks. Static uses the same evidence ceiling with a dedicated identity header. All unused bytes zero. Never truncate. Exact header packing, durable referenced evidence availability and bounded native lookup cost require N03/N05 proof. If a dependency cannot be pinned inside the existing budget, defer admission. A digest cannot replace its evidence.

Map position uses N02B.1 axes. Reject nonfinite, out-of-map, overflow, inconsistent height, invalid headings or unsupported catalogues before conversion. Normalize valid input angles modulo a turn before nearest microradian encoding, wrap a rounded full turn to zero. Native unit x/y = map X/Z in metres. Route anchor is an explicit live member (the landed-team caller uses placed[2]). Emit only the audited stationary Ground Nothing route, speed zero, ground height, approved catalogue flags and empty task list. Other route types require separate review. Derive country, side, playerCanDrive and model from the approved role. Never accept a client-specified native table.

## 4. Placement and concurrent reservations

One shared placement service accepts an immutable role profile. Commander drafts are previews. Confirmation freezes the exact recipe, draft revision, source, world scope, selected cargo and package ID. Repeating a confirmation returns its existing intent. Editing cannot alter dispatched work.

```text
plan_step(job, allowance):
    require same map, geometry validity, catalogue, source and draft revisions
    if expired or changed: discard speculative cursor, return STALE
    order work by descending clearance radius then original ordinal
    while allowance remains and cursor has work:
        candidate = next deterministic point for current slot
        if coverage unavailable: retain cursor on this point, yield NEED_EVIDENCE
        if outside role domain or intersects accepted footprint: advance, continue
        if terrain, field or object query incomplete: yield NEED_EVIDENCE
        if obstructed: advance, continue
        store accepted pose by original slot, restart candidate cursor for next slot
    if slot exhausted without fit: discard entire plan, return NO_FIT(slot)
    if incomplete: yield cursor
    return immutable poses in original order and complete coverage revision set

reserve(plan):
    in one authority transaction compare source balance, owner, catalogue,
        all slot claims, coverage validity and intersecting spatial reservations
    reserve package funding exactly once, claim each entity, pin all footprints
    persist immutable map, request digest and intent before dispatch
    on conflict commit nothing, replan from current revision if still requested

before_grant(intent):
    check all N02A gates and exact current reservation projection
    reread affected field validity, live obstructions, control and native names
    validate every footprint, source, membership and role in same permitted turn
    incomplete -> defer within admission rules
    definitive change -> fail before invocation, invalidate plan
    if complete bounded check cannot fit one grant callback -> disable variant
```

For D118 construction use rounded centre plus up to eight rings. For radius R > 0 use n = min(8, ceil(R/20)), r = R × ring/n, k = clamp(ceil(2πr/35),8,24). Enumerate angles heading + 2πi/k for i in [0,k), round coordinates with floor(v+0.5). Keep the existing R+1 m rounding tolerance. R=0 gives only the centre. Preserve defaults 70 m spacing, 300 m search, heading zero and accepted ranges 20–200 m and 0–500 m. Reject if separation < max(spacing, radii sum + 4 m). Field cargo uses 140 m, 20 m and excludes distances <35 m from carrier origin. Upper bound 193 points per component, 6,176 component-point attempts for 32 members. Charge each subquery and neighbour comparison separately. Yield across ticks under N02A. No native loop over the whole search on a safe tick.

Use saved positions for restore. Never shift a player-moved asset back to its purchase area. Garrison and prop planners retain their own deterministic candidate generators and previously approved fallback points subject to the same clearance contract. An optional unbuilt compound cannot reserve away the garrison. A physically present prop still obstructs placement.

| Domain | Required checks retained from source |
|---|---|
| HQ | new placement within 2,000 m, terrain height change ≤3 m at four 12 m offsets, complete field data and footprint clearance |
| Remote | nearby fields within 4,000 m as minimum query, height change ≤2 m, extend coverage for intersecting footprints and long strips |
| Field service / purchases | live linked field, included support at 90–140 m, ordinary new purchases at 150–1,000 m |
| Field foundation | centre and eight offsets at ±55 m, all land, height within 2 m of centre, other living foundations at least 200 m away |
| All | surface code 1 initially, code 4 only for applicable restore profiles, never for foundation. Preserve 150 m strip margin and 100 m stand exclusion. Apply footprint and live occupancy checks in addition. |

Bind N02B.2 GeometryKey plus ValidityRevision and coverage to **every** intersecting field. An empty query needs proof of complete coverage. Missing taxiway or obstruction evidence cannot be presented as known clearance. Include pending aircraft, ground and static reservations in a common physical conflict query. Retain occupied footprint until an observed successor coverage revision can replace it atomically. Moving units use fresh native observation, never permanent ownership of their original coordinates. After grant, geometry changes cannot cancel an effect. Hold clearance-dependent settlement for review.

## 5. Physical evidence and observation

Reuse N02B.1 creation for groups. For statics perform the same allocation, namespace, collision, capability and evidence checks with the dedicated identity. Mark SPAWN_PENDING before the one approved addStaticObject boundary. Never inspect a returned handle. An exception, nil or conflicting observation after grant follows N02A. No rescue deletion or immediate retry. Every timer below uses model time from invocation, independent of wall-time shutdown.

| Watch | Earliest / deadline in seconds | Proof |
|---|---|---|
| Garrison, construction, included support, cargo group and restore | 10 / 30 | complete identity, accepted live condition and placement |
| Landed team | 10 / 40 | same proof, plus frozen delivery link, preserving enemy_counter.lua 58–65 |
| Prop and field | 10 / 30 proposed | exact static proof and any required field views |
| Whole group, prop or member retirement | first permitted subsequent callback / 20 | complete absence run plus role evidence |
| Repair | 2 / 20 proposed | exact surviving identity and verified condition change |

Run verification at 2 s target, clamped to the deadline. At the exact deadline evaluate one permitted due sample before timeout. Later evidence opens reconciliation only. Same-time callbacks never advance a run. No polling burst after pause. Existing N02A shutdown and watchdog rules take precedence.

```text
ground_registration(record, now):
    observation = observe_membership(record.binding, frozen_revision)
    if conflict, unexpected control or previously seen ID changed: UNCERTAIN
    if incomplete: retain valid provisional IDs, wait within watch
    require all simultaneous expected live members and no extra member
    for member in original binding order:
        require exact name, category, model, side, group and native IDs
        require valid life, ground contact, pose and required role fields
        require observed footprint inside reserved tolerance envelope
        require no unresolved event gap or incompatible movement
    register only with complete evidence and exact map digest
    apply_disposition once through N02B.1

observe_static(record):
    resolve exact expected name in static and airbase views
    distinguish API failure from verified missing
    reject changed IDs, unexpected kind, foreign alias or mismatched owner
    prop: require exact type, category, expected side, live state and pose
          require no unapproved airbase alias
    field: require exact living static and distinct linked HELIPAD airbase
           require expected side, pose, unique binding and exclusion of HQ
           require complete matching warehouse proof for this binding revision
    absent only if all required views give reliable absence
    partial or unreadable cannot settle
```

Tolerance is a required per-model catalogue entry with horizontal, vertical and angular errors, valid surface and allowed native orientation adjustment. Expand reserved geometry by those tolerances before accepting a plan. Compare squared horizontal displacement to the squared horizontal limit and shortest circular angular difference to the angular limit, inclusive. Unknown tolerance disables that model. Never widen it until an unexpected result passes. Once registered, legitimate Combined Arms movement revises observed pose without changing identity.

### Observation after registration

Active samples target 2 s, quiet 10 s, optional props 5 s. UI may display an older sample with age. Capture, service, spend and handoff require current observations specific to that use. Preserve last known pose with its timestamp when a new read fails. Reject backward sequence, nonfinite velocity, zero maximum life and inconsistent identity. A controlled unit may be observed but cannot be removed by this path. Missing proof of Combined Arms occupancy is UNKNOWN even when a player name lookup returns nil.

```text
on_observation(slot, sample):
    verify session, binding, epoch, sequence and membership revision
    if pending handoff: route evidence to that intent before any loss classifier
    if identity changed, read failed or event coverage broken:
        invalidate affected facts, request reconciliation, retain claim
    else if exact living member:
        save verified pose and orientation with condition revision
        h = clamp(floor(10000 * life / initialLife), 1, 10000)
        ledgerHealth = min(previousLedgerHealth, h) except verified repair
    else if exact terminal life or trusted matching death evidence:
        propose loss with original identity, time, cause and coverage
    else:
        flag missing, keep last verified health, do not credit or replay
    authority accepts a loss only after causal and membership checks
```

A matching terminal event needs a registered ID, uninterrupted relevant event coverage and no competing retirement, service or replacement explanation. If ambiguous, require independent corroboration or hold. Three missing garrison reads and ten seconds of missing field views are review triggers only. Missing during registration never becomes an accepted loss by timeout. A returning accepted-lost ID freezes the affected scope. Only authority increments membership revision. Preserve D71 health across rehost even if native damage cannot be reapplied. Expose a native/ledger mismatch and disable unsupported parity-dependent actions. Never charge for a repair that cannot show an actual supported transition.

Capture consumes a complete, current native zone sample for both sides with living, grounded and inside flags. Include eligible player-controlled ground units. Do not count decorative objects, planned groups, airborne cargo, stale proxies or unresolved teams. If an unresolved presence could affect the result, interrupt hold continuity. Reuse Fleet.territory.uncontested and hold. Ownership transfer must compare the same location revision used by every open construction, conversion and stock intent. No grant of supplies on native disappearance.

## 6. Funding, cargo and field handoff

Authority has one ledger. For a package price P and original size n, share(i) = floor(P/n) + [i ≤ P mod n] for one-based i. Recovery proposal = floor(share × health / 20000). Repair proposal = ceil(share × (10000 − health) / 20000). Use checked integers and pin both quote and condition revisions. Included support has no salvage entitlement. Never sum re-expanded versions. Rounding remains per component.

| Origin | Hold before grant | On complete verified registration | On ambiguity |
|---|---|---|---|
| HQ or field purchase | reserve P against exact location | debit P once and publish all component records together | retain non-spendable hold, no final charge or refund |
| Already-paid transported package | pin original cargo receipt and carrier binding | transfer spend attribution to package once | neither free cargo nor a second debit |
| Paid landed team | consume issue token once at authorised dispatch, preserve prior purchase | link deployment, permit presence observation | no second issue, no assumed physical presence |
| Restore or streaming | existing package and loss map | bind survivors without buying again | no duplicate representation |
| Included support | field plus immutable child slots | bind each eligible child once | no replacement of a lost child |
| Decorative | physical claim only | record session slot | isolate affected footprint, no ledger change |

A proven pre-grant failure releases only new operation reservations. A complete verified placement failure with proven no effect costs zero. A partial physical effect stays held until reconciled. A new native action always needs a fresh request and approval under the shared rules. No implicit compensation.

```text
unload(cargo, destination):
    transaction: pin carrier generation, cargo, proposed slots and clear plan
    persist MASS_PENDING before separately authorised native mass change
    if mass non-effect proven: keep original cargo, release new plan
    if mass unknown: hold carrier cargo scope, stop
    persist MASS_CLEARED with immutable evidence
    revalidate location, carrier, plan, guard and owner
    if any change: enter UNPLACED_HELD, do not infer cargo is aboard
    submit one group creation against original paid receipt
    if complete registration:
        transaction: consume cargo, link package, transfer attribution, close intent
    if no effect proven: UNPLACED_HELD
    if ambiguous: hold cargo and representation together

resume_unload(intent):
    inspect durable phase and original receipts before any new command
    if submitted or uncertain: reconcile original effect, never replay it
    if MASS_CLEARED and proven never dispatched: revalidate all dependencies
    if UNPLACED_HELD and no physical representation proven:
        allow separately authorised mass restoration only to exact eligible carrier
        return cargo to available state only after verified restoration
    if carrier gone, wrong owner or unsupported proof: retain unresolved disposition
```

A successful setter return alone cannot prove cargo mass. N02 player/cargo capability must establish readback or an independently validated equivalent. A second press, concurrent unload, disconnect or worker restart cannot free the locked cargo. Two effects require two grants and independent evidence.

### Helicopter field

For field cargo construction, freeze unique eligible receipt IDs and remaining values in deterministic order. Preserve the current selected total range 250–2,250 and construction cost 250. Require source availability, proximity and unchanged carrier/drop revisions. For an ordinary foundation reserve the 250 purchase directly. Do not also debit the field receipt pool. Registration requires the exact field link and a complete warehouse inspection tied to the same generation. Reject inherited aircraft or weapon counts, unsupported unlimited categories, incomplete resource map or nonzero tracked expendables. Never clear an unknown warehouse to force success. If static exists and airbase is missing, or warehouse proof is unavailable, withhold service, stock and child creation. No fallback destroy of an airbase by name.

Atomically commit field, consumed receipt links and local remainder (total − 250, at most 2,000) after proof. On restore use the saved balance and proofs for the intended restore phase. Require clean foundation evidence before separately authorised stock projection. No replay of construction cost. Helicopter-only, native dynamic spawn and hot-start flags off for this foundation, no free aircraft or implied usable slots. Service readiness, pad occupancy and per-location stock are separate downstream checks. Field loss invalidates dependent availability immediately. Reconcile child and cargo claims individually. Do not remove occupants or support merely because the parent is missing.

## 7. Retirement, service and decoration

```text
request_handoff(binding, purpose):
    freeze current survivor map, location, condition, claims and eligibility
    require exact live set, historical losses absent, no unresolved members
    require no player occupancy, movement, carried cargo or dependent work
    require role-specific stationary proof and uninterrupted control coverage
    reserve one verifier and intent, reread everything at final grant
    issue one approved removal for this scope
    observe every original name and relevant alias at each due sample
    apply N02B.1 absence run: at least 3 distinct samples spanning >=4 s
        with each gap <=3 s, reset on partial, stale coverage or presence
    only after role proof and verified absence commit matching disposition
```

Whole-group streaming returns to dormant state preserving survivor conditions. No refund. Recovery requires frozen quote, exact component entitlement and causal proof of requested removal. Competing death or capture holds settlement. A batch is a list of independent child decisions with a durable cursor and per-child outcome. Restart resumes unsettled children. Never replay completed ones.

**Member-only exception.** Freeze the entire group against mutation while one component is being recovered. Require at least two survivors before grant. At each due sample require target absent, same group ID and every other expected survivor present with unchanged identity, known control and no extra member. Historical losses and retired members must remain absent. Feed only this composite predicate into a dedicated member watch using the shared timing rule. Never pass a partial group to whole-group absence verification. On success retain group registration, mark the member RECOVERED, commit its one refund, release only that claim and advance membership revision. The original definitions and IDs remain. Use N02B.1 revision 5 commit_member_handoff. Its four masks separate lost, retired, unresolved and live members. Until native and transaction proof passes reject member recovery without falling back to deleting the group.

**Service eligibility.** Preserve the current rebuild checks for both recovery and repair. Exclude foundations and included support. Require an eligible living Blue component within 2,000 m of the bound service HQ, marker distance ≤100 m for a marker request, squared speed ≤1 m²/s², clear player control, and exact condition revision. Reject zero-value salvage. Apply tighter role-specific stationary criteria where required. Relocation must invalidate the old HQ proof.

**Repair.** Validate damaged living identity, unchanged quote, supported same-object setter, no takeover and sufficient funding. Reserve cost and issue once. Require exact original ID, valid maximum, verified increase to full and no intervening contradictory condition event. Commit condition and debit together. Unknown result holds only the affected scopes. No replacement spawn, automatic repeat or arbitrary mission string. Native setter and multiplayer control proof remain open.

**Decoration.** Preserve twelve active layouts, up to seven props each, 30 km inclusive activation and strictly beyond 50 km for 90 continuous model seconds before retirement. At exactly 50 km reset the timer. Missing player coverage interrupts continuity. On campaign pause freeze policy timers. Tie-break equal distance by stable site then slot ID. Count pending and held physical layouts until settled. Each prop is one optional mutation. Retire through the shared absence rule with exact static views. Confirmed destruction suppresses recreation for this session. Confirmed unload permits a new serial on return. A returning player cancels only uninvoked retirement. After grant finish reconciliation first. Never gate HQ admission, economic ownership or garrison eligibility on optional artwork.

## 8. Restart and host protection

Every tick spends the existing scheduler budget. Charge placement probes, covered fields, native enumerations, event rows and verifier steps. Pre-reserve capacity for evidence before mutations. No additional arena, unbounded queue, synchronous journal wait in a native callback or strategic unit cap. Throttle decorative proposals first. If required identity coverage does not fit, preserve held scopes and stop new admission there.

- **Cold restore** uses RESTORE_ONLY with a verified permit. Load package versions and final dispositions first, then foundation dependencies and survivor maps. Never hydrate native IDs from old sessions. Unresolved previous effects require authority resolution. Publish HQ readiness under D123. A distant held object cannot masquerade as a local stock failure.
- **Worker replacement** keeps the session, claims, serials, evidence cursor, pending watches and prop tombstones. Freeze grants during link turnover. Reconcile outstanding executions before accepting successors. Missing cursor evidence means hold, never a full respawn.
- **Battery or unknown power** revokes new work on observed revocation or lease expiry. A granted effect may finish. Allow only permitted bounded essential readback, checkpoint and close. No mass rollback, cleanup destruction, optional scans or restore during drain. Persist any unresolved scope without waiting for model-time deadlines. Returning AC requires explicit restart and preflight.
- **Commander** projects one state per intent with role, original slot, requested/verified count, age, reason, held amount, settlement and next admissible action. Show missing separately from destroyed, registered separately from service-ready and unavailable separately from zero. Friends retain read-only access. Avoid exposing hidden faction data through failure details.

## 9. Reference fixtures

These are proposed contract tests. Each row assumes unrelated prerequisites pass. For every rejection assert zero new native effects. For every ambiguous post-grant case assert no retry, preserved claims and no speculative settlement.

| ID | Input | Required result |
|---|---|---|
| GS01 | Repeated confirm of same draft | return original intent and one reservation |
| GS02 | Expired draft after preview | no placement grant |
| GS03 | Two orders spend final supplies | only first committed reservation wins |
| GS04 | Same footprint held by aircraft | defer or replan without overlap |
| GS05 | Geometry invalidated with unchanged content | reject old validity revision |
| GS06 | Incomplete nearby airfield list | defer even if result list is empty |
| GS07 | Unknown surface | no accepted point |
| GS08 | Surface 4 on field restore | reject foundation |
| GS09 | R=0 and two overlapping members | one centre candidate, no partial purchase |
| GS10 | Two equal radii | original ordinal wins ordering tie |
| GS11 | Largest member originally last | plan first, emit last |
| GS12 | One component cannot fit | no group call, release uninvoked purchase |
| GS13 | Carrier origin distance 34.99 m | exclude cargo candidate |
| GS14 | Fresh obstruction after plan | prevent invocation |
| GS15 | Coverage change after invocation | hold affected settlement |
| GS16 | Support at 90 or 140 m | passes distance check only |
| GS17 | New field purchase at 149 m | reject |
| GS18 | Field corner exceeds height limit | no grant |
| GS19 | Native name collision with old prop | burn serial, never overwrite |
| GS20 | Unknown role or control profile | reject before grant |
| GS21 | 33 members in single request | defer unsupported variant, no split |
| GS22 | Signed coordinate overflow | reject before conversion |
| GS23 | One missing unit on first callback | no cleanup or debit |
| GS24 | Complete observation at 9.999 s | no registration yet |
| GS25 | Exact group at 10 s with valid role proof | registration eligible |
| GS26 | Partial at 28 s, complete at 30 s | evaluate deadline sample |
| GS27 | First complete at 30.001 s for construction | reconciliation only |
| GS28 | Landed team at 38 s | within role deadline |
| GS29 | Extra member in native enumeration | conflict, retain claims |
| GS30 | Exact name with changed ID | freeze affected scope |
| GS31 | Player takeover before retirement | no grant |
| GS32 | Occupancy API unsupported | disable unsafe removal |
| GS33 | Three missing observations | review, no inferred casualty |
| GS34 | Matching death and later missing | one accepted loss at most |
| GS35 | Retired member returns | mismatch even with original ID |
| GS36 | Duplicate recovery receipt | same decision, no new credit |
| GS37 | Target gone with one sibling unreadable | reset member watch |
| GS38 | Target gone and group ID changed | hold entire scope |
| GS39 | Member removal leaves no survivor | require whole-group path before grant |
| GS40 | Membership revision raced recovery | no debit or credit, reconcile |
| GS41 | Death event competes with salvage | hold both claims to disposition |
| GS42 | Mask bit outside original ordinal set | reject revision |
| GS43 | Live and retired masks overlap | reject revision |
| GS44 | Older snapshot reports full health | retain lower verified health |
| GS45 | Moving player asset saved away from HQ | restore exact verified pose or hold |
| GS46 | Legacy package after catalogue expansion | no added children |
| GS47 | Zero survivors on restore | no native call |
| GS48 | Repeated restore after lost acknowledgement | reconcile original execution |
| GS49 | Repair return success, life unchanged | no charge, unresolved effect |
| GS50 | Health full before grant | reject repair |
| GS51 | Included support refund request | reject |
| GS52 | No verified cargo mass capability | disable unload route |
| GS53 | Mass cleared then worker lost | inspect original phase before creation |
| GS54 | Mass unknown and player disconnects | retain cargo hold |
| GS55 | Placement fails before grant after mass clear | unplaced hold, distinct restoration proof |
| GS56 | Two concurrent field orders share receipt | at most one consumes it |
| GS57 | Selected total 249 or 2251 | reject |
| GS58 | Selected total 250 or 2250 | local remainder 0 or 2000 after registration |
| GS59 | Field and HQ resolve to same airbase | identity conflict |
| GS60 | Static visible but airbase missing | hold without cleanup |
| GS61 | Warehouse category missing or unlimited | no activation or stock clear |
| GS62 | Field restored twice | one saved balance and child set |
| GS63 | Field lost with occupied pad | service unavailable, no occupant destruction |
| GS64 | Decorative object not registered | HQ and unrelated garrison unaffected |
| GS65 | Prop at 30 km | eligible to request activation |
| GS66 | Prop at 50 km for 100 s | retirement timer reset |
| GS67 | Player coverage gap after 89 s | restart continuous interval |
| GS68 | Prop destroyed then worker replaced | retain session tombstone |
| GS69 | Prop unloaded then player returns | new serial after verified handoff |
| GS70 | Prop destroy call throws | no automatic retry |
| GS71 | Same callback repeated three times | one absence sample |
| GS72 | Absence times 0,2,4 s relative to first sample | meets timing only |
| GS73 | Absence times 0,2,5.1 s | restart at 5.1 |
| GS74 | Coverage gap in absence run | reset even if timestamps fit |
| GS75 | Native pause past wall watchdog | no model-time success invented |
| GS76 | Battery before grant | deny mutation |
| GS77 | Battery after grant | preserve effect evidence, no new cleanup |
| GS78 | AC restored during drain | no automatic relaunch |
| GS79 | Ownership flips before service commit | hold affected disposition |
| GS80 | Unresolved presence in capture zone | break continuous hold |
| GS81 | Old link sends prior ACK | retain current fence |
| GS82 | Held decorative claim at layout limit | count pending physical footprint |
| GS83 | No verifier capacity | defer before grant |
| GS84 | Stale Commander view | show age, disallow mutation from stale revision |

## 10. Worked traces for review

1. **Survivor restore.** P=101 over four slots gives [26,25,25,25]. Original slots 1 and 3 are lost and recovered respectively. On a new representation native ordinals 1 and 2 point to slots 2 and 4. Recovering native 2 at health 8000 proposes floor(25×8000/20000)=10. After the member watch the live mask is 01 and retired mask 10 in binary for this representation. Duplicate settlement returns the original decision. Future restore has only slot 2.
2. **Partial construction.** P=80 against 120 free. Reservation leaves 40 spendable, 80 held. Seven of eight appear at 10 s. If all eight verify at 30 s the debit is 80 once. If seven remain, show 40 spendable, 80 held, zero posted purchase. Later exact evidence goes to reconciliation without changing the terminal receipt.
3. **Field build interruption.** Two eligible receipts of 150 and 200 lock 350. Static appears at 10 s and airbase at 12 s. If warehouse coverage is absent at 30 s the field remains unusable. Later verified clean evidence can settle once to 100 local and 250 spent. A restart between commit and ACK cannot repeat either amount.
4. **Lost worker during unload.** Mass clearance is durable, group request dispatched, no receipt delivered. The replacement reconnects to the existing execution. Exact group evidence allows linking to the already paid receipt. Missing evidence holds both claims. No second spawn or second mass change.
5. **Failed handoff.** Target absent at +2 and +4. A sibling disappears at +6. The composite sample fails, even though the target alone has been missing four seconds. Preserve the sibling history and withhold salvage.
6. **Decoration race.** A prop reaches 90 s beyond 50 km. A player returns after removal grant. Do not allocate a successor until physical absence and its disposition are durable. A competing destruction event requires cause review.
7. **Volume and time.** A paused model at +12 s cannot complete a +20 s verifier by wall clock. If power becomes unknown, checkpoint unresolved work and allow the independent stop path to finish without requiring a model tick.
8. **Capture race.** A location changes hands between successful native construction and authority settlement. Registration remains physical evidence. The old owner’s funding revision fails. Hold the package and source balance until one authorised transfer decision resolves the conflict.

## 11. Offline checks and implementation gates

At 593a0923 an independent arithmetic enumeration reproduced the blue/both native and component package expansion in ground06.py, including versioned builds, farp_field and farp_support. Across 51 source recipes this produced 33 package variants, 96 component entries and maximum width 10. This excludes separate garrison profiles. All 1,984 survivor subsets round-tripped through the ordered ordinal mapping. All 8,282 possible single-target transitions from multi-survivor subsets retained disjoint live, lost and retired masks with full coverage. In that enumeration initial non-survivors were classified lost. It did not simulate concurrency, prior retirements or unresolved members.

For each variant the integer component shares summed to the package price. For 96 entries × 10,001 health values both proposed costs stayed within their respective shares. Enumerating integer radii 0–500 gave at most 180 candidate points with the present generator. Keep the conservative 193 bound. These are arithmetic and source checks only. The 84 fixtures and eight traces above have not been run against an adapter or DCS.

| Gate | Required evidence before enabling |
|---|---|
| Prepared runtime | inventory every generated creation, static alias, removal, service, cargo and restore caller, including generated fallback branches. Zero bypasses, unique patch anchors and syntax pass. |
| Native identity | per supported build and model, compare exact names, IDs, aliases, control, pose tolerances, missing-object semantics and event ordering. Disable unsupported rows individually. |
| Native mutation | force delayed and partial registration, occupied handoff, reentrant events, service failures and power loss. At most one invocation per execution and zero unauthorised deletions. |
| N02 warehouse and player contracts | clean field evidence and stock projection, exact carrier and control identity, cargo mass proof and readiness. No service inferred from foundation registration. |
| N03 and N05 | encode maximum layouts and pinned proof references inside the existing arena, replay interrupted transactions and stale ACKs. Zero duplicate spend, salvage, representation or cargo issuance. |
| N04, N06–N08 | measured startup dependencies, complete geometry coverage, streaming and typed Commander permissions. Preserve local readiness and restore restrictions. |
| N10 | instrument worst-case callback duration, queue age, denial counts, missed verifier deadlines, memory and guard stop time against N02A/H budgets on the target host. No unattended laptop run before safety validation. |

Local structure, behaviour, contracts, adverse cases and readiness criteria are specified. This closes the paper review only. Reopen if a later contract cannot supply a required proof. Next is the native warehouse family, beginning with field inventory completeness, native unlimited semantics, interrupted projection and readback. No production implementation or playable build is authorised by this document.
