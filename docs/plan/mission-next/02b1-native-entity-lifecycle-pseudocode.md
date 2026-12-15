# N02B.1 — Shared native entity lifecycle (pseudocode revision 1)

15 December 2026. Design only, baseline main 9e363474. First section of N02B. Do not move to aircraft-specific management until this common identity, creation, observation and retirement contract has been refined. N02A revision 6 and integrated AC-only host protection revision 4 remain authoritative. Level 4 only: no private engine access, native pilot replacement or engine modification. Physical outcomes remain DCS-owned; external authority owns durable inventory and campaign policy. No new production code or playable release.

## 1. Source and migration audit

Read AGENTS.md, LEARNED.md, N02A, existing system map and aircraft-manager note. The prepared runtime is NOT identical to foundation.lua: rebuild/world04.py:189–197 applies module patches including aircraft_manager.py and ground_manager.py. Base Lua raw addGroup references must not be counted as active bypasses without inspecting assembly. Search connector returned no code-search matches, so this audit used direct file reads, not an exhaustive tree search or generated MIZ inspection.

| Source at baseline | Observed responsibility | Migration choice |
|---|---|---|
| rebuild/lua/aircraft_manager.lua:4–39 | validates group, category, unit names, coordinates; default callsign fields; addGroup once; no fresh handle read | retain shared creation boundary; explicit invocation/evidence phases |
| same:41–62 | lookup by names, model, coalition, group membership, player occupancy; delayed check 10s/deadline 40s | generalize identity result, not raw handles; preserve settling |
| same:63–97 | gone, single-unit retirement, ID check, stationary velocity check, 4s absence; 40s default timeout | preserve delayed confirmation; explicit observed ground state and evidence quality |
| same:98–175 | departure and field geometry | aircraft/airfield subsection later; no change now |
| rebuild/lua/ground_manager.lua:3–39 | ground addGroup and exact expected live-member verification | common group identity/creation; preserve per-unit stable loss slots |
| same:40–100 | terrain/field geometry and capture primitives | later terrain/territory contracts; no duplicate mechanics |
| rebuild/lua/airfield_resolver.lua:2–60 | resolve name/near geometry and verified coalition readback | airfield-specific contract later |
| rebuild/lua/foundation.lua:458–568 | ramp creation, retirement and display updates | migrate onto common lifecycle; preserve inventory ownership |
| same:569–617 (roster/reconcile area) | player serial binding | player-specific policy; never treat player object as removable proxy |
| same:813–921 (garrison spawn/observe/poll area) | native group creation and retirement | shared identity; ground policy remains distinct |
| same:1727,1978,2189,2277,2362,2462,2533,2626 | supplier and landing-test creation, cleanup and monitoring | review formation-wide handoff and test isolation before moving existing removal |
| rebuild/aircraft_manager.py | inserts manager and rewrites four base aircraft creation anchors, some ramp identity/retirement anchors; asserts no remaining direct pcall aircraft addGroup | use prepared runtime as reference; don't confuse source patch with complete lifecycle migration |
| rebuild/ground_manager.py | inserts shared ground and sensor primitives; rewrites garrison spawn, terrain and capture logic | retain one ground manager; audit other patch callers separately |
| rebuild/lua/enemy_flights.lua:253–349,441 | shared departure/creation/registration/retirement; an additional direct destroy path exists | audit that removal before migration; no assertion all removals are centralized |
| rebuild/lua/civilian_traffic.lua:121–142,214–215 | uses common lookup/watch/registration and retirement, including non-ground civilian cleanup | separate role authority; non-ground retirement not automatically available to every caller |
| rebuild/lua/player_recovery.lua:48–155 | stationary checks, removal of prior ground object, delayed replacement registration | retain player protection and receipt; no automatic duplicate replacement |
| rebuild/lua/site_scenery.lua:41,171,184 | terrain query and native static creation/destruction | later static-object contract; exclude from group-only operations |
| src/mission/campaign/fleet.lua:162–278 | legacy geometry/footprint, arrival-space reserve, parking and native proxy creation | reuse geometry/identity concepts; reject immediate post-addGroup reads and cleanup of uncertain new object |
| docs/aircraft-manager.md | seven documented prepared aircraft creation call sites; supplier/test formation handoff still role-specific | verify against full assembled runtime in later audit; no parallel active writer |

Observed design gaps: current aircraft lookup returns raw unit/group handles to callers and only checks numeric IDs at retirement; creation success is not registration. Ground verify expects all live units; partial birth or losses must be represented without guessing. Some existing paths directly destroy groups. Ground absence and mismatched identities are not equivalent. Legacy synchronous post-spawn readback contradicts learned asynchronous creation. The new adapter exposes copied values and receipts instead, not raw handles. Preserve all existing gameplay decisions and test-only role separation.

## 2. Identity and ownership model

TYPE PersistentEntityId = opaque authority-owned ID (campaign lifetime)
TYPE RepresentationId = opaque ID for one physical representation
TYPE IdentityGeneration = nonzero checked counter allocated by authority
TYPE NativeKind = AIRCRAFT_GROUP | GROUND_GROUP | STATIC_OBJECT | PLAYER_OBJECT | AIRFIELD
TYPE Purpose = CAMPAIGN_ASSET | RAMP_PROXY | SUPPLIER | CIVILIAN | TEST | EXISTING_PLAYER
TYPE ExpectedMember = (PersistentEntityId?, UnitName, ModelName, ExpectedCoalition, IdentityGeneration)
TYPE EntityBinding = (
    SessionKey, RepresentationId, IdentityGeneration, NativeKind, Purpose,
    GroupName?, ExpectedMembers, NativeGroupId?, NativeUnitIds,
    OriginRequestKey?, BindingState, LastObservation
)
TYPE BindingState = RESERVED | SPAWN_PENDING | REGISTERED | RETIRE_PENDING | ABSENCE_CONFIRMED | UNCERTAIN | CLOSED
TYPE Presence = PRESENT_MATCH | ABSENT | PARTIAL | MISMATCH | UNREADABLE | PLAYER_OCCUPIED
TYPE Observation = (SessionKey, RepresentationId, Generation, SampleSequence, ModelUs,
                    GroupPresence, MemberObservations, Completeness, EvidenceQuality)

Persistent ID identifies an inventory asset or tracked object; native identity identifies one representation in one session. They are not interchangeable. A parked visual proxy is not a second airframe. A group can represent several persistent members. Civilian/test groups have no campaign asset entitlement. Player-owned native object may be observed but not mutated by ordinary group retirement. All identity data immutable after registration except explicit verified reconciliation. Native names allocated before native call from reserved session namespace, never reused within session, case/format constraints discovered in N02B refinement. Native numerical IDs are evidence scoped to live session, never persisted as authority across rehost. No handle crosses Lua callback or transport boundary.

Authority owns mapping from persistent asset to representation, group member and reservation; native manager owns observed presence. Pending creation and uncertain deletion retain mapping and block duplicate representation for affected asset. Explicit existing player adoption uses separate player contract; a name matching a campaign record is not automatic adoption. Aircraft group member deletion is not group deletion; group operation must have complete expected membership set and no protected players.

## 3. Common operation catalogue — first draft

All operation identifiers below are proposed typed adapter contracts, not DCS API names. They inherit N02A request identity, class, lifecycle, grant and receipt machinery. One mutation call per approved invocation; readback separate. Default production availability UNAVAILABLE until exact build/context and effect proof. Existing code evidence is not live proof.

| Operation | Context / class | Native source candidate | Effect scope | Verification/result |
|---|---|---|---|---|
| ENTITY.RESOLVE | mission / essential for registered verification, normal for requested census | Group.getByName, Unit.getByName and identity getters | representation + expected members | typed presence and identity snapshot |
| ENTITY.SAMPLE | mission / essential if verifying, optional routine telemetry | existing point/velocity/existence/player getters | read-only exact binding | copied observation; per-field validity |
| GROUP.CREATE_AIRCRAFT | mission / normal | Fleet.aircraft.spawn -> coalition.addGroup | reserved group/name set, member IDs, authority-owned asset reservations | delayed registration, no fresh-handle reads |
| GROUP.CREATE_GROUND | mission / normal | Fleet.ground.spawn -> coalition.addGroup | group/name/member and placement reservations | delayed exact membership verification |
| GROUP.VERIFY_REGISTRATION | mission / essential existing invocation only | Fleet.aircraft.registration / Fleet.ground.verify | original invocation binding | complete match or uncertain |
| GROUP.REQUEST_RETIRE | mission / normal | Fleet.aircraft.retire or reviewed equivalent | complete group/member set | delayed continuous absence and original identity evidence |
| GROUP.VERIFY_RETIREMENT | mission / essential existing invocation only | Fleet.aircraft.retirement / gone | original invocation binding | verified absence; no duplicate native destroy |
| ENTITY.RECONCILE | mission / bounded essential readback only | exact lookup and original receipts | held scope | observations to authority, not automatic ledger changes |
| EVENT.CAPTURE | mission / essential | owned event handler | exact session/producer | copied event or explicit gap |
| STATIC.* / PLAYER.* / AIRFIELD.* | later contract | existing code candidates | not defined here | disabled until specified |

No generic arbitrary Lua payload, arbitrary controller task blob, caller-selected class, arbitrary removal by name, blanket destroy, or production test action. A bounded typed create descriptor is materialized into Lua only after validation. Normal observations are not automatically essential because a client labels them so; static registry separates verification/readback operations from routine telemetry. Restoration may use explicitly allowlisted create variants under RESTORE_ONLY and valid AC permission.

## 4. Value schema and storage contracts (provisional for P3 refinement)

Use SI metres, metres/second and radians with explicit axes. DCS Vec3 is x/northing, y/altitude, z/easting; native route point x/y use horizontal x/z. Do not confuse route y with altitude. Coordinate conversion only in native adapter. Heading/course convention per airfield/aircraft operation proof; no assumed cross-API sign. Finite doubles only; altitude reference explicit BARO/RADIO where supported. Observation per-field states valid/missing/invalid/stale, never substitute zero. Time in model microseconds per N02A; host watchdog monotonic separately.

TYPE GroupCreateDescriptor = (RepresentationId, Generation, Kind, Purpose, Nation,
                              ExpectedCoalition, GroupName, Members[], NativeDescriptorVariant,
                              ReservationProof, PlacementProof?, RoleContractId)
TYPE MemberObservation = (UnitName, NativeUnitId?, Model?, Coalition?,
                          GroupId?, InAir?, PlayerOccupied?, Point?, Velocity?,
                          SampleSequence, Validity)
TYPE RegistrationEvidence = (ExpectedMemberSetDigest, ObservedMemberSetDigest,
                             GroupId, UnitIds[], FirstVerifiedModelUs, EvidenceRefs)
TYPE RetirementEvidence = (OriginalIdentityDigest, RetireInvocationKey,
                           FirstCompleteAbsentModelUs, LastCompleteAbsentModelUs,
                           Samples, EvidenceRefs)

N02A local admitted slot 16,384 B, payload partition 11,264 B, latest receipt 2,048 B, inline evidence 2,048 B. Proposed maximum copied reference name 128 UTF-8 bytes (no embedded NUL; measure actual names first), model name 128 bytes, single compact member observation <=256 bytes including flags/identity/lengths; cannot silently truncate. Proposed group identity descriptor budget <=2,048 B, registration evidence compact digest plus exact membership evidence refs; larger complete evidence captured in reserved bounded chunks before grant. These are ceilings for a single operation encoding, not a gameplay group cap. Actual maximum member count and serialized payload/evidence must be inventoried from existing prepared runtime and N02B aircraft/ground schemas before enabling. If descriptor exceeds bounds, do not split a formation into different physical groups just to fit bridge memory; reserve a supported bounded operation or explicitly revise arena design. All actual C++ alignment and wire widths N03 validation gates. Registry refuses unspecified/unbounded descriptor.

## 5. Identity resolution

FUNCTION resolve_group(binding, purpose):
    require current session and permitted native context
    require stable reserved group/member names
    query group by name and expected members by name
    if any query throws / unsupported / incomplete coverage:
        return UNREADABLE
    if complete group and every expected member absent:
        return ABSENT
    if group absent and any expected member exists:
        return PARTIAL or MISMATCH with evidence
    if group exists:
        verify group name and registered group ID if already known
        enumerate complete current member set
        compare each observed unit name, model, coalition, group membership
        compare registered numeric unit ID if known
        if unexpected member / identity mismatch: return MISMATCH
        if any expected member occupied by player: return PLAYER_OCCUPIED
        if incomplete expected set: return PARTIAL
        if all expected identities match: return PRESENT_MATCH
    return UNREADABLE

Return copied observations only. Any native handle is local to this call and cannot escape. Complete membership required for creation verification and whole-group retirement. For established groups with verified casualties, maintain original expected set and separate surviving-member set; do not erase lost member ID or assume absence is a confirmed casualty. Survivor set changes only via authority-accepted evidence. Read observations may report partial status without granting removal or inventory changes. Unknown player occupancy is not permission.

## 6. Native creation flow

FUNCTION prepare_create(intent):
    require authority-owned durable intent and exact reservation
    validate role, expected coalition/nation mapping, descriptor variant
    validate stable names unique within current session and reserved identity generation
    validate each member model/category and finite position
    validate required placement/stand reservation evidence, not merely requested geometry
    resolve expected group/member presence
    if complete ABSENT and name namespace reservation current: ready
    else if any existing or conflicting object: reject or hold; never overwrite
    else defer UNREADABLE
    reserve evidence capacity and bounded registration record
    return validated native descriptor

FUNCTION native_create_once(record):
    called ONLY from N02A invoke_once after all independent gates
    mark binding SPAWN_PENDING and preserve creation intent before native call
    invoke shared Fleet.aircraft.spawn or Fleet.ground.spawn boundary once
    do not read returned group or unit handles
    copy only whether API returned / raised and call metadata
    initialise operation-specific registration watch
    if ambiguous return: hold as uncertain until permitted reconciliation;
        never infer failure or create another object
    if API returns without sufficient proof: VERIFYING
    no inventory credit and no active-count confirmation from API return

The existing Fleet.aircraft.spawn fills missing defaults and calls addGroup, but the new contract must distinguish validation that occurs before invocation from ambiguity after invocation boundary. N02A invoke_once is only mutation path: no additional direct addGroup here. Validation cannot modify caller-owned immutable payload; create bounded private copy for native defaults. Call outcome may be lost in native crash; authority retains reservation. Existing native group add/remove serialization per advancing mission epoch applies.

FUNCTION registration_step(binding, now_model):
    require original binding and due verification schedule
    if now_model before earliest check: defer
    evidence = resolve_group(binding, registration)
    if PRESENT_MATCH and complete membership:
        copy native numeric IDs and observation refs
        set REGISTERED
        return VERIFIED registration
    if MISMATCH or PLAYER_OCCUPIED:
        hold scope; return UNCERTAIN
    if deadline reached:
        hold scope; return UNCERTAIN
    schedule next bounded check
    return VERIFYING

Aircraft current baseline earliest 10 model s, deadline 40 model s. Ground-specific schedule not selected yet: inspect existing garrison observation/retry before P3. Proposed common poll interval 2 advancing model s for aircraft, measure and retain role-specific exceptions; no wall-clock catch-up. No evidence of non-effect merely from absence at deadline, API nil, or native exception. Ambiguous result remains original terminal UNCERTAIN in N02A; later observation is separate reconciliation, never revises receipt or invokes again. Formation partial registration remains held; do not delete visible members or credit invisible ones just to unblock.

## 7. Observation and entity events

FUNCTION sample_binding(binding, fields):
    require exact session, identity generation and registry-approved field set
    resolve copied presence first
    if PRESENT_MATCH or safe partial observation:
        copy requested scalar fields while handles valid
        attach per-field validity and sample clock
    else publish presence/error only
    publish via bounded observation lane
    never fabricate missing coordinates/velocity/player state

ON native_event(raw):
    copy event identity, native group/unit name and available numeric IDs,
        kind, source model time and immutable original generation
    link known pending invocation/retirement intent if safely identifiable
    enqueue critical event using N02A producer sequence and gap contract
    no native mutation, ledger write, or new task inside callback

Events may arrive during addGroup/destroy and before registration. Retain early event evidence keyed by session/reserved name and invocation context; reconcile with later verified IDs rather than discard. Unknown event identity stays unmatched, no guessed assignment. Event absence does not prove object absence. A stale position cannot resurrect a destroyed object. Do not present full host-native census as player intelligence; visibility projection remains authority-side. Poll subscriptions use due schedule and bounded jobs, not full every-frame enumeration.

## 8. Retirement flow

Retirement is explicit physical representation handoff or approved lifecycle removal, never an implied refund or loss. Role-specific eligibility is supplied by verified manager contract. Common default denies airborne and player-occupied groups; non-ground civilian cleanup is an existing role-specific exception to be catalogued separately, not a general capability. Active airborne campaign aircraft must remain native. No blanket group deletion for a member that has landed.

FUNCTION prepare_retire(intent):
    require exact original registered binding, current session and authority intent
    require complete group and surviving-member identity evidence
    require verified absence of player occupancy on all members
    require role-specific handoff eligibility for every surviving member
    require current stationary/ground proof when required
    if missing or contradictory evidence: hold; do not delete
    require authority has reserved handoff and original representation
    reserve retirement evidence, mark RETIRE_PENDING before native call
    return validated descriptor

FUNCTION native_retire_once(record):
    invoked ONLY by N02A invoke_once
    re-resolve original IDs and final eligibility immediately before grant
    mark original retirement intent before native call
    call approved group retirement boundary once
    capture result without claiming absence
    classify ambiguous outcome UNCERTAIN or schedule readback
    do not automatically release stand or inventory reservation

FUNCTION retirement_step(binding, now_model):
    evidence = complete exact group/member absence observation
    if ABSENT and observation coverage valid:
        if prior sample invalid OR gap exceeds approved poll gap:
            reset absent_since to now_model
        else continue observed absence interval
        if interval >= required duration:
            set ABSENCE_CONFIRMED
            return VERIFIED physical handoff evidence
    else:
        clear absent_since
        if MISMATCH or PLAYER_OCCUPIED: hold scope; return UNCERTAIN
    if deadline reached: hold scope; return UNCERTAIN
    defer next bounded verification

Current shared aircraft helper requires 4 model s of absence and default timeout 40 s; player recovery explicitly uses 20 s, ramp uses own shorter legacy settling. Proposed common rule requires at least 3 complete samples at 2 s interval (maximum gap 3 s; provisional); never treat long unobserved gap as continuous absence. Exact role override review in aircraft subsection. Numeric ID reuse or same name with mismatched identity => conflict, not absence. Destruction event during authorised retirement is evidence only; authority determines handoff or casualty from complete role evidence. A confirmed absent representation does not itself credit a new airframe, cargo or stock. N05 authority applies verified receipt once.

## 9. Failure, recovery and host safety

- Power/thermal/link gate denies new normal operations; existing verification/event capture bounded essential only where permitted. No asset destruction to save CPU or battery. On shutdown, preserve unresolved intent and original physical evidence; do not manufacture a clean save.
- Engine replacement does not recreate bindings, reset names, clear reservations or native groups. Adapter generation unchanged.
- Rehost creates fresh native identities; persistent asset mapping restored by authority and existing native startup gate. No old numeric IDs reused as proof.
- Scope conflict holds only affected reservation/group/members when known; unknown coverage may require global hold. Follow N02A held-scope projection and independent safety gate.
- Callback/arena exhaustion defers or reports evidence gap; no unbounded scan or unsafe deletion.
- Test groups are disposable and isolated from paid assets/player objects. Do not use normal retirement to delete a player aircraft, unrelated group or unverified identity.

## 10. Reference fixtures (design, not executed)

| ID | Input | Expected |
|---|---|---|
| E01 | group create API returns handle immediately | no handle read; VERIFYING |
| E02 | aircraft observed at 5 model s | no registration before settling rule |
| E03 | exact full membership at 10 s | verified registration, IDs captured |
| E04 | one of two expected members absent | PARTIAL, no full registration |
| E05 | matching names but wrong model | MISMATCH; no mutation |
| E06 | correct model/name but wrong coalition | MISMATCH |
| E07 | group numeric ID changed | MISMATCH |
| E08 | unit name belongs to different group | MISMATCH |
| E09 | player occupancy detected during registration | hold; no adoption |
| E10 | group absent but expected member present | PARTIAL/conflict; not ABSENT |
| E11 | API lookup throws | UNREADABLE, not ABSENT |
| E12 | registration deadline reached without match | UNCERTAIN, no automatic recreation/refund |
| E13 | early birth event before registration | retain original event; reconcile IDs later |
| E14 | duplicate create request | N02A receipt, <=1 invocation |
| E15 | unknown prior representation for same persistent asset | hold conflicting creation |
| E16 | one member landed, second airborne | no whole-group handoff |
| E17 | any member player-occupied or occupancy unknown | deny retirement |
| E18 | retire API returns successfully | no immediate inventory credit |
| E19 | absence samples at 0,2,4 model s, valid complete | physical retirement verified |
| E20 | absent sample at 0 then 10 s | restart interval; no continuous proof |
| E21 | one member reappears during absence interval | reset interval |
| E22 | same name/new numeric ID observed | conflict, not verified retirement |
| E23 | death event during retire invocation | associated evidence; no automatic casualty |
| E24 | native removal timeout | UNCERTAIN; no automatic repeat |
| E25 | active airborne campaign aircraft requested for generic cleanup | denied |
| E26 | stale old-session native ID | rejected, no native call |
| E27 | engine replacement while registration pending | existing watch unchanged |
| E28 | unplug before creation grant | no normal invocation |
| E29 | unplug after creation grant | in-flight result may finish; no subsequent grant |
| E30 | oversized descriptor / missing bounded verifier | disable or reject; no truncation |
| E31 | full telemetry queue | explicit incomplete coverage; critical receipts retained |
| E32 | test identity overlaps paid asset | reject; no mutation |
| E33 | ground group with verified historical loss | original IDs retained; separate survivor evidence |
| E34 | stale position after verified destruction | no resurrection |

## 11. Current gate and refinement plan

P1 structure and P2 behavioural draft complete for shared native entity lifecycle. P3 exact operation shapes, sizes, capability evidence, identity namespace and role-specific sampling/retirement policies incomplete. P4 audit of partial groups, pre-invocation vs post-invocation classification, name/ID reuse, event ordering and authority handoff required. P5 consolidate and verify against actual assembled source and caller register before advancing to aircraft/airfield-specific management. Source searches returned no hits; direct reads above are real but full prepared-runtime verification and full caller coverage remain open. No native test, no compiled code, no playable release. The proposed timing/name/size ceilings are design choices awaiting measurement; no new gameplay rule or cap. N02A/N05 contracts may need explicit amendment when concrete per-operation evidence is defined.
