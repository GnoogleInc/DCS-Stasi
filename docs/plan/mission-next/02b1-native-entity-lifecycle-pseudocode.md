# N02B.1 — Shared native entity lifecycle (pseudocode revision 2)

15 December 2026. Design only, initial baseline main 9e363474; revision 2 baseline 1bbd7c3e. Sections 12–20 refine and take precedence over initial draft sections 2–9. First section of N02B. Do not move to aircraft-specific management until this common identity, creation, observation and retirement contract has been refined. N02A revision 6 and integrated AC-only host protection revision 4 remain authoritative. Level 4 only: no private engine access, native pilot replacement or engine modification. Physical outcomes remain DCS-owned; external authority owns durable inventory and campaign policy. No new production code or playable release.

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
| ENTITY.RESOLVE | mission / normal (requested observation); separate verifier-only operation below | Group.getByName, Unit.getByName and identity getters | representation + expected members | typed presence and identity snapshot |
| ENTITY.SAMPLE | mission / optional routine telemetry only | existing point/velocity/existence/player getters | read-only exact binding | copied observation; per-field validity |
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

Use SI metres, metres/second and radians with explicit axes. DCS Vec3 uses native map-local x/z horizontal coordinates and y vertical altitude; native route point x/y use horizontal x/z. Do not equate map axes with true geographic bearings without theatre-specific proof. Do not confuse route y with altitude. Coordinate conversion only in native adapter. Heading/course convention per airfield/aircraft operation proof; no assumed cross-API sign. Finite doubles only; altitude reference explicit BARO/RADIO where supported. Observation per-field states valid/missing/invalid/stale, never substitute zero. Time in model microseconds per N02A; host watchdog monotonic separately.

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

Aircraft current baseline earliest 10 model s, deadline 40 model s. Ground-specific schedule not selected yet: inspect existing garrison observation/retry before P3. Proposed common poll interval 2 advancing model s for aircraft, measure and retain role-specific exceptions in section 17; no wall-clock catch-up. No evidence of non-effect merely from absence at deadline, API nil, or native exception. Ambiguous result remains original terminal UNCERTAIN in N02A; later observation is separate reconciliation, never revises receipt or invokes again. Formation partial registration remains held; do not delete visible members or credit invisible ones just to unblock.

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

Retirement is explicit physical representation handoff or approved lifecycle removal, never an implied refund or loss. Role-specific eligibility is supplied by verified manager contract. Common default denies airborne aircraft and player-occupied groups; non-ground civilian cleanup is an existing role-specific exception to be catalogued separately, not a general capability. Active airborne campaign aircraft must remain native. No blanket group deletion for a member that has landed.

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

P1 structure and P2 behavioural draft complete for shared native entity lifecycle. P3 exact logical shapes, initial size profile, namespace and role-specific scheduling drafted in sections 12–20; role payload contracts and native proof remain open. P4 audit of partial groups, pre-invocation vs post-invocation classification, name/ID reuse, event ordering and authority handoff required. P5 consolidate and verify against actual assembled source and caller register before advancing to aircraft/airfield-specific management. Source searches returned no hits; direct reads above are real but full prepared-runtime verification and full caller coverage remain open. No native test, no compiled code, no playable release. The proposed timing/name/size ceilings are design choices awaiting measurement; no new gameplay rule or cap. N02A/N05 contracts may need explicit amendment when concrete per-operation evidence is defined.


---

## 12. Revision 2 audit and invariants

Re-read N02A revision 6, AGENTS.md, LEARNED.md and exact source ranges:
- foundation.lua:813–925: ground garrison uses 10 model s settling, checks unknown IDs after 30 s, three missing polls for loss of previously identified unit; old retirement checks group absence with 20 s timeout. Three polls alone do not prove continuous coverage.
- enemy_flights.lua:320–375,420–455: native registration uses 10/40 s and additional caller-specific readiness/readback. Existing accepted-call plus repeated absence fallback and direct cleanup require separate effect proof; do not promote absence alone into safe retry. Preserve role-specific verification as required fields, not part of generic identity.
- player_recovery.lua:55–110: retirement 20 s deadline, parked dwell 10 s, current code checks reconnected player and original native identity. Replacement registration remains separate from original checkout transfer.
- civilian_traffic.lua:105–156: routine scan 10 s, role-specific retirement can be non-ground, delayed registration and independent readback. A 2 s common sampling profile cannot silently replace role policy.
- world04.py:189–199: actual host assembly order includes territory, warehouse, ground, enemy, civilian, recovery, player menus and scenery patches before shared manager injections. Complete generated-runtime caller inventory not yet executed (connector search returned no matches; no local prepared runtime was built). Earlier direct-source audit remains useful, not exhaustive.

Invariants:
I-E01: a persistent entity has at most one unresolved/live representation claim across RESERVED, SPAWN_PENDING, REGISTERED, RETIRE_PENDING and UNCERTAIN.
I-E02: native registration is not inventory credit, role readiness or proof of native task completion.
I-E03: no native handle escapes a permitted synchronous callback; no raw handle read from fresh addGroup return.
I-E04: missing/invalid observation, identity mismatch, and confirmed absence are distinct.
I-E05: original membership, verified registration identity and subsequently accepted casualty/survivor membership are separate immutable revisions.
I-E06: no group retirement with unknown occupancy, unknown surviving member, unresolved loss, or mismatched identity.
I-E07: only a complete fresh native observation may satisfy a retirement precondition; cached observations are diagnostic.
I-E08: every terminal receipt refers to exact original request and binding; later reconciliation is separate, never a repeated mutation.
I-E09: no safety-policy-driven unit removal; battery stop preserves evidence and uses process supervisor.
I-E10: group add/remove through sole N02A grant; no per-role bypass, no arbitrary Lua or general remote command.

## 13. Exact logical identity and namespace

Use N02A SessionKey, RequestKey, Id128, NonzeroCounter, ModelUs and Digest256. IDs are opaque nonzero 128-bit values unless expressly a native numeric ID. Native numeric IDs candidate unsigned 64-bit, actual Lua numeric precision checked at interface: accept only exactly represented finite integers in supported native range; no cast/rounding of invalid numbers. Native zero is not assumed invalid absent API proof. Unknown is explicit tagged optional, not magic zero.

TYPE EntityKey = (CampaignId, PersistentEntityId)
TYPE RepresentationKey = (SessionKey, RepresentationId, IdentityGeneration)
TYPE MemberKey = (RepresentationKey, MemberOrdinal: U16)
TYPE NativeName = length-prefixed UTF-8 bytes; generated names restricted to ASCII
TYPE NativeId = (SessionKey, NativeKind, ExactNativeInteger)
TYPE NamespaceGrant = (SessionKey, NamespaceToken: Id128, FirstSerial, LastSerial, AuthorityRevision)
TYPE NameReservation = (RepresentationKey, GroupSerial, GroupName, MemberOrdinals, NameDigest, ReservationId)
TYPE MemberDefinition = (Ordinal, PersistentEntityId?, ModelCatalogId, ExpectedSide, NativeUnitName)
TYPE MembershipRevision = (Revision, OriginalDefinitionsDigest, AcceptedLiveSet, AcceptedLossSet, UnresolvedSet)
TYPE RegisteredIdentity = (RepresentationKey, GroupName, GroupId, OriginalDefinitionsDigest, MemberNativeIds, RegistrationEvidence)
TYPE RepresentationClaim = (EntityKey, RepresentationKey, ClaimVersion, Role, State, OriginRequestKey)
TYPE ClaimState = RESERVED | PHYSICAL_PENDING | PHYSICAL_REGISTERED | HANDOFF_PENDING | ABSENT_AWAITING_SETTLEMENT | HELD | RELEASED

Authority allocates representation IDs and monotonically increasing identity generation per persistent entity or group binding; namespace group serial is a separate checked per-session nonzero U64. Every serial allocated once durably, never returned to free list even if creation rejected. Candidate generated group name: STG- + uppercase hex of 128-bit namespace token (32 chars) + "-" + fixed 16 hex digits serial = 53 ASCII bytes. Member name: group name + "-U" + fixed 4 hex digits ordinal = 59 bytes. Ordinal starts 1; never reused inside group. Names provisional pending supported native length/character tests. Mission-local template/player/third-party names are not renamed automatically. No guessing a campaign entity from parsed name, callsign, tail number, native ID or matching location. Native name case sensitivity and collision behavior require live proof. Reserve against actual namespace and exact native lookup; any collision holds affected representation and burns serial; never overwrite. No unconditional namespace uniqueness guarantee from random token alone.

FUNCTION allocate_representation(asset_set, role, group_definition):
    transaction in sole authority (N05):
        require distinct eligible persistent members and no unresolved live claim
        require role authorization and current campaign/session
        allocate representation key, serial, name reservation and immutable original definitions
        reserve every asset/placement resource required by role
        record exact RequestKey, definition digest and claims RESERVED
        commit all or none
    publish immutable descriptor through current authority only

For role without inventory assets (civilian/test), maintain distinct representation registry and role authorization; never issue persistent inventory entitlement. An existing player slot is separate adoption contract, not creation via ordinary group descriptor. Retiring a representation releases no claim until N05 applies verified settlement. If registration result uncertain, keep reservation and claim HELD. Verified pre-invocation rejection/cancellation can release appropriate reservation under N05 but cannot resurrect serial/name.

## 14. Immutable operation classes and exact request envelopes

All operations below use existing N02A envelope, current capability manifest and context; no caller-supplied work-class override. Operation IDs symbolic until N03 assigns wire values. Read operations use the same bounded context scheduler, not a bypass. Internal verify steps are linked to already-invoked records and are not independently callable arbitrary-read requests. Host-only telemetry never goes directly to ordinary players.

| ID | Immutable class / lifecycle | Input logical shape | Result/evidence |
|---|---|---|---|
| ENTITY.RESOLVE | NORMAL / READY | exact RepresentationKey + authority binding revision + bounded requested identity | complete/partial/unreadable copied identity |
| ENTITY.SAMPLE | OPTIONAL / READY | exact binding + registry FieldMask + subscription revision | bounded observation, validity and age |
| GROUP.CREATE_AIRCRAFT | NORMAL / READY | GroupCreateHeader + member definitions + aircraft variant payload | receipt + delayed registration evidence |
| GROUP.CREATE_GROUND | NORMAL / READY | GroupCreateHeader + member definitions + ground variant payload | receipt + delayed registration evidence |
| GROUP.RESTORE_AIRCRAFT | NORMAL / RESTORING | same bounded schema plus verified restore permit | identical shared create mechanic; no duplicate asset credit |
| GROUP.RESTORE_GROUND | NORMAL / RESTORING | same bounded schema plus verified restore permit | identical shared create mechanic |
| GROUP.REQUEST_RETIRE | NORMAL / READY | RetireHeader + expected registered identity + exact membership revision + role eligibility proof | receipt + verified physical absence evidence |
| INTERNAL.REGISTRATION_STEP | ESSENTIAL / permitted cleanup or active context | exact outstanding create ExecutionKey, verifier revision | readback only, no mutation |
| INTERNAL.RETIREMENT_STEP | ESSENTIAL / permitted cleanup or active context | exact outstanding retire ExecutionKey, verifier revision | readback only |
| INTERNAL.RECONCILE_ENTITY | ESSENTIAL / bounded held-scope reconciliation | authority-authorized exact unresolved request, identity, required evidence mask | immutable evidence only, no reexecution or inventory |
| INTERNAL.EVENT_CAPTURE | ESSENTIAL / valid producer context | native event from trusted owned handler | bounded critical event or explicit gap |

No external command may invoke INTERNAL.* outside its defined owned workflow. Essential reconciliation must reference existing held intent or lifecycle evidence, not a generic census. Registry default disabled until capability proof. Test variants must use distinct approved test purpose, isolated assets and no paid stock. Static/player/airfield mutations excluded.

TYPE GroupCreateHeader = (RepresentationKey, RoleContractId, RoleRevision,
    RequestKey, ReservationId, AuthorityRevision, NativeKind, NationCatalogId, Side,
    NamespaceGrantId, GroupSerial, OriginalDefinitionsDigest, MemberCount, DescriptorVariant)
TYPE RetireHeader = (RepresentationKey, RequestKey, ReservationId, AuthorityRevision,
    RegisteredIdentityDigest, MembershipRevision, EligibilityProofRef, RoleContractId)
TYPE ObservationRequest = (RepresentationKey, BindingRevision, FieldMask, SubscriptionRevision)
TYPE FieldMask = registry-defined bitset; unknown bits rejected

Authority proof is typed durable reservation/revision information validated against current authority projection, not a caller boolean. On missing/stale projection defer; explicit conflicting claim reject/hold. Variant payload schemas for aircraft/ground (native route, spawn properties and role readiness) remain N02B-specific dependencies; no arbitrary table accepted. Generic creation operation cannot claim production readiness before variant schemas and verifier defined.

## 15. Bounded logical encoding profile

N02A reserves 11,264 B request payload, 2,048 B inline evidence, 2,048 B receipt per admitted slot. No new memory added. Proposed v1 group envelope:
- 256 B maximum group header (including fixed IDs, lengths, group name serial derivation and reserved fields).
- up to 16 member-definition entries x 64 B = 1,024 B: ordinal, flags, optional persistent ID, generation/reference fields, model catalogue ID and bounded variant offsets; generated names reconstructed from namespace/serial/ordinal, not copied per record. Full model strings stored in verified session catalogue outside descriptor and checked on native lookup. Model ID collision/unknown -> reject. Exact catalogue lifetime/storage belongs to N02B/N03; no assumption of free or unbounded memory.
- up to 9,984 B variant payload (256+1,024+9,984=11,264). Per-variant size and counts still to be specified. Any maximum includes local descriptor representation, lengths and alignment; C++ layout and wire proof required.
- 128 B evidence header, up to 16 x 64 B compact per-member identity/evidence summary, 896 B reserved verifier extension = 2,048 B. Registration summary records original definition digest, exact group ID and observed member IDs, quality flags, model timestamp, sequence, event reference; exact per-member proof fields must fit before enabling. No merely hashed missing evidence.
- 256 B telemetry slot for one member observation, proposed 96 B identity/clock/validity header plus 160 B fields (position, velocity, orientation where supported, ground/occupancy flags, model ID, native IDs etc); no repeated full names or pointers. Dictionary reference must be current; otherwise unavailable.
- receipt references bounded evidence and terminal outcome; never embed arbitrary full native data. Large observations can use independently reserved N02A read-only bulk contract. Critical verifier evidence must be retained until durable disposition, not replaceable telemetry.

16 is a provisional single-operation encoding profile, NOT a new campaign group limit or justification for splitting formations. Inventory actual group sizes from full assembled runtime before acceptance; if any legitimate current group does not fit, expand/rework bounded schema or explicitly revise N02A arena budget, not change gameplay. No production cap or arbitrary unit deletion. If an operation does not fit profile, unavailable until a supported bounded profile exists. Neither numeric C++ sizes nor catalogue memory measured yet. Entity registry/subscriptions are authority-owned; native adapter keeps bounded active request state and explicitly reserved observation subscriptions, not a permanent unlimited mirror. Identity/claim mappings required for each native operation arrive through authenticated current projection and bounded descriptor, with version checked against authority; cache miss defers. For groups with longer-lived monitoring, N02B/N03 must budget dictionary, subscription and binding caches explicitly within N02A or revise budget; do not silently charge them to unused memory.

## 16. Partial membership, evidence and ownership transfer

TYPE MemberPresence = MATCH | ABSENT | MISMATCH | UNREADABLE | OCCUPIED
TYPE MemberLedgerState = EXPECTED_UNREGISTERED | REGISTERED | LOSS_PENDING | LOST_VERIFIED | SURVIVOR | RETIRE_PENDING
TYPE SnapshotQuality = COMPLETE | PARTIAL | INVALID
TYPE GroupObservation = (RepresentationKey, MembershipRevision, GroupPresence, GroupNativeId?,
    SampleSequence, ModelUs, CompleteEnumeratedSet, PerMemberPresence[], Quality, EvidenceRefs)

Presence reports physical facts only. Keep occupancy and identity as separate axes; OCCUPIED is not absence. Group-level status precedence: invalid/incomplete enumeration or required read failure -> UNREADABLE (preserve valid subfields); wrong group/member/model/coalition/native ID or unexpected member -> MISMATCH; occupied member -> PLAYER_OCCUPIED; missing expected live member -> PARTIAL; only group AND every expected member absent under complete successful checks -> ABSENT; otherwise exact complete match -> PRESENT_MATCH. An expected verified casualty is not required live but its reappearance is MISMATCH. For unknown group enumeration, do not claim every member absent even if individual lookups failed. No native handle escapes same callback; name/ID observations from different ticks cannot manufacture complete instantaneous membership.

FUNCTION observe_membership(binding, accepted_revision):
    require exact session, identity generation and membership revision
    query group and all expected names within bounded native call segment
    enumerate complete native membership, compare every observed identity
    return copied group/member facts with individual quality
    if cannot complete coherent observation within supported bounded segment:
        return PARTIAL/UNREADABLE; never grant group retirement from mixed snapshots

FUNCTION apply_membership_evidence(authority, observation):
    require exact registered identity, original definitions and current revision
    reject stale session/generation/sample sequence
    store evidence separately from policy outcome
    if member disappears after registration and no verified loss:
        mark LOSS_PENDING; hold its claim; do not remove from expected survivor checks
    if role-specific native casualty proof accepted under N05:
        record durable loss once, advance membership revision
        move member to verified loss set; retain original identity
    if contradictory reappearance or unexplained extra member:
        hold affected group and member claims, require reconcile
    publish new membership revision; no automatic create

A member never seen after spawn is EXPECTED_UNREGISTERED, not automatically a loss; a birth/death event before registration is evidence requiring exact attribution and role-specific reconciliation. Partial formation registration yields no group VERIFIED receipt until complete required identity/readiness proof, or a separately specified explicit partial settlement contract in N05; not defined in this revision. Native result stays UNCERTAIN when incomplete at deadline; no forced removal of visible members. If registered formation loses a member, remaining live members can continue native operation, but a group handoff requires current accepted survivor/loss revision and no unresolved member claims. Preserve original IDs across loss and rehost in history, not as live proof in new session.

FUNCTION commit_verified_handoff(receipt, original_claims):
    sole authority transaction (N05):
        require exact original RequestKey, execution identity, digest and terminal evidence
        require receipt not previously applied; duplicate returns prior disposition
        require every affected claim still bound to same representation/version
        require role-specific eligibility and physical absence proof
        record physical representation closed and final role disposition
        update inventory or availability only via existing role accounting contract
        release eligible claims/reservations once
        record receipt applied atomically with settlement
    never infer stock credit from disappearance alone

If claim version changed, native receipt remains valid historical evidence but settlement held for reconciliation; never overwrite a newer claim. Native registry close is separate from durable authority settlement. Player recovery requires explicit adoption/checkout transfer proof; no ordinary CREATE or RETIRE path can authorize concurrent player and AI representations. Existing owner requirement to recover disconnected aircraft remains; precise recovery policy deferred to player/aircraft subsection.

## 17. Timing, freshness and role-specific verification

All intervals below model seconds, convert checked to ModelUs. First check no earlier than specified settling time, deadline measured from invocation, not admission. Real watchdogs N02A independent. Proposed sampling intervals are scheduling targets, not guarantees; missing budget defers and can lead to UNCERTAIN at deadline rather than pretending continuous coverage.

| Role / operation | Existing source | Proposed local design baseline |
|---|---|---|
| Aircraft registration | 10 s earliest / 40 s deadline | retain; 2 s verification target except documented role review |
| Ground garrison registration | 10 s earliest / unknown IDs review after >30 s | 10 s earliest, 30 s deadline candidate; 2 s verification target; exact boundary tested in refinement |
| Shared aircraft retirement | 4 s observed absence, default 40 s timeout | 3 complete samples over >=4 s; target 2 s, max gap 3 s; 40 s deadline |
| Player recovery retirement | 20 s deadline, 10 s parked dwell | keep 20 s deadline and existing role dwell; same absence evidence profile |
| Ground retirement | immediate group absence, 20 s timeout | strengthen to complete member+group observations over >=4 s; 20 s deadline candidate |
| Civilian routine observation | 10 s scan | preserve routine 10 s; active retirement/registration verifier may use separate 2 s schedule if locally validated |
| Ramp proxy | shorter legacy settling/retirement window | exact role contract pending; do not assume common 40 s override |

Observation freshness is per field and use, not global entity freshness. Routine position/velocity cache can be older for UI only. Candidate active entity telemetry 2 model s, quiet/parked 10 model s, static geometry event/version-driven; final role cadence and budget measured later. No full per-frame scan. Unknown field or stale sample never used as clearance or retirement permission. Final identity, player occupancy and applicable eligibility re-read on native mutation grant, not from stale authority cache. If DCS API cannot provide required readback in a supported bounded native context, operation disabled. During pause no repeated model-time checks or catch-up burst; model deadline stops with model time. If same timestamp yields multiple callbacks, do not count as distinct absence samples. At deadline evaluate due fresh readback if permitted, then terminalize if proof still absent; if context inaccessible record UNCERTAIN through proper owner/authority, never retry.

FUNCTION schedule_verification(watch, now_model):
    if now_model < watch.next_due: defer
    if watch.last_sample_model == now_model: defer
    perform one bounded observation
    if sufficient proof: terminalize under operation contract
    else if now_model >= watch.deadline: UNCERTAIN
    else watch.next_due = min(watch.deadline, checked_add(now_model, interval))

FUNCTION observe_absence(watch, observation):
    if not COMPLETE ABSENT or wrong identity/revision:
        reset absence run; hold immediately on conflict
    else if first valid sample OR gap > max_gap:
        start run at sample.ModelUs; samples=1
    else if sample.ModelUs > last_sample:
        samples += 1
    else: do not advance
    if samples >=3 AND last_sample-first_sample >=4 s:
        verified physical absence
    deadline without complete proof -> UNCERTAIN

Only readback permitted under N02A safety/cleanup gate; no new work on battery. Existing live-native constraints are not proven by this paper policy. Civilian non-ground retirement and old spawn fallback require specific separate capability/role proofs; generic role default does not enable them.

## 18. Event ordering and reconciliation

TYPE EntityEventLink = (EventKey, RepresentationKey?, MemberOrdinal?, NativeIds?,
    OriginExecutionKey?, EventKind, NativeModelUs?, AttributionQuality)
TYPE AttributionQuality = EXACT | PROVISIONAL_RESERVED_NAME | UNMATCHED | CONFLICT

Event producer assigns sequence before capture (N02A); native model timestamps may repeat or arrive out of order. Cross-producer no total order. Event names can be provisional links only within current session, reserved namespace, exact origin intent. Native numeric IDs and original membership must corroborate before durable asset loss/registration claim. If event arrives synchronously during create/retire, capture bounded data and active invocation identity, never run nested mutation or settlement. An event referencing different generation or mismatched ID cannot settle current asset. On explicit event gap, hold affected lifecycle and reconcile with current complete observations; missing historic event may remain unresolved even with present state known. Authority journals event once by EventKey, and separately commits membership or settlement decision by immutable claim revision/receipt. Position coalescing cannot erase death/retirement evidence.

Example: early birth for member A, member B missing. Keep provisional event for A, register only after full proof; if B absent at deadline, hold formation. Later death event for A with exact ID can be reconciled separately; do not retrospectively change terminal UNCERTAIN create receipt. Example: retire invoked, synchronous death event received, then absence verified. Role policy uses retirement intent and native evidence to avoid treating handoff as casualty; a genuine contradictory loss while retirement pending remains review, not automatic refund. No event alone releases asset claim.

## 19. Additional reference fixtures (not executed)

| ID | Input | Expected |
|---|---|---|
| E35 | same asset appears twice in group definition | reject atomically; no claim or native invocation |
| E36 | authority allocation fails midway | no partial claim/descriptor commit |
| E37 | generated native name collision with template | hold/reject; burn serial; never overwrite |
| E38 | cancelled pre-invocation representation serial | not reused even after reservation release |
| E39 | name matches but model catalogue revision unknown | unavailable/defer; no identity proof |
| E40 | invalid native ID or precision loss | UNREADABLE, not rounded identity |
| E41 | stale authority binding projection | defer, no grant |
| E42 | caller labels routine census ESSENTIAL | class fixed by operation; reject bypass |
| E43 | INTERNAL verifier requested without outstanding/held record | reject |
| E44 | restore request with READY-only operation | deny; only approved restore variant |
| E45 | complete 16-member profile with max variant size | descriptor <=11,264 B by design arithmetic; actual layout proof pending |
| E46 | legitimate group exceeds provisional profile | schema/arena gate; no artificial formation splitting |
| E47 | unknown telemetry dictionary reference | field unavailable; no fabricated model/name |
| E48 | one registered member absent, no loss proof | LOSS_PENDING, claim held, retirement denied |
| E49 | loss accepted at membership revision 2 | original ID retained, verified loss set updated |
| E50 | verified lost member reappears | MISMATCH; no resurrection |
| E51 | complete group observed across unrelated model timestamps | cannot use mixed snapshot for retirement grant |
| E52 | group present with unexpected member | MISMATCH even if all expected present |
| E53 | query fails for one member while others absent | UNREADABLE, not complete absence |
| E54 | observation same model time repeated three times | counts as one absence sample |
| E55 | gap >3 s between absence samples | reset run |
| E56 | aircraft first verification at 10 s, complete match | registration evidence, not automatic role readiness |
| E57 | ground unknown IDs at proposed 30 s deadline | UNCERTAIN, no inferred casualty |
| E58 | final readback reaches deadline with proof | verified if exact permitted evidence, otherwise uncertain |
| E59 | civilian routine 10 s scan used as absence proof with 3 s max gap | insufficient; separate active verifier required |
| E60 | player reconnects between cached observation and final grant | fresh occupancy denies retirement |
| E61 | duplicate verified handoff receipt | same durable disposition; no double credit |
| E62 | claim version changed before settlement | held reconciliation; no overwrite |
| E63 | native representation absent but receipt unknown | no automatic stock release |
| E64 | early birth event matches reserved name only | provisional attribution, no asset credit |
| E65 | old-generation death event with same name | history only; no current loss |
| E66 | event gap during registration | affected scope held/reconciled; no assumed completeness |
| E67 | engine restarts with partial formation | same request, identity and held claims |
| E68 | guard revokes normal permission before restore/create | no native grant |
| E69 | aircraft stationary cache valid but current occupancy unreadable | retirement denied |
| E70 | receipt ACK/release before separate ledger settlement | no new representation until authority claim released |

## 20. Revision 2 status and next refinement

P3 logical identity, namespace, immutable operation classes, size profile, partial formation states, timing and authority handoff are now drafted. E01–E70 are specifications, not executed tests. P4 systematic fault/interleaving audit next: examine claim reservation versus cancellation, terminal UNCERTAIN versus late native events, atomic membership revision, missing catalogue/cache coverage, collision and retirement race. Verify the proposed size arithmetic and source-derived role timing; audit actual prepared-runtime call sites and group size ranges as far as tooling allows. N02B-specific aircraft/ground payload variants and capability proofs remain pending, as do N03 wire/layout and N05 transaction implementation. Name format, 16-member profile, sampling cadence and stronger ground absence verification are provisional engineering decisions, not owner gameplay changes. No production code, runtime build, or live tests.
