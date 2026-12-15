# N02B.1 — Shared native entity lifecycle (revision 5, member disposition amendment)

15 December 2026. Design only. Original baseline main 72f08470. Revision 5 amends 593a0923 for ground recovery. This is the single local shared entity specification replacing revisions 1–3, retained in [Git history](https://github.com/GnoogleInc/DCS-Stasi/blob/72f0847075601a595b139155ca2b70d77cc9d43fbef11d1c232d9700219037fa/docs/plan/mission-next/02b1-native-entity-lifecycle-pseudocode.md). Level 4 only, [N02A](02a-native-foundation-pseudocode.md) and [host protection](02a-host-safety-pseudocode.md) apply. No production implementation approval.

## 1. Source evidence and migration boundary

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

Re-read N02A revision 6, AGENTS.md, LEARNED.md and exact source ranges:
- foundation.lua:813–925: ground garrison uses 10 model s settling, checks unknown IDs after 30 s, three missing polls for loss of previously identified unit; old retirement checks group absence with 20 s timeout. Three polls alone do not prove continuous coverage.
- enemy_flights.lua:320–375,420–455: native registration uses 10/40 s and additional caller-specific readiness/readback. Existing accepted-call plus repeated absence fallback and direct cleanup require separate effect proof; do not promote absence alone into safe retry. Preserve role-specific verification as required fields, not part of generic identity.
- player_recovery.lua:55–110: retirement 20 s deadline, parked dwell 10 s, current code checks reconnected player and original native identity. Replacement registration remains separate from original checkout transfer.
- civilian_traffic.lua:105–156: routine scan 10 s, role-specific retirement can be non-ground, delayed registration and independent readback. A 2 s common sampling profile cannot silently replace role policy.
- world04.py:189–199: actual host assembly order includes territory, warehouse, ground, enemy, civilian, recovery, player menus and scenery patches before shared manager injections. Complete generated-runtime caller inventory not yet executed (connector search returned no matches; no local prepared runtime was built). Earlier direct-source audit remains useful, not exhaustive.



Baseline main b1b54836. Re-read AGENTS.md, LEARNED.md, N02B.1 revision 2. Source inspection at the current main:
- foundation.lua:722–732 opening garrison arrays counted directly from Lua: airbase 24, outpost 14, oil 14, factory 18, SAM 16. The previous proposed 16-member profile fails at least two existing cases. territory06.py:132–134 derives stable loss slots from matching profiles.
- enemy_upgrades.lua:17–44 substitutes models by slot, retains count; active groups retain original identities until next ordinary load. A changed desired profile is not a changed live identity.
- foundation.lua:2120–2191 supplier batch formation builds members incrementally; six candidate offsets per member are not a proven global group-size limit. foundation.lua:2596–2625 formation retirement checks current IDs and readiness, then marks each before destroy. Preserve that intent ordering, but add exact expected survivor membership and current occupancy proof.
- enemy_flights.lua:509, enemy_delivery.lua:39, civilian_traffic.lua:208, player_recovery.lua:151, foundation.lua:487 and :2295: directly inspected single-member creation descriptors. Shared creator calls and role-specific cleanup still require assembled-runtime inventory.
- ground06.py:1–55 expands construction recipes into separate persistent component records; a package size is not automatically a native group size. The native injected construction implementation and generated runtime need separate audit.

Design arithmetic checked: 256 + 32*64 + 8960 = 11264 B request; 128 + 32*48 + 384 = 2048 B evidence. No increase to N02A 32 MiB arena target. For a 24-member group, fixed member summaries occupy 1536 B request and 1152 B evidence in this profile. 32 is an encoding capacity, not a gameplay cap. Compact 48 B evidence entry candidate: ordinal u16, flags u16, model ID u32, native unit ID u64, observation sequence u64, event sequence u64, evidence stream ID u32, side u8, occupancy u8, validity u16, reserved u64 = 48 B. Shared group ID/session/model time belong to header; missing data uses explicit validity. This arithmetic does not prove complete semantic evidence or C++ ABI fit. If a valid variant cannot fit, use a separately budgeted bounded contract or revise N02A; never truncate, silently split, or remove assets. Exact role-specific fields and variant budgets remain open.

Repository connector provides direct file reads, not a generated runtime or complete tree enumeration here. No actual MIZ assembly, native test or maximum supported group-size claim. This pass proves the previous profile insufficient from existing source and establishes a corrected design candidate, not that 32 fits every runtime path.

## 2. Invariants, identity and claims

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

Use N02A SessionKey, RequestKey, Id128, NonzeroCounter, ModelUs and Digest256. IDs are opaque nonzero 128-bit values unless expressly a native numeric ID. Native numeric IDs candidate unsigned 64-bit, actual Lua numeric precision checked at interface: accept only exactly represented finite integers in supported native range; no cast/rounding of invalid numbers. Native zero is not assumed invalid absent API proof. Unknown is explicit tagged optional, not magic zero.

TYPE EntityKey = (CampaignId, PersistentEntityId)
TYPE RepresentationKey = (SessionKey, RepresentationId, IdentityGeneration)
TYPE MemberKey = (RepresentationKey, MemberOrdinal: U16)
TYPE NativeName = length-prefixed UTF-8 bytes; generated names restricted to ASCII
TYPE NativeObjectKind = GROUP | UNIT | STATIC | AIRFIELD
TYPE NativeId = (SessionKey, NativeObjectKind, ExactNativeInteger)
TYPE NamespaceGrant = (SessionKey, NamespaceToken: Id128, FirstSerial, LastSerial, AuthorityRevision)
TYPE NameReservation = (RepresentationKey, GroupSerial, GroupName, MemberOrdinals, NameDigest, ReservationId)
TYPE MemberDefinition = (Ordinal, PersistentEntityId?, ModelCatalogId, ExpectedSide, NativeUnitName)
TYPE MembershipRevision = (Revision, OriginalDefinitionsDigest, AcceptedLiveSet, AcceptedLossSet, AcceptedRetiredSet, UnresolvedSet)
TYPE RegisteredIdentity = (RepresentationKey, GroupName, GroupId, OriginalDefinitionsDigest, MemberNativeIds, RegistrationEvidence)
TYPE RepresentationClaim = (EntityKey, ClaimEpoch, RepresentationKey, ClaimVersion, Role, State, OriginRequestKey)
TYPE ClaimState = RESERVED | PHYSICAL_PENDING | PHYSICAL_REGISTERED | HANDOFF_PENDING | ABSENT_AWAITING_SETTLEMENT | HELD | RELEASED

Authority allocates a unique representation ID and checked representation generation; per-asset claim epochs are separate; namespace group serial is a separate checked per-session nonzero U64. Every serial allocated once durably, never returned to free list even if creation rejected. Candidate generated group name: STG- + uppercase hex of 128-bit namespace token (32 chars) + "-" + fixed 16 hex digits serial = 53 ASCII bytes. Member name: group name + "-U" + fixed 4 hex digits ordinal = 59 bytes. Ordinal starts 1; never reused inside group. Names provisional pending supported native length/character tests. Mission-local template/player/third-party names are not renamed automatically. No guessing a campaign entity from parsed name, callsign, tail number, native ID or matching location. Native name case sensitivity and collision behavior require live proof. Reserve against actual namespace and exact native lookup; any collision holds affected representation and burns serial; never overwrite. No unconditional namespace uniqueness guarantee from random token alone.



TYPE ClaimEpoch = NonzeroCounter per EntityKey
TYPE ClaimRef = (EntityKey, ClaimEpoch, RepresentationKey, ClaimVersion)
TYPE IntentFence = (RequestKey, ExecutionKey?, RepresentationKey, ClaimRefsDigest, ScopeRevision, DefinitionsDigest, State)
TYPE FenceState = RESERVED | DISPATCHED | TERMINAL_DISPOSITION_PENDING | RESOLVED | HELD

Representation generation belongs to group representation, not a substitute for individual persistent asset epochs. Authority increments each affected asset claim epoch on allocation; never wraps/reuses. Per-asset epoch is checked against current claim and can differ among members. Non-inventory groups use equivalent role reservation without creating stock. A durable request may allocate its execution sequence later in the same authority-owned workflow; association immutable once assigned (N02A). Reservation transaction commits original definitions, all member claims, role resources and request digest together; rejected allocation creates no partial binding. Burn any committed serial even on cancellation.



TYPE NativeKind = AIRCRAFT_GROUP | GROUND_GROUP | STATIC_OBJECT | PLAYER_OBJECT | AIRFIELD
TYPE Purpose = CAMPAIGN_ASSET | RAMP_PROXY | SUPPLIER | CIVILIAN | TEST | EXISTING_PLAYER
TYPE BindingState = RESERVED | SPAWN_PENDING | REGISTERED | RETIRE_PENDING | ABSENCE_CONFIRMED | UNCERTAIN | CLOSED
TYPE Presence = PRESENT_MATCH | ABSENT | PARTIAL | MISMATCH | UNREADABLE | PLAYER_OCCUPIED

BindingState describes the adapter's physical observation lifecycle, not authority entitlement. ClaimState is authoritative and can outlive adapter receipts. Existing player adoption, static and airfield mutation require their own contracts. No claim inferred from a native name, number or callsign.

## 3. Operation registry and bounded encoding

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

Use SI metres, metres/second and radians with explicit axes. DCS Vec3 uses native map-local x/z horizontal coordinates and y vertical altitude; native route point x/y use horizontal x/z. Do not equate map axes with true geographic bearings without theatre-specific proof. Do not confuse route y with altitude. Coordinate conversion only in native adapter. Heading/course convention per airfield/aircraft operation proof; no assumed cross-API sign. Finite doubles only; altitude reference explicit BARO/RADIO where supported. Observation per-field states valid/missing/invalid/stale, never substitute zero. Time in model microseconds per N02A; host watchdog monotonic separately.



N02A reserves 11,264 B request payload, 2,048 B inline evidence, 2,048 B receipt per admitted slot. No new memory added. Proposed v1 group envelope:
- 256 B maximum group header (including fixed IDs, lengths, group name serial derivation and reserved fields).
- up to 32 member-definition entries x 64 B = 2,048 B: ordinal, flags, optional persistent ID, generation/reference fields, model catalogue ID and bounded variant offsets; generated names reconstructed from namespace/serial/ordinal, not copied per record. Full model strings stored in verified session catalogue outside descriptor and checked on native lookup. Model ID collision/unknown -> reject. Exact catalogue lifetime/storage belongs to N02B/N03; no assumption of free or unbounded memory.
- up to 8,960 B variant payload (256+2,048+8,960=11,264). Per-variant size and counts still to be specified. Any maximum includes local descriptor representation, lengths and alignment; C++ layout and wire proof required.
- 128 B evidence header, up to 32 x 48 B compact per-member identity/evidence summary, 384 B reserved verifier extension = 2,048 B. Registration summary records original definition digest, exact group ID and observed member IDs, quality flags, model timestamp, sequence, event reference; exact per-member proof fields must fit before enabling. No merely hashed missing evidence.
- 256 B telemetry slot for one member observation, proposed 96 B identity/clock/validity header plus 160 B fields (position, velocity, orientation where supported, ground/occupancy flags, model ID, native IDs etc); no repeated full names or pointers. Dictionary reference must be current; otherwise unavailable.
- receipt references bounded evidence and terminal outcome; never embed arbitrary full native data. Large observations can use independently reserved N02A read-only bulk contract. Critical verifier evidence must be retained until durable disposition, not replaceable telemetry.

32 is a provisional single-operation encoding profile, NOT a new campaign group limit or justification for splitting formations. Inventory actual group sizes from full assembled runtime before acceptance; if any legitimate current group does not fit, expand/rework bounded schema or explicitly revise N02A arena budget, not change gameplay. No production cap or arbitrary unit deletion. If an operation does not fit profile, unavailable until a supported bounded profile exists. Neither numeric C++ sizes nor catalogue memory measured yet. Entity registry/subscriptions are authority-owned; native adapter keeps bounded active request state and explicitly reserved observation subscriptions, not a permanent unlimited mirror. Identity/claim mappings required for each native operation arrive through authenticated current projection and bounded descriptor, with version checked against authority; cache miss defers. For groups with longer-lived monitoring, N02B/N03 must budget dictionary, subscription and binding caches explicitly within N02A or revise budget; do not silently charge them to unused memory.

TYPE CacheKey = (SessionKey, CatalogueRevision, BindingRevision, RepresentationKey, MembershipRevision)
TYPE CacheLease = (CacheKey, SlotGeneration, ReferenceCount, Validity)
Authority owns canonical catalogue and representation history. Native cache is replaceable and bounded; only exact version entries can be used, with current session identity. An admitted request must retain/pin all required descriptor, catalogue and original verifier metadata until terminal disposition or durable unresolved handoff. No eviction while active reader/verifier or evidence references require it. A cache miss defers; a conflicting catalogue mapping holds. New revision cannot change meaning of existing IDs; retain or refuse new admission while older required revision pinned. Model dictionary uses full strings for native comparison, not hash equality alone. N02B/N03 must budget dictionary and active subscription/binding caches explicitly; 32 MiB target currently excludes any additional unallocated cache. If exact evidence cannot be retained within budget, capability stays disabled until accounting resolved. Routine observations may be coalesced, not critical identity/receipt evidence. Authority can discard obsolete native projection only after scope fence and durable evidence disposition; durable history remains queryable outside native adapter.

NativeObjectKind is the ID namespace; NativeKind is the representation category. Never compare numeric IDs across namespaces. Original definitions and exact catalogue revision are pinned for verification; copied name ceiling candidate 128 UTF-8 bytes, no embedded NUL, generated names as section 2. Native API coordinate conversion only in adapter. 32 entries is a capacity candidate, not an asset limit.

## 4. Authority allocation, dispatch and cancellation

FUNCTION allocate_representation(asset_set, role, group_definition):
    transaction in sole authority (N05):
        require distinct eligible persistent members and no unresolved live claim
        require role authorization and current campaign/session
        allocate representation identity, serial, name reservation
        advance each affected persistent member's ClaimEpoch
        freeze original definitions and exact catalogue revision
        reserve required role/placement resources and claims
        record immutable request digest and intent fence
        commit all or none
    publish descriptor only through current authority

Civilian/test/supplier transport representations without inventory entitlement have role reservations, not invented asset claims; delivered aircraft may have a separate reserved cargo entitlement under the logistics contract. A ramp proxy uses the same asset claim as its persistent airframe. A group can represent several distinct persistent members. Existing player slots are separate adoption contracts. A serial committed once is burned, even if canceled.

FUNCTION reserve_retirement(binding, role_evidence):
    transaction in sole authority:
        require exact current claim epochs/versions and registered binding
        freeze existing member/survivor revision, role and original identities
        require no unresolved member or overlapping intent
        record retirement request and handoff fence
        reserve only additional handoff resources
        transition eligible original claims to HANDOFF_PENDING
        commit all or none
    keep existing physical claims; do not allocate another representation

FUNCTION request_cancel(intent):
    if no sequence allocated AND sole authority proves no dispatch path:
        apply_disposition(intent, verified local NOT_SUBMITTED)
    else:
        submit N02A WITHDRAW_UNINVOKED for exact immutable execution identity
        retain original claim and resources pending terminal disposition
    if already invoked or uncertain:
        preserve scope and await evidence or reconcile
    never allocate successor from cancellation alone

Authority freezes incompatible claims, membership and role changes while intent might execute. A restrictive update can close a native grant, but no successor conflicting grant until prior outcome durably resolved. Adapter rechecks exact authority/link/scope/claim revision at N02A grant. Restriction after grant allows at most already-granted native call. No distributed atomicity or blocking lock across native invocation. If projection fencing cannot be guaranteed, disable mutation.

Pre-invocation cancellation of CREATE releases only the new representation claim and its reserved resources after durable disposition. Cancellation of RETIRE leaves the pre-existing physical asset claim intact; restore prior registered claim state only if current evidence supports it, otherwise hold. Cancellation never credits stock or releases a still-present aircraft. Role-specific accounting rules decide purchase/delivery settlement, not the generic claim manager.

## 5. Physical observation and membership

TYPE MemberPresence = MATCH | ABSENT | MISMATCH | UNREADABLE
TYPE Occupancy = UNOCCUPIED_VERIFIED | OCCUPIED | UNKNOWN | NOT_APPLICABLE
TYPE SnapshotQuality = COMPLETE | PARTIAL | INVALID
TYPE GroupObservation = (RepresentationKey, MembershipRevision, GroupPresence, GroupNativeId?,
    SampleSequence, ModelUs, CompleteEnumeratedSet, PerMemberFacts[], Quality, EvidenceRefs)
TYPE MemberFact = (MemberKey, NativeId?, Presence, Occupancy, SampleSequence, ModelUs, EvidenceRefs)
TYPE MembershipDecision = (RepresentationKey, PriorRevision, NewRevision, DecisionId, EvidenceDigest, Result)
TYPE MemberObservation = (MemberKey, ModelCatalogId?, Coalition?, GroupNativeId?, UnitNativeId?,
    Presence, Occupancy, InAir?, Point?, Velocity?, SampleSequence, ModelUs, FieldValidity)
TYPE RegistrationEvidence = (OriginalDefinitionsDigest, ObservedMemberSetDigest, GroupNativeId,
    MemberNativeIds, VerifiedModelUs, EvidenceRefs, RoleEvidenceRefs)
TYPE RetirementEvidence = (OriginalIdentityDigest, RetireExecutionKey, MembershipRevision,
    FirstAbsentModelUs, LastAbsentModelUs, DistinctSampleCount, EvidenceRefs, RoleEvidenceRefs)

FUNCTION observe_membership(binding, accepted_revision):
    require exact session, identity generation, catalogue and membership revision
    query group and each original expected member name in permitted context
    capture complete native membership if group exists
    compare name, model string, side, category, group membership and numeric IDs when known
    copy fields and validity; no handles escape
    if enumeration or required read fails: UNREADABLE, retain valid subfields
    else if any conflicting identity/unexpected member/lost or retired member reappears: MISMATCH
    else if group and all original expected members definitively absent: ABSENT
    else if any member occupied: PLAYER_OCCUPIED
    else if expected live member missing or orphan member exists: PARTIAL
    else if all expected survivors match: PRESENT_MATCH
    else: UNREADABLE
    return typed observation

A successful native lookup reporting no object is only absence evidence when the exact API/build semantics have been verified; failed call, ambiguous nil, unavailable coverage or mixed-tick enumeration is UNREADABLE. Group presence and occupancy are independent; unknown occupancy never grants retirement. A coherent same-callback observation is not a guarantee of native atomicity. No cross-tick merging for a final grant. Unknown fields tagged, never zero-filled.

FUNCTION sample_binding(binding, field_mask):
    require registry-approved fields, exact identity and subscription revision
    observe membership or bounded registered member observation as applicable
    copy only permitted scalar fields, per-field validity and clock
    publish through observation lane; cache is diagnostic, not final mutation permission

Authority stores original definitions permanently for representation. Registration IDs immutable once accepted; extra members or changed model/coalition/ID are conflicts. Accepted live/loss/retired/unresolved sets must partition original member ordinals without overlaps; an unresolved previously registered member is not removed from identity checks. An unregistered member belongs to unresolved set. A prior absence that later resolves to same verified live identity may move from unresolved to live after exact accepted evidence; a verified loss reappearance is conflict, never automatic resurrection. Desired profile updates are separate from physical membership revision. One compare-and-commit membership transaction advances revision once; duplicate evidence/decision is idempotent. No loss accounting twice if death and disappearance both reported.

Revision 5. AcceptedRetiredSet is empty by default. Only a role with an explicit member handoff contract may populate it. Retired means verified removal under the matching intent, distinct from loss. Retain original IDs and require continuing absence for both sets. All existing aircraft roles require an empty retired set. Encode four disjoint U32 masks within the existing 32-member profile, with bit ordinal minus one. Reject bits outside the original set. No extra native slot. A retired member reappearing is a conflict. No generic event may add, revive or refund a retired member.

FUNCTION commit_member_handoff(intent, proof):
    inside authority disposition transaction, return prior decision on exact duplicate
    require exact active member handoff fence and its own matching verified proof
    compare frozen group, claim versions, prior revision and original definition digest
    require target in live set, at least one remaining survivor, no unresolved member
    require complete continuing identity of others and absence of lost and retired members
    if any contradiction or competing evidence: hold group and affected stock, no credit
    atomically move target live -> retired, advance revision, commit role accounting,
        release only target physical claim and close this fence
    preserve registration and other asset claims, publish updated projection before next grant

This is a role-specific branch of apply_disposition before whole-representation retirement. It cannot accept a partial whole-group removal. Ordinary membership changes remain subject to the incompatible-intent rule below.

FUNCTION accept_membership_decision(decision):
    require exact original representation and registered IDs where available
    if same immutable decision already applied: return prior outcome
    require evidence coverage; compare expected prior revision
    if conflicting revision: store historical evidence; reconcile before mutation
    if active incompatible intent fence (including handoff):
        preserve evidence; hold contradictory scope; do not rewrite frozen survivor set
    else commit accepted membership revision and associated eligible loss accounting atomically


A member never seen after spawn remains unresolved, not automatically lost. An accepted absence pending loss does not release asset claims. A later exact live observation can resolve pending absence; verified loss reappearance is conflict. Original identity and accepted live/loss/retired/unresolved sets stay separate and partition original membership. Role-specific loss settlement and partial formation settlement must be defined in N05/N02B role contracts; no default partial credit.

## 6. Single creation and registration flow

FUNCTION prepare_create(record):
    require authority intent, current claim fence and approved role/variant
    validate nation/side, category/model and bounded immutable descriptor
    verify reserved names and exact native absence under supported API
    verify placement/stand and role resource reservations
    if definitive conflict: reject/hold; never overwrite existing object
    if incomplete proof or transient resource missing: defer
    build bounded private native descriptor; apply verified defaults
    reserve registration watch and critical evidence
    return prepared operation to N02A invoke_once

FUNCTION create_native_effect(record):
    called only after N02A invocation grant
    mark SPAWN_PENDING with immutable origin before native call
    call shared Fleet.aircraft.spawn OR Fleet.ground.spawn exactly once
    do not inspect newly returned native handles
    return bounded API outcome only

FUNCTION registration_readback(record, now_model):
    require due verifier and exact original binding
    observe current complete membership
    if conflict or player occupancy: UNCERTAIN; hold
    if complete identity proof: retain observed IDs and identity milestone
    if complete identity AND required role proof: VERIFIED
    else: continue bounded readback per section 8

Native invocation classification and terminal transition belong exclusively to N02A invoke_once/verify_step. A nil/error/ambiguous effect after grant can become terminal UNCERTAIN per N02A; any further readback is a distinct reconciliation case, not continued verification of a terminal receipt. No automatic fallback creation based on absence, no unverified cleanup, no inventory credit on API return. Initial role baseline: aircraft 10/40 model seconds, ground 10/30 proposed. Preserve exact role readiness and verification differences in downstream specifications.

Physical identity milestone and role readiness are separate. Registration VERIFIED does not mean asset is newly purchased, delivered, returned, or available for a second representation. Authority applies create receipt to PHYSICAL_REGISTERED while retaining live claim, and separately accounts for role-defined outcomes. Partial membership with incomplete proof remains uncertain; preserve physical surviving members, do not delete them to unblock a queue.

## 7. Single retirement and authority disposition

TYPE HandoffIntent = (RepresentationKey, RegisteredIdentityDigest, MembershipRevision,
    ClaimRefsDigest, SurvivorSetDigest, RoleEligibilityRevision)

Retirement is explicit representation handoff/removal, not necessarily a loss, refund or returned stock. Ordinary group retirement never removes player objects or active airborne campaign aircraft. Civilian non-ground retirement requires separately proven role contract; ground/static/player distinctions remain intact. No removal of a landed formation member while another surviving member is airborne or otherwise ineligible.

FUNCTION prepare_retire(record):
    require exact registered binding, current authority handoff fence and role
    require complete current expected-survivor identity and no unresolved members
    require all surviving members eligible; check native occupancy, ground/stationary proof where required
    require original lost and retired members absent and no unexpected members
    reserve bounded verifier evidence
    return prepared operation for final native grant

Final fresh identity, eligibility and occupancy checks are part of N02A pre-grant validation, in the same permitted callback as the native call. A failed check must not cross the invocation boundary.

FUNCTION retire_native_effect(record):
    called only after N02A invocation grant following those checks
    mark RETIRE_PENDING and original handoff intent before call
    call approved whole-group retirement boundary once
    copy native result; do not assert physical absence
    return to N02A outcome classifier

FUNCTION retirement_readback(record, now_model):
    require due verifier and original frozen identity/membership
    read complete group and all original member names
    update sampled-absence run using section 8
    if conflict/occupied: UNCERTAIN; hold scope
    if complete required absence AND role handoff evidence: VERIFIED
    else continue bounded verifier until deadline

Final native check and mutation not assumed atomically exclusive with native simulation/player changes. If safe non-player control cannot be proved for role, disable retirement. A death event during authorised removal may be generated by removal; no automatic casualty or successful recovery. Conflicting evidence held; no invented partial settlement or repeated removal.

FUNCTION apply_disposition(intent, evidence):
    transaction in sole authority (N05):
        verify exact immutable RequestKey, ExecutionKey when assigned, digest and representation
        if already applied: return same disposition after matching immutable evidence identity
        verify current claim epochs/versions for first settlement
        if conflicting claims/evidence: durable hold; no speculative stock change
        else if proven uninvoked or proven operation-specific no-effect:
            release only operation-created reservations
            CREATE: release new claim only when no prior representation/effect can remain
            RETIRE: keep original claim; restore registered state only with supporting evidence
        else if proven CREATE role registration:
            commit registered identity and claim PHYSICAL_REGISTERED
            apply only specified role accounting; keep physical claim
        else if proven RETIRE physical absence and role handoff:
            mark physical representation absent
            atomically commit role disposition, eligible stock changes and claim release
        else:
            retain claims and unresolved scope
        journal decision, claims and stock atomically
    issue exact durable ACK only after commit or durable unresolved hold

No stock credit from disappearance alone. Local receipt retirement never releases persistent claim. A native receipt is historical fact; role disposition is durable accounting. If new evidence contradicts completed settlement, preserve prior accounting history and open reconciliation; freeze affected current claims and successor mutations without automatically deleting a successor or reversing stock. N05 defines corrective transactions. No old-session identity used to grant new-session ownership.

## 8. Verification timing, freshness and scheduling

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

Observation freshness is per field and use, not global entity freshness. Routine position/velocity cache can be older for UI only. Candidate active entity telemetry 2 model s, quiet/parked 10 model s, static geometry event/version-driven; final role cadence and budget measured later. No full per-frame scan. Unknown field or stale sample never used as clearance or retirement permission. Final identity, player occupancy and applicable eligibility re-read on native mutation grant, not from stale authority cache. If DCS API cannot provide required readback in a supported bounded native context, operation disabled. During pause no repeated model-time checks or catch-up burst; model deadline stops with model time. If same timestamp yields multiple callbacks, do not count as distinct absence samples. At exact deadline evaluate permitted due readback; after deadline no on-time sample can be claimed. If context inaccessible retain unresolved evidence through proper owner/authority.



TYPE VerificationWatch = (OriginExecutionKey, RepresentationKey, FrozenMembershipRevision,
    EarliestModelUs, DeadlineModelUs, NextDueModelUs, LastSampleModelUs?, AbsenceRun)
TYPE AbsenceRun = (FirstModelUs?, LastModelUs?, DistinctSampleCount, CoverageRevision)

FUNCTION verification_due(watch, now_model):
    if now_model > deadline: terminal UNCERTAIN if still pending
    else if now_model < earliest OR now_model < next_due OR same model timestamp: defer
    else:
        perform one bounded registration_readback or retirement_readback
        if required proof satisfied: VERIFIED
        else if conflict OR now_model == deadline: UNCERTAIN
        else schedule next due = min(deadline, now_model + interval)
    late evidence after terminal outcome goes to reconciliation only

FUNCTION update_absence_run(watch, observation):
    if identity/revision differs OR evidence gap affecting scope OR observation not COMPLETE ABSENT:
        clear run
        return incomplete
    if sample.ModelUs < last accepted sample time: reject stale observation
    if no run OR gap from last sample >3 model s:
        start new run with this sample; count=1
    else if sample.ModelUs > last sample: increment count
    else: do not advance
    update last timestamp only for new distinct valid sample
    return count>=3 AND elapsed from first>=4 model s

Sampled absence is not proof of uninterrupted absence between samples. A known event gap invalidates previous run; first complete sample after gap may start fresh only if current gap disposition/held scope permits verification. This preserves E87/ET07 while not claiming missing historic evidence recovered. No wall-clock catch-up. Native timeout produces uncertainty, not assumed failure. Model clock pauses; independent host watchdog continues. If callback cannot run at deadline, authority retains pending uncertainty until proper owner disposition. Earliest and deadline measured from native grant, not request admission. Timing overrides require explicit role contract and tests.

## 9. Events and separate reconciliation

TYPE EntityEventLink = (EventKey, RepresentationKey?, MemberOrdinal?, NativeIds?,
    OriginExecutionKey?, EventKind, NativeModelUs?, AttributionQuality)
TYPE AttributionQuality = EXACT | PROVISIONAL_RESERVED_NAME | UNMATCHED | CONFLICT

Event producer assigns sequence before capture (N02A); native model timestamps may repeat or arrive out of order. Cross-producer no total order. Event names can be provisional links only within current session, reserved namespace, exact origin intent. Native numeric IDs and original membership must corroborate before durable asset loss/registration claim. If event arrives synchronously during create/retire, capture bounded data and active invocation identity, never run nested mutation or settlement. An event referencing different generation or mismatched ID cannot settle current asset. On explicit event gap, hold affected lifecycle and reconcile with current complete observations; missing historic event may remain unresolved even with present state known. Authority journals event once by EventKey, and separately commits membership or settlement decision by immutable claim revision/receipt. Position coalescing cannot erase death/retirement evidence.

Example: early birth for member A, member B missing. Keep provisional event for A, register only after full proof; if B absent at deadline, hold formation. Later death event for A with exact ID can be reconciled separately; do not retrospectively change terminal UNCERTAIN create receipt. Example: retire invoked, synchronous death event received, then absence verified. Role policy uses retirement intent and native evidence to avoid treating handoff as casualty; a genuine contradictory loss while retirement pending remains review, not automatic refund. No event alone releases asset claim.

N02A terminal receipt immutable. Late evidence is appended to a separate durable reconciliation case keyed by original ExecutionKey and RepresentationKey, even after local record retirement. Case owns evidence, current claim versions, held scope and disposition revision. Native adapter may return bounded essential readback only for exact authorised unresolved case; never recreate old command or mutate terminal receipt. Reconciliation can settle only with required evidence and current authority claims; stale or conflicting outcome remains historical. Event sequence and exact identity establish ordering within a producer, not inferred order across contexts. Distinguish event capture model timestamp, delivery time and authority acceptance time. Lost event gap cannot be erased by present-state readback without explicit disposition of remaining historical uncertainty.



ON native_event(raw):
    capture bounded copied event in N02A producer context
    attach exact session, available IDs, original invocation if attributable
    classify EXACT / PROVISIONAL_RESERVED_NAME / UNMATCHED / CONFLICT
    enqueue critical evidence or explicit gap; no native mutation or ledger write

FUNCTION reconcile_case(case, new_evidence):
    require authorised unresolved case and exact original execution/binding
    append evidence idempotently; preserve terminal receipt
    compare current claim epochs/versions and relevant scope
    if contradiction: hold affected current claims, including successor if applicable
    if sufficient role proof and compatible current claims:
        request N05 durable reconciliation disposition
    else retain hold; no automatic retry
    never manufacture missing event history from current observation

Early event before registration remains provisional until exact evidence supports attribution. Event sequence orders within producer only, not across native contexts. Telemetry cannot resurrect lost identities. Late evidence may require a compensating accounting decision, not an automatic new grant.

## 10. Safety, migration and downstream gates

- Power/thermal/link gate denies new normal operations; existing verification/event capture bounded essential only where permitted. No asset destruction to save CPU or battery. On shutdown, preserve unresolved intent and original physical evidence; do not manufacture a clean save.
- Engine replacement does not recreate bindings, reset names, clear reservations or native groups. Adapter generation unchanged.
- Rehost creates fresh native identities; persistent asset mapping restored by authority and existing native startup gate. No old numeric IDs reused as proof.
- Scope conflict holds only affected reservation/group/members when known; unknown coverage may require global hold. Follow N02A held-scope projection and independent safety gate.
- Callback/arena exhaustion defers or reports evidence gap; no unbounded scan or unsafe deletion.
- Test groups are disposable and isolated from paid assets/player objects. Do not use normal retirement to delete a player aircraft, unrelated group or unverified identity.

| Gate | Required proof/contract | Default until resolved |
|---|---|---|
| Aircraft/ground role sections | concrete typed variant payloads, eligibility, readiness and exact role evidence | corresponding production operations disabled |
| Static/player/airfield sections | distinct identity/adoption/mutation contracts | no group-operation reuse by assumption |
| N02B caller audit | complete assembled runtime creation/removal/observation inventory and actual maximum group/descriptor sizes | 32-entry profile remains provisional |
| N03 | exact wire/ABI, cache/dictionary and subscription budget, native context and lookup semantics, scope fencing and event capture | no production native grant |
| N04 | restoration admission and exact session namespace | no implicit restore authority |
| N05 | durable claim/sequence epochs, role settlement, loss/correction and reconciliation transactions | no ledger cutover |
| N10 | offline state tests, bounded layout, local native identity/occupancy/removal proof, controlled host safety acceptance | no playable release |

This gate covers local shared mechanics only. Preserve existing source and legacy constraints, single native mutation path, role separation and native physical authority. Actual generated-runtime inventory remains unexecuted; it is an explicit blocking prerequisite to production, not a claim of exhaustive source audit. No tactical behaviour or new gameplay cap selected.

## 11. Consolidation audit

| Finding | Risk | Correction |
|---|---|---|
| C-E01 | allocation/cancellation race | one durable claim transaction; release only on authoritative non-invocation evidence |
| C-E02 | dispatch projection changes between validation and grant | per-scope frozen intent and version fence; no conflicting successor before disposition |
| C-E03 | group generation conflated with individual generations | representation generation and separate per-asset claim epochs |
| C-E04 | registration identity mistaken for role readiness | distinct evidence milestones; no availability from partial proof |
| C-E05 | partial member disappears then returns | append evidence; resolve absence without assuming casualty |
| C-E06 | loss arrives during retire grant or effect | freeze original survivor set; do not silently rewrite handoff |
| C-E07 | name or ID reused, or unexpected native member | hold conflict; no automatic deletion/adoption |
| C-E08 | late event after terminal uncertainty or ACK | separate reconciliation journal; immutable native receipt |
| C-E09 | cache/canonical catalogue expires mid-request | pin exact revision or defer; no stale default |
| C-E10 | absent samples separated by missed callback/event gap | sampled absence only; reset interval on invalid coverage |
| C-E11 | late verification after deadline | separate reconciliation; no automatic repeat or changed receipt |
| C-E12 | old group profile replaced after upgrade | immutable original definitions; new profile only on new representation |
| C-E13 | claims released after native removal but before durable settlement | atomic role settlement and reservation release |
| C-E14 | shared entity retirement accidentally used for player or active airborne campaign object | role-specific allowlist, fresh identity/occupancy and final grant |
| C-E15 | 16-member encoding insufficient for existing garrison | revised 32-entry profile with fixed arithmetic, no physical splitting |
| C-E16 | unresolved representation and name indexes grow indefinitely | authority durable history, bounded native cache and explicit backpressure |

Revision 4 additionally resolved operation-specific cancellation/settlement (retirement cancellation cannot release the pre-existing asset; successful creation keeps its physical claim), separate occupancy and identity facts, native ID namespaces, explicit final validation versus invocation ordering, and late contradictory evidence after settlement. One authority disposition flow, one verifier scheduler, one native grant path. Checked preserved fixture identifiers and proposed byte arithmetic only; no native or runtime tests. Prior revisions retained in Git.

## 12. Reference fixtures (not executed)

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
| E45 | complete 32-member profile with max variant size | descriptor <=11,264 B by design arithmetic; actual layout proof pending |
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
| E71 | two allocation transactions target same asset | one durable claim wins; other rejected |
| E72 | cancellation before any sequence assigned, proven unsent | atomic release, serial remains burned |
| E73 | cancellation after native grant | TOO_LATE; claim retained |
| E74 | terminal UNCERTAIN ACK followed by new create for same asset | deny until authority resolves original claim |
| E75 | group includes assets with different claim epochs | validate each epoch; group generation does not substitute |
| E76 | correct identity but mandatory role proof missing | physical observation only; no verified role registration |
| E77 | late evidence after terminal UNCERTAIN | separate reconciliation; immutable receipt |
| E78 | absent previously registered member returns exact identity | reconcile unresolved to live, no stock adjustment |
| E79 | verified lost member returns | conflict; no resurrection |
| E80 | concurrent membership decisions share prior revision | one commit; other historical/reconcile |
| E81 | loss evidence arrives while handoff scope fenced | retain frozen membership; hold conflict |
| E82 | player enters after cached check but before final grant | fresh check denies if observed |
| E83 | occupancy exclusivity cannot be proved for role | retirement disabled |
| E84 | death event synchronously inside destroy | linked evidence; no automatic casualty |
| E85 | same group name, unexpected native ID | conflict, no deletion |
| E86 | group absent, lost-member name now exists | conflict, no handoff verification |
| E87 | complete samples at 0,2,4 with event gap between | reset absence run |
| E88 | verification callback first runs after deadline | UNCERTAIN; late evidence separate |
| E89 | final permitted complete readback exactly at deadline | evaluate proof before terminalizing |
| E90 | repeated same model timestamp | no additional sample |
| E91 | catalogue revision replaced while verifier pending | retain pinned original mapping or hold |
| E92 | binding cache full with active leases | defer new work, no forced eviction |
| E93 | matching model hash but different model string | conflict, no identity proof |
| E94 | ground desired profile upgraded while existing group active | original live identity unchanged |
| E95 | existing 24-member airbase profile | 32-entry candidate fits count; variant sizing still required |
| E96 | 18-member factory profile | not split to satisfy obsolete 16-entry profile |
| E97 | complete candidate envelope arithmetic | 11,264 B request; 2,048 B inline evidence |
| E98 | legitimate role variant exceeds bounded encoding | disable/defer until revised; no truncated descriptor |
| E99 | authority crash after physical absence before settlement | claim retained; recover exact receipt |
| E100 | duplicate durable settlement | same result; no double credit |
| E101 | old projection after authority replacement | fenced; no new native grant |
| E102 | battery revocation during final handoff check | no grant once observed; active granted call may finish |
| E103 | no complete runtime group-size inventory | no claim all groups fit candidate profile |
| E104 | native receipt retired with durable unresolved scope | persistent claim remains held |
| E105 | cancel uninvoked retirement of registered aircraft | retain original physical claim; release only handoff resources |
| E106 | verified create role registration | PHYSICAL_REGISTERED claim remains; no second representation |
| E107 | same integer for native group and unit ID | distinct ID namespaces; no identity alias |
| E108 | duplicate settlement after claim already advanced | return prior disposition; no second accounting or false conflict |
| E109 | ambiguous nil lookup without proven API semantics | UNREADABLE; no absence grant |
| E110 | late contradictory event after successful handoff and successor allocation | freeze affected current claims; no automatic deletion or stock reversal |
| E111 | required occupancy unknown despite exact native identity | no retirement grant |
| E112 | invalid prior absence run then valid sample after gap disposition | new run only; no recovered historic evidence claim |
| E113 | native creation result terminal UNCERTAIN | no ordinary verifier resumes; separate reconciliation only |
| E114 | role retirement prep passes but final native check fails | no invocation; defer or proven NOT_APPLIED |
| E115 | verified registration for restored asset | existing ownership preserved; no duplicate inventory credit |
| E116 | actual group variant or dictionary exceeds budget | capability stays disabled until explicit bounded revision |

## 13. Worked paper traces (not executed)

ET01: authority allocates A and durable sequence 8, cancellation arrives before native grant. Claim remains RESERVED until exact WITHDRAW produces verified NOT_APPLIED and N05 commits release. If grant won the race, return TOO_LATE, retain original claim. No second representation.
ET02: two-member creation partially observed, one member never registered. Deadline passes, native receipt UNCERTAIN. Late exact birth/identity evidence enters reconciliation case; original receipt remains unchanged. No cleanup or additional spawn merely because of deadline.
ET03: formation registered, one member absent. Authority marks unresolved, retains original definition; later exact same identity returns. Accepted evidence resolves absence to live, no stock credit. If member previously LOST_VERIFIED instead, conflict.
ET04: all eligible survivors sampled, handoff frozen; new conflicting event arrives before grant. Scope gate closes if observed; no removal. If event arrives after grant, retain original intent and evidence, reconcile conflicting role outcome, no inferred full recovery.
ET05: 24-member airbase garrison descriptor fits member-count profile, request and evidence arithmetic remain bounded. If concrete ground variant exceeds 8,960 B or evidence extension exceeds 384 B, defer capability pending revised bounded schema; no gameplay group splitting.
ET06: native retirement verified, authority crashes before settlement. Original claims and durable intent recovered; receipt reapplied idempotently once. No new representation before commit. If original evidence unavailable, hold.
ET07: valid absent samples at 0 and 2 s, event gap at 3 s, third sample at 4 s. Run resets at 4; need new complete sampled run with no known gaps. No automatic inventory credit.
ET08: native cache holds original catalogue revision during registration; authority publishes newer model profile. Pinned old definitions remain meaningful; new requests use new revision. If cache capacity exhausted, defer new admission without changing live group.

ET09: retirement canceled before grant. Original aircraft remains registered; authority releases only newly reserved handoff resources after exact no-invocation evidence. A subsequent create for the same asset is denied while original representation exists.
ET10: role registration verified; authority stores identity and retains PHYSICAL_REGISTERED claim. Duplicate receipt returns original disposition. New representation only after independent verified handoff/loss and correct role accounting.

## 14. Acceptance and change control

Local N02B.1 design gate complete at paper level (P1–P5), ready for downstream aircraft/airfield design, not production implementation. E01–E116 and ET01–ET10 specified, not executed. The 32-member profile, name format, timings, evidence packing and stronger sampled-absence rule remain provisional choices, not user gameplay changes. N02B role contracts, complete assembled runtime inventory, cache budget, actual native semantics and N03/N05 proof gates remain explicit. Reopen this baseline if downstream contracts expose a contradiction. No production code, runtime build, or playable release changed. Revision 5 checks are specified in N02B.3 under member recovery. Actual role capability, atomic settlement and encoding remain unverified.
