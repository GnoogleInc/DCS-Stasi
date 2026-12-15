# N02A — Level 4 native foundation (revision 6, consolidated)

15 December 2026. Design only. This is the single local adapter specification, replacing revisions 1–5 retained in [Git history](https://github.com/GnoogleInc/DCS-Stasi/blob/950835a6b248cd1dd860fbd150ab9c32c9c1234feba152ae44e43b5849de411a/docs/plan/mission-next/02a-native-foundation-pseudocode.md). Owner Level 4, pseudocode-first and AC-only simulation remain binding. Host safety: [N02A-H](02a-host-safety-pseudocode.md).

## 1. Scope and ownership

Read N01, N01B, live integration contract and LEARNED.md. Source inspection baseline a72d6abd; consolidation baseline 950835a6. Inspected current rebuild/StasiDebugHook.lua (startup, onSimulationFrame, typed mission relay), rebuild/lua/aircraft_manager.lua (spawn, registration, retirement, departure, onField), ground_manager.lua (spawn/verify/placement), airfield_resolver.lua (name and geometry resolution), intelligence_manager.lua (unit controller detections), warehouse_catalog.lua (supported items and read-back). Inspected legacy src/mission/campaign/fleet.lua (layout, stillFree, allocate): retain stand geometry/arrival reserves but not immediate readback of fresh native handles. Existing Fleet managers remain single mutation boundaries during migration; no parallel active writer. Full caller inventory and method catalogue remains N02B onward. N01B capability findings remain pending live proof.

Decision: small host-loaded native C++ DLL, external replaceable campaign worker, persistent integration authority, thin stable Lua interfaces. C++ DLL is a design target, not verified installation. Do not modify DCS engine binaries, reverse engineer private interfaces, bypass integrity controls, control AI flight surfaces or assume undocumented ATC overrides. No remote evaluation, arbitrary Lua, generic native pointer access or unrestricted commands. Native plugin can expose its own typed functions; DCS APIs still run on their permitted execution context. Exact loader, Lua ABI, transport and threading constraints are open.

| Context | Responsibilities | Prohibited |
|---|---|---|
| DLL transport worker(s) | receive/send bounded encoded data, local connection, metrics | DCS API calls, Lua state use, native object handles |
| GameGUI callback | server lifecycle and admission, scoped hook functions, local snapshot copying | waiting on remote worker, mission handle reuse |
| Mission callback/tick | native object lookup/observations, approved mutations, event copy | blocking network/disk, strategic calculations |
| Integration authority | durable command/event journal, reservations, canonical ledger | fabricated physical facts or native direct calls |
| Engine process | read-only campaign snapshot -> proposals | direct DLL connection or spend |
| Commander | role-scoped views/requests | bypassing authority |

Thread-local context token is issued only inside trusted callback wrappers; invalid outside callback. It is not a proof that contexts are different threads or safely concurrent. Avoid shared Lua objects and raw native handles outside call. Transfer immutable owned value records. Bind the relevant Lua environment separately; no unsafe cross-state stack operations. One runtime registration per mission generation; shared plugin lifetime across rehosts is provisional.

TYPE SessionKey = (CampaignId, MissionSessionId, AdapterGeneration)
TYPE NativeRef = (SessionKey, PersistentId, GroupName, UnitName, UnitId?, GroupId?, ExpectedModel?, ExpectedSide?, IdentityGeneration)
TYPE RequestKey = (CampaignId, RequestId)
TYPE Capability = (OperationId, SchemaMajor, SchemaMinor, Context, Evidence, Availability, Constraints, Reason)
TYPE Evidence = DOCUMENTED | UPSTREAM | LOCAL_VERIFIED | UNKNOWN
TYPE Availability = UNAVAILABLE | READ_ONLY_TEST | TEST_ONLY | ENABLED
TYPE AdapterPhase = UNBOUND | STARTING | RESTORING | READY | DEGRADED | CLOSING
TYPE LinkPhase = OFFLINE | NEGOTIATING | SYNCHRONISING | ONLINE
TYPE LocalRequestPhase = QUEUED | VALIDATED | INVOKING | VERIFYING | VERIFIED | REJECTED | NOT_APPLIED | UNCERTAIN
TYPE NativeObservation = (SessionKey, ObservationSequence, ModelTime, Kind, Value, Validity)
TYPE Validity = OBSERVED | MISSING | INVALID | STALE | UNKNOWN
TYPE NativeReceipt = (RequestKey, SessionKey, PayloadDigest, Phase, Reason, EvidenceRefs)

All fields serialized as values; no pointers. N03 defines wire widths, framing, auth, digests, transport ack, journal replay. N05 defines canonical persistence. N02 specifies native semantics independent of wire encoding.

HostGuard is bundled, independent of worker and DCS, owns safety permission only. Supervisor owns owned-process lifecycle; integration authority owns durable intent and ledger; DCS owns physical effects. See N02A-H.

## 2. Invariants, identity and clocks

INVARIANT I01: every mutable native invocation is associated with exactly one admitted execution key and durable authority intent.
INVARIANT I02: a local duplicate cannot invoke again in the same adapter generation, including after receipt retirement.
INVARIANT I03: no native call occurs from a transport thread, a stale context, or a nested event callback.
INVARIANT I04: receipt acceptance, invocation, physical verification and durable ledger application are distinct.
INVARIANT I05: an ambiguous native outcome never releases a reservation as though proven not applied.
INVARIANT I06: the bridge cannot silently overwrite critical event/receipt evidence. Missing evidence is explicit.
INVARIANT I07: bounded bridge storage does not impose a maximum number of campaign aircraft; capacity exhaustion causes backpressure/deferred observations, not fabricated outcomes or deletion.
INVARIANT I08: a worker restart never rebinds a mission or clears native assignments.
INVARIANT I09: native registration and destruction retain existing delayed verification and serialization constraints.
INVARIANT I10: only one active transport and one canonical ledger writer per live mission.
INVARIANT I11: model time governs simulated progress; monotonic real time governs bridge health and profiling. No wall-clock campaign advancement.
INVARIANT I12: each accepted request and effect domain stays scoped to its exact session; no stale pointer or identity survives rehost.

Not claimed: exactly-once physical effect across DCS crashes; lossless buffering for infinite outages; strict real-time scheduling; native ATC overrides; thread safety of DCS APIs; live DLL unload. The design fails closed rather than inventing guarantees.

TYPE U64 = unsigned 64-bit integer, range 0..2^64-1
TYPE NonzeroCounter = U64 restricted to 1..2^64-1
TYPE MonotonicUs = U64 microseconds relative to process-local monotonic origin
TYPE ModelUs = nonnegative U64 microseconds relative to mission clock
TYPE Id128 = opaque 128-bit nonzero identity
TYPE Digest256 = opaque 256-bit canonical request digest (algorithm specified N03)
TYPE Context = GAME_GUI | MISSION
TYPE ChannelKey = (SessionKey, Context)
TYPE ExecutionKey = (ChannelKey, DispatchSequence: NonzeroCounter)
TYPE ReceiptVersion = NonzeroCounter
TYPE RequestEnvelope = (
    ExecutionKey, RequestKey, PayloadDigest, OperationId,
    OperationSchemaMajor, OperationSchemaMinor,
    CapabilityManifestRevision, RequestedMode, TypedPayload
)
TYPE ReceiptRecord = (
    ExecutionKey, RequestKey, PayloadDigest, Phase, ReceiptVersion,
    ReasonCode, AcceptedMonotonicUs,
    InvokedModelUs?, InvocationBoundaryCrossed,
    NextVerifyModelUs?, VerifyDeadlineModelUs?,
    LatestEvidenceRefs, DurableDispositionAck
)
TYPE EventKey = (SessionKey, ProducerStream, EventSequence)
TYPE ProducerStream = MISSION_EVENTS | SERVER_EVENTS
TYPE EventGap = (ProducerStream, FirstMissing, LastMissing, FaultRevision, Scope)
TYPE EvidenceRef = (SessionKey, ProducerStream or ObservationStream, Sequence)
TYPE ContextLease = (SessionKey, Context, BindingGeneration)

All counters increment checked, never wrap. Overflow is an explicit fault requiring safe session retirement; never silently reset counters. RequestKey stays durable across engine epochs; ExecutionKey stays bound to the exact accepted session and context. Authority assigns sequences in its durable intent transaction, and binds each RequestKey to one immutable ExecutionKey and digest. It may not reassign the same request on a later sequence or new session; after a proven non-effect, a genuinely new request requires a fresh RequestKey and explicit authority decision. A reconciled prior outcome is not re-execution.

Coordinates and payload units belong to per-operation contracts; do not use ambiguous triples or implicit degrees/radians. All floating values finite; conversion of native time rejects NaN, infinity and out-of-range values. Convert seconds to microseconds rounded down; repeated timestamps are legal, decreasing model time in the same session is a clock fault, not a timer reset. Compare deadlines using checked difference/addition. Monotonic times are local diagnostics, never compared across processes without a defined mapping.

No pointer, Lua stack index, native handle, callback closure or unvalidated string crosses the transport. Maximum names/reason strings and actual encoded widths to be reconciled with N02B/N03. Oversize payload is explicit, not truncated into a different command.

TYPE EffectScope = bounded operation-specific set of identities or GLOBAL
TYPE FaultKey = (SessionKey, Source, FaultGeneration, Scope)
TYPE HeldScope = (Scope, Cause, AuthorityRevision, EvidenceDisposition)
TYPE PublicationToken = (ArenaGeneration, SlotIndex, SlotGeneration, Version)

## 3. Lifecycle and cleanup

TYPE WorkGrant = NONE | RESTORE_ONLY | READY_WORK
TYPE CleanupLease = (SessionKey, Context, BindingGeneration, NativeContextStillValid)
TYPE ClosurePhase = OPEN | REQUESTED | DRAINING | DETACHED | PINNED | RECLAIMED
TYPE Binding = (SessionKey, BindingGeneration, AdapterPhase, ClosurePhase, OrdinaryWorkGrant, CleanupLease, ActiveCallbackCount)

Allowed lifecycle transitions:
UNBOUND -> STARTING -> RESTORING -> READY
STARTING/RESTORING/READY -> CLOSING -> UNBOUND
READY -> DEGRADED -> READY only after exact reconciled revision.
DEGRADED -> CLOSING. STARTING/RESTORING may report degraded reason without permitting READY.
No ordinary state transition from CLOSING to READY. A subsequent mission has a new SessionKey.

Separate phase from permissions. Restoration operations are enumerated in N02B and may run only in RESTORING with RESTORE_ONLY, valid AC/safety permission, sole authority and approved capability. They are normal load-increasing work where applicable. Startup observer exception remains, but does not grant campaign mutations. READY_WORK is derived only from the existing single startup admission authority. Neither link ONLINE nor guard NORMAL independently changes phase.

ON request_close(session, reason):
    latch first closure timestamp for exact binding
    set OrdinaryWorkGrant=NONE
    set ClosurePhase=REQUESTED
    publish independent closure notice
    preserve cleanup lease if native context still valid
    do not invalidate active callback's memory or wait on native thread

ON owner_cleanup_step():
    require current cleanup lease and safe supported context
    set ClosurePhase=DRAINING
    process at most one bounded pending record disposition or evidence publication
    queued/validated without invocation -> NOT_APPLIED
    verifying -> read only if still valid/permitted; else UNCERTAIN
    if native context destroyed: no further DCS calls; unresolved durable intents held
    detach callbacks only at proven safe lifecycle boundary
    set ClosurePhase=DETACHED when no future native access possible
    if active callback/consumer leases remain: PINNED
    reclaim only once all references released and disposition/evidence retention satisfied

External worker may signal close, but cannot detach Lua, free callback memory or mark invocation not applied. If closure callback never arrives, supervisor reports context unresponsive and applies host stop policy. New mutable binding is forbidden until old context ownership and arena availability proven. Old evidence remains associated with old generation. Pinned arena stays within original or archive reservation, never allocate a third unbudgeted lane.

ON bootstrap():
    validate supported loader/ABI/config/arena layout
    initialise once; register whitelisted typed bindings and worker
    worker never calls native APIs
ON mission_load_begin():
    request_close(previous_session) if present
    require previous binding detached and bounded arena capacity
    if blocked: report; refuse mutable binding
    allocate fresh generation/challenge; STARTING, no ordinary grant
    preserve observer exemption; wait for model clock
ON mission_bind():
    require exact current challenge and supported owner context
    identical repeat returns existing binding; conflict held
    register one event handler and scheduler
    publish capabilities; RESTORING; restore grant only from admission authority
ON restore_verified():
    require exact session ownership/stock/admission evidence
    existing startup authority alone grants READY_WORK
ON mission_stop():
    request_close; owner cleanup on valid supported context
    do not assert save without evidence
ON plugin_shutdown():
    close grants; signal worker; join only at safe lifecycle boundary
    require normal DCS exit if DLL unload unproven

New session never reuses a live callback or consumer lease. Full restart for DLL/bootstrap changes unless proved otherwise. Engine update never reloads plugin or resets admission.

## 4. Capability registry

TYPE Operation = (Id, InputContract, OutputContract, Context, AccessClass, AdmissionRule, VerifyContract, Evidence, Enabled)

FUNCTION build_manifest():
    FOR op IN compiled_allowlist:
        report = inspect_permitted_binding(op)
        IF missing OR incompatible: availability = UNAVAILABLE
        ELSE IF op has local verification for exact build/context: availability = ENABLED subject to constraints
        ELSE IF op read-only and explicitly approved for lab: availability = READ_ONLY_TEST
        ELSE IF approved disposable lab mutation: availability = TEST_ONLY
        ELSE availability = UNAVAILABLE
        include evidence and limitation in manifest
    return immutable versioned manifest

FUNCTION accept_operation(op, mode):
    reject unknown identifiers
    require schema and expected execution context
    require manifest current for session and DCS build
    require ENABLED OR explicitly permitted test scope
    require applicable admission rule
    return allowed

Discovery is read-only enumeration of exposed names/types in permitted contexts; no invocation of arbitrary functions or access to native internals. Function existence is not evidence of semantic effect. Test results versioned by DCS build, theatre, environment, aircraft/model where relevant. Prior observed Rayak results remain authoritative evidence, not generalized proof of every map.

Initial families (detailed operation catalogues follow in N02):
- Session, server player/slot admission, diagnostics.
- Entity identity and native observations.
- Aircraft creation/registration/retirement and airfield observation/traffic requests.
- Ground objects, placement, ownership and terrain.
- Warehouse read/verified changes and cargo.
- Sensor observations with faction projection kept at authority.
- Menus/markers/messages and supported mission settings.
No fabricated native ATC clearance/occupancy override. No direct flight control.

Registry also fixes WorkClass, allowed lifecycle phases, scope extractor, bounded input/evidence/work and verifier. Ordinary restore is NORMAL, not ESSENTIAL. N02B supplies concrete operations. Caller cannot select class.

## 5. Bounded arenas and publication

Fixed-size arenas in DLL, no unbounded per-event allocations in callbacks. Two context lanes each use this initial profile. Sizes are reserved bytes per slot including its local representation, not guaranteed capacity of arbitrary encoded payload. Where a value does not fit, reject before admission or use explicitly defined read-only chunk stream. No silent truncation.

| Arena | Count per context | Bytes per slot | Bytes per context |
|---|---:|---:|---:|
| Ingress staging | 64 | 16,384 | 1,048,576 |
| Admitted record + owned request payload | 256 | 16,384 | 4,194,304 |
| Latest receipt + terminal evidence reference mailbox | 256 | 2,048 | 524,288 |
| Critical event ring | 4,096 | 512 | 2,097,152 |
| Replaceable telemetry records | 8,192 | 256 | 2,097,152 |
| Indexes, ready bitmap, verifier calendar, fault/control slots, scratch | reserved arena | — | 1,048,576 |
| Total | — | — | 11,010,048 (10.5 MiB) |

Both lanes: 22,020,096 bytes = 21 MiB. Shared bounded transport/bulk buffers: 4 MiB. Closed-generation evidence archives: 4 MiB. Shared diagnostics/configuration arena: 3 MiB. Total initial bridge-owned arena budget = 32 MiB. Excludes Lua/DCS allocations, library/socket/OS buffers, DLL code, stacks and allocator overhead; measure process footprint separately. These are design starting values, not a measured requirement or a hard cap on DCS memory.

Arena metadata must fit its own reserve; compile-time and runtime layout checks required before enabling profile. No dynamic heap fallback on the simulator callback. If an operation's required descriptor or evidence is too large, that capability remains disabled until a bounded contract exists. Read-only bulk responses use at most 64 KiB chunks in shared buffers, with explicit job ID, range, completion, cancellation and backpressure; detailed wire contract N03. Large warehouse/terrain requests must be subdivided or assigned a documented bounded operation, not silently drop entries. No partial multi-step mutation treated as complete.

Receipts are latest-state mailboxes plus reserved terminal evidence references. Intermediate QUEUED/VALIDATED/INVOKING versions may be superseded before transport delivery; the authority has durable intent, and terminal receipt must carry invocation-boundary flag, final version and verifier evidence. It must not require every intermediate version. Never overwrite an unacknowledged terminal outcome with another outcome. For full evidence too large for mailbox, reserve separate evidence capacity before invocation or defer. If post-call evidence cannot be captured, UNCERTAIN plus explicit reason, not a fabricated verified receipt. Critical native events remain independent; an event reference alone is not evidence if the event was lost.

FUNCTION coalesce_telemetry(key, value):
    key includes session, identity generation, observation field
    IF key present: replace only with newer observation sequence
    ELSE IF free slot: insert
    ELSE: mark sample coverage incomplete; defer new subscription
    never evict terminal receipts or critical events

Archive capacity for prior generations is finite. On closing, retain unacknowledged critical evidence or explicit gap marker. If the archive cannot retain a whole old generation, publish a conservative old-session evidence-loss marker via reserved control storage and hold affected old requests at the authority. If even fault metadata cannot be retained, set process-wide HISTORY_INCOMPLETE and keep new mutable admissions closed until authority reconciliation; never overwrite unresolved history and pretend a clean start. N03/N05 define durable archive transfer and recovery.

For each context, 256 admitted record slots of 16,384 bytes each include local metadata, input descriptor, bounded latest receipt and inline verifier evidence. Proposed internal split: 1,024 bytes header/index fields, 11,264 bytes payload, 2,048 bytes latest receipt, 2,048 bytes inline evidence = 16,384 bytes. The existing 256 x 2,048 byte publication mailbox arena holds one immutable receipt copy per record. If receipt plus reference metadata exceeds its local or publication limit, no invocation until operation has an explicit bounded encoding or read-only chunk contract. Large critical evidence reserved separately before invocation and referenced by identity; verifier evidence cannot be overwritten until durable disposition. No hidden allocation. Actual struct layout and encoded bounds require N02B/N03 review. A complete slot includes generation/version and lengths; malformed lengths fault before copy.

TYPE LocalSlot = (OwnerContext, SlotGeneration, ExecutionKey, Metadata, Payload, LatestReceipt, InlineEvidence, Dirty)
TYPE PublishSlot = (SlotGeneration, PublicationVersion, Length, ImmutableBytes, AtomicState)
TYPE AtomicState = FREE | WRITING | PUBLISHED | READING | RELEASED

FUNCTION publish_receipt(local, publication):
    require owner context and matching slot generation
    IF !local.Dirty: return
    IF publication state != FREE: return DEFERRED
    transition FREE -> WRITING exclusively by owner
    copy bounded latest receipt and references
    release_publish(PUBLISHED)
    local.Dirty = false
    retain local terminal receipt until durable disposition

FUNCTION transport_consume(publication):
    acquire published state
    claim exact generation/version PUBLISHED -> READING
    copy into bounded transport buffer
    release publication with matching generation/version
    do not interpret release as network or durable ACK

ON owner_observes_release(token):
    validate exact arena/slot generation/version
    return publication slot to FREE
    IF local.Dirty: publish latest on a future bounded step
    IF terminal acked: schedule reclaim_step

Only producer can reset slot state and reuse storage. Transport retries use bounded transport copy; if connection fails after release, owner can republish latest local receipt on explicit resync. Terminal outcome is immutable once verified/rejected/not applied/uncertain. If event evidence is referenced, durable authority disposition requires evidence committed or explicitly unresolved; no use-after-free. Reclaiming a terminal record never implicitly reclaims critical event ring entries. Never reclaim while publication WRITING/PUBLISHED/READING, even with a terminal ACK. SlotGeneration increments on reuse; overflow faults rather than reuse.

Initial ownership assumptions: one producer per context publication queue, one worker consumer. Control/safety and lifecycle notices use reserved separately owned channels. If observed native callback threading violates assumption, disable relevant mutation path until a proven safe handoff exists; no unbounded lock, no shared Lua object. One active native mutation owner (mission) by default; GameGUI server controls may only operate in their verified context and cannot independently mutate the same entity or ledger. Cross-context effect coordination is authority-owned and unresolved conflicts fail closed.

Existing 32 MiB total arena budget unchanged. The per-context 1,048,576-byte index/control/scratch reserve is partitioned as below; counts are design ceilings, not C++ ABI measurements.

| Partition | Bytes | Contract |
|---|---:|---|
| Request indexes and ready/verification metadata | 131,072 | 256 entries x 256 B = 65,536 plus bounded index/bitmap reserve 65,536 |
| Effect-scope/hold projection | 131,072 | 1,024 entries x 128 B; unknown/overflow -> GLOBAL hold |
| Reserved network control ingress | 65,536 | 64 x 1,024 B |
| Reserved control replies | 65,536 | 64 x 1,024 B |
| Gate/lifecycle/gap/status mailboxes | 65,536 | 32 x 2,048 B, separate producer ownership |
| Local worker release queue | 32,768 | 512 x 64 B tokens, one outstanding publication per record plus bounded control |
| Subscription/calendar metadata | 131,072 | 8,192 x 16 B; overflow defer |
| Context scratch | 262,144 | bounded decode/readback/chunk staging; no heap fallback |
| Metrics/fault/index alignment reserve | 163,840 | bounded fixed counters, alignment and future validated layout |
| Total | 1,048,576 | exact 1 MiB |

Check arithmetic: 131072+131072+65536+65536+65536+32768+131072+262144+163840=1,048,576. Two context reserve unchanged. Header and payload limits above still apply. Control messages beyond slot size use explicit bounded typed chunk or reject before mutation. No truncation of held scope or security fields. Actual ABI/alignment and source structures must fit; if not, revise budget explicitly before code acceptance. Do not double-count these partitions as additional arena memory.

Local sequence window is contiguous [RetiredThrough+1, NextExpectedSequence-1], maximum length 256. Map seq to slot (seq-1) mod 256; store and compare exact sequence and generation. New admission requires window length <256, target slot FREE, receipt reservation and no invariant fault. Only reclaim_step advances watermark one step; no holes. Ready bitmap marks queued/validated slots only; remove on terminal or invocation. Live RequestKey duplicate detection uses bounded index, not unbounded history; cross-retirement uniqueness is durable authority invariant. No unbounded scan in callback: map lookup fixed arithmetic, cleanup/reclaim at most one entry per service step, scope checks bounded by N02B explicit max; use GLOBAL hold when scope cannot fit. Poll terminal ACK may advance one contiguous step per service visit, subsequent steps continue while eligible. Do not run a 256-record retirement loop in single tick.

Release queue producer is worker, consumer context owner; if full, worker retains exact token and does not acquire more publication slots until release accepted. Publication generation cannot change until release consumed. Reserved gate latches must not require this queue to be empty. Other control queues cannot free publication memory. No blocking on a full queue, no use of reclaimed slot by worker.

## 6. Authority connection and control

A new engine epoch is not a new authority. Authority incarnation changes only when integration authority actually restarts/rebinds. Only one authenticated link has mutable grant at a time.

ON authority_attach(candidate):
    close new dispatch gate
    increment link generation, invalidate old ingress/resume permissions
    require durable authority identity, request mappings and current session
    reconcile local records, retired watermark, critical event gaps
    require candidate prove sole authority ownership
    wait for context owner to observe closure fence
    grant current link generation and resume revision only after reconciliation
    reject old connection control messages even if their session matches

A terminal receipt or event may arrive from an older invocation, but is published by current runtime through current authenticated transport with its original execution identity. Do not treat valid old evidence as new authority permission. ACK requires current authorised link plus exact original channel, execution key, receipt version and disposition. Old link cannot retire a record after reconnect. If two authority processes race, no second grant until incumbent fenced and journal ownership proven. N03/N05 define durable lock and handshake; unavailable proof means stay closed.



Reconnect (N03 defines transport encoding, auth and journal protocol):
    1. Close mutable admission and dispatch on link loss; continue allowed verification.
    2. Authenticate peer, verify protocol and exact session/generation; compare authority incarnation.
    3. Exchange per-channel NextExpectedSequence, RetiredThrough, live receipt versions,
       event watermarks, gap revisions, capability manifest revision.
    4. Authority reconciles immutable RequestKey mappings and any queued/invoked/uncertain records.
    5. Transfer missing evidence or explicitly record unrecoverable gaps.
    6. Authority authorizes resume for reconciled scopes using current session/manifest.
    7. Transition ONLINE; resume existing queues, no new bootstrap.

Queued ingress frames from old link incarnation must be discarded or revalidated; they cannot bypass the resume gate. An already admitted record remains bound to the original request; authority may explicitly cancel only if local phase proves not invoked. If authority has lost durable intent/sequence mapping or runtime generation differs, do not reconstruct mutations from guesses; require reconciliation or hold. Old mission evidence never becomes new mission state merely because the same persistent airframe exists.

Control cannot depend on command capacity or the success of a native command. Separate channels:
- Atomic/latching gates: safety revoke, closure, link fence, fault escalation. Restrictive updates only from authorised owner, visible before next grant; no full command queue dependency.
- Reserved control ingress: exact receipt/event ACK, cancellation, resume, snapshot/gap reconciliation, publication release (local worker channel separate from authenticated network input).
- Ordinary ingress: bounded typed requests.
- Output control: fixed per-channel status/watermark/gap/health mailboxes, plus bounded control replies; latest state can supersede previous status, not terminal evidence.

Authority never sends an unauthorised skip. Each sequence assigned durably is either submitted as original immutable request or as authenticated WITHDRAW_UNINVOKED for that exact request key/digest/sequence. The latter is a control disposition, not a mutation. It consumes sequence only if it is the next expected and a normal record/receipt slot is reserved; record immediately becomes NOT_APPLIED with InvocationBoundaryCrossed=false. If already admitted, cancellation allowed only QUEUED or VALIDATED with no grant; terminal returns existing receipt; INVOKING/VERIFYING returns TOO_LATE. If old sequence retired, return retired watermark, not a new cancellation claim. Out-of-order withdrawal returns expected sequence. An authority must not change a request digest to skip the sequence. Withdrawing an unsubmitted intent cannot jump an unadmitted earlier sequence. Admitted but unresolved earlier records may remain pinned; retirement stays contiguous. If capacity full, control ACKs can still reclaim slots; withdrawal retries under bounded backoff. If durable mapping missing, fence stream and reconcile, never fabricate sequence advance.



ACK/control messages must be authenticated on the current authorised link even for archived-session records. The engine does not own this link. Link loss closes new dispatch but allows permitted verification. No concurrent fallback dispatcher.

## 7. Admission and request states

Each context owns an independent ordered dispatch stream. The authority sends in ascending sequence order per stream; no requirement for global ordering across contexts. An authenticated authority is trusted to preserve its immutable RequestKey mapping durably. Local sequence protection is not a substitute for that authority invariant. No secondary command sender.

TYPE StreamState = (
    NextExpectedSequence = 1,
    RetiredThrough = 0,
    LiveRecords[capacity],
    ReadyBitmap,
    FaultLatch
)

Transport acceptance means bytes arrived; admission acceptance means the native context owns a record. Only the context owner may mutate StreamState. Incoming staging full -> BUSY_NOT_ACCEPTED; authority retains intent. Owner processes ingress during permitted tick; never wait on network. Frame rejected for authentication, bad envelope or wrong session does not advance the stream. A valid envelope with unsupported operation or invalid business parameters is admitted then terminally rejected, consuming its sequence so it cannot stall all later valid work.

FUNCTION admit(frame, state):
    require context lease current
    IF envelope invalid OR session mismatch:
        return BAD_ENVELOPE_OR_STALE_SESSION
    n = frame.ExecutionKey.DispatchSequence
    IF n <= state.RetiredThrough:
        return RETIRED_SEQUENCE_NO_INVOKE(n, state.RetiredThrough)
    IF n < state.NextExpectedSequence:
        record = state.LiveRecords.lookup(n)
        IF record missing:
            latch INTERNAL_INVARIANT_FAULT; hold mutations
            return HELD
        IF record.RequestKey != frame.RequestKey OR record.digest != frame.digest:
            latch ID_CONFLICT; hold affected stream
            return ID_CONFLICT
        IF authenticated withdrawal AND current authorised control link:
            IF record.phase in {QUEUED, VALIDATED} AND not record.InvocationBoundaryCrossed:
                transition NOT_APPLIED; clear ready bit; publish receipt
            ELSE IF record.phase in {INVOKING, VERIFYING}: return TOO_LATE
        return CURRENT_RECEIPT(record)
    IF n > state.NextExpectedSequence:
        return SEQUENCE_GAP(expected=state.NextExpectedSequence)
    IF live RequestKey already bound to different sequence:
        latch ID_CONFLICT; return ID_CONFLICT
    IF link not ONLINE OR (ordinary request AND gate disallows admission):
        return DEFERRED_NOT_ACCEPTED
    require current authorised link and exact frame type (ordinary or withdrawal)
    IF cannot reserve record + payload slot + receipt mailbox + ready bitmap entry:
        return BUSY_NOT_ACCEPTED
    atomically within single context ownership:
        record = new record(version=1, invocation=false)
        IF authenticated withdrawal: phase=NOT_APPLIED
        ELSE IF definitive bounded rejection: phase=REJECTED
        ELSE: phase=QUEUED; mark ready bitmap slot
        insert record at n
        NextExpectedSequence = checked_increment(n)
    publish current receipt state
    return ADMITTED(n)

A duplicate in staging is harmless; it reaches admit twice but only one record is inserted. Queue admission and dedup insertion are a single owner operation; no interval exists where a record is enqueued but absent from dedup. Retired sequences are permanently non-executable within the generation, including a changed digest; report retired status, not a fabricated success or recovered exact receipt. Authority retrieves exact receipt from its durable journal.



Withdrawal uses the same sequence/key/digest checks and reserved record capacity, but requires authorised control permission rather than ordinary work permission. Existing QUEUED/VALIDATED can cancel before grant; INVOKING/VERIFYING returns TOO_LATE. An oversized body may consume a sequence only if authenticated identity/digest can be validated and a bounded terminal rejection reserved. Invalid envelope/auth cannot consume sequence; reconcile or withdraw exact assigned intent. No guessed skip.

| Current | Trigger | Next | Native mutation allowed? |
|---|---|---|---|
| absent | valid admission and all slots reserved | QUEUED v1 | no |
| absent | authenticated withdrawal with capacity | NOT_APPLIED v1 | no |
| absent | authenticated bounded rejection with capacity | REJECTED v1 | no |
| QUEUED | capability/role/schema/identity invalid | REJECTED | no |
| QUEUED | valid prechecks, current context and online | VALIDATED | no |
| QUEUED or VALIDATED | explicit cancellation before invocation | NOT_APPLIED | no |
| VALIDATED | definitive pre-invocation failure; temporary gates defer | NOT_APPLIED | no |
| VALIDATED | final guard succeeds, mark intent | INVOKING | one invocation |
| INVOKING | native returns proof meeting operation contract | VERIFIED | no further invocation |
| INVOKING | native result needs readback | VERIFYING | no further invocation |
| INVOKING | error or ambiguous effect | UNCERTAIN | no further invocation |
| VERIFYING | evidence proves operation effect | VERIFIED | no |
| VERIFYING | evidence proves no effect under operation contract | NOT_APPLIED | no |
| VERIFYING | deadline, contradictory or inaccessible evidence | UNCERTAIN | no |
| terminal | matching durable disposition ACK | terminal acked | no |
| terminal acked at head, publication FREE, evidence dispositioned | retired; no live record | no |

All other transitions invalid. Receipt content/phase changes increment ReceiptVersion; matching durable ACK and physical retirement are local bookkeeping and do not change the acknowledged terminal version. No terminal->queued or invoking->validated. Every verification is read-only; a retry mutation, if justified, is a separate authority request. A native API return of false/nil or Lua exception after invocation boundary is not proof of no effect. If link drops before invocation, retain queued/validated records without effect until resync (or explicit cancellation/closure); no implied expiration. If link drops after boundary, complete readback where permitted. State changes and receipt publication do not require a socket round trip.

## 8. Single native invocation and verification

FUNCTION validate_step(record):
    require current context, exact session, phase QUEUED
    validate registry-owned class, schema, capability, role, identity, bounded scope
    if definitive invalid: REJECTED
    else if transient dependency/gate/capacity unavailable: defer
    else: VALIDATED

FUNCTION invoke_once(record):
    require context owner, phase VALIDATED, invocation flag false
    recheck identity, registry class, capability, dependency and scope
    if definitive pre-invocation failure: NOT_APPLIED
    if temporary permission/conflict/capacity failure: defer
    require current session, authority link/resume revision, lifecycle and independent safety permit
    reserve bounded receipt and evidence capacity
    require available group-mutation epoch if applicable
    at local grant linearisation point:
        mark invocation flag and INVOKING
        remove ready bit; consume group epoch if applicable
    enter non-reentrant guard
    call existing shared native manager once
    leave guard on return; retain original generation
    if contract proves effect: VERIFIED
    else if ambiguous native result/error: UNCERTAIN
    else: VERIFYING; schedule bounded readback
    release transient resources, not outstanding evidence reservation

FUNCTION verify_step(record):
    require VERIFYING, valid original context and permitted essential readback
    if verifier proves effect: VERIFIED
    else if verifier proves non-effect: NOT_APPLIED
    else if model deadline reached or evidence contradictory: UNCERTAIN
    else advance due time strictly beyond current model timestamp
    never repeat mutation

A native error/false return is not proof of non-effect. Restrictive change before grant denies it; after grant the one invocation may finish. No distributed atomicity, blocking lock across native call, nested mutation, or replay after runtime loss. If local fence cannot be safely implemented with supported native threading, disable route. Group guard covers attempts even on error. Registry class is immutable; ESSENTIAL only bounded reads, existing verification, evidence, checkpoint/close control. No new spawns, replenishment, tasks or ordinary restore under essential permission.

Queue order is FIFO admission, not a requirement to execute an unrelated operation behind an indefinitely blocked request. Initial ready scheduler scans at most 8 records per visit, using rotating cursor; does not reorder operations sharing an effect scope or bypass an explicitly declared dependency. A blocked record remains owned, with reason and next eligibility time. Unknown scope is GLOBAL, conservative. Authority owns durable resources/dependencies; native owner additionally checks current identity and conflicting unresolved effects immediately before invocation. Independent eligible request can proceed if no older unresolved overlapping mutation, no dependencies missing, and all gates permit it. Scope conflict holds until verified terminal disposition or authority explicitly resolves uncertainty. Local terminal UNCERTAIN still holds its scope until durable authority reconciliation; after local record retirement, authority supplies held-scope projection in resume/gate messages. Unknown projection => hold all affected writes.



Effective grant = lifecycle gate AND link generation AND authority scope permission AND native capability AND current independent HostGuard permission. Scope may be individual stable entity, airfield, warehouse, bounded set or GLOBAL. Unknown scope => GLOBAL. Authority holds unresolved effect scopes even after local receipt retirement; local native gate retains bounded projection. If projection omitted, stale, incompatible or too large to represent, close mutable admission for affected context rather than drop holds. Clearing a fault requires matching generation/revision, verified reconciliation or durable unresolved disposition AND updated held-scope projection. A durable unresolved hold can clear an event-loss latch only if its mutation scope remains denied. Older receipt/event/ACK never clears newer fault. If two contexts share a scope, authority serializes and grants only after prior durable disposition; native mission owner retains local identity check. No native lock held across calls.

Battery restriction is independent of thermal state. HostGuard sends power-generation and safety-class permission in session-bound short leases. DC hint or unknown power revokes normal/optional permits immediately at guard; delivery latency and 3-second receiver expiry are measured separately, not claimed instantaneous across processes. Already granted native call may finish; no later grant after receiver observes revocation/expiry. Engine/authority restart does not mint a valid independent permission; guard restart requires fresh challenge, preflight and current power proof. Stop latch persists in guard/supervisor and durable state where possible; after process loss require explicit owner restart and stable AC rather than assume previous session safe. Battery drain stop admits only bounded essential reconciliation/checkpoint/close, never new planning/spawns or optional telemetry. Native model progression stops on actual mission stop, not on permission revocation; do not claim paused/closed until observed. No policy-driven destruction of live units. See N02A-H for current lease/timing semantics.

## 9. Receipt ACK and retirement

FUNCTION accept_disposition_ack(ack):
    require current authenticated link and exact original channel
    if sequence already retired: return watermark; no effect
    require exact sequence, RequestKey, digest and terminal receipt version
    require durable final disposition and evidence committed or explicitly unresolved
    UNCERTAIN requires durable unresolved scope hold
    mark DurableDispositionAck; schedule reclaim_step

FUNCTION reclaim_step(stream):
    inspect only record at RetiredThrough+1
    if absent/not terminal/not durably acked: EMPTY
    if publication not FREE OR callback/consumer reference remains: DEFERRED
    if record evidence not dispositioned: DEFERRED
    release record-owned storage and indexes
    increment RetiredThrough exactly once; publish watermark
    return PROGRESS

This is the only watermark-advancing path. No batch retirement, forced release, TTL/LRU or reuse before owner observes release. Event ring ACK and reader release are independent of receipt ACK. Terminal state immutable; subsequent reconciliation separate. Authority retains durable RequestKey mapping and unresolved scopes across generations. Unrecoverable history is explicitly gapped and held, never treated as a clean start. No new mutable binding if pinned storage or history metadata cannot fit.

## 10. Event and observation semantics

Each producer has its own monotonic sequence (no invented total order between GameGUI and mission events). Reserve sequence before capture. A dropped event consumes its sequence. Critical ring may not overwrite unread data; a separate fault latch records first/last lost sequence and affected scope. Scope unknown => entire producer stream affected. The interval is a conservative incomplete range, not a claim every sequence within it was lost.

ON event_capture(raw):
    require current producer lease
    sequence = checked_increment(last_event_sequence)
    copy bounded scalar data while native handles valid
    IF valid copy AND ring slot available:
        publish immutable event(sequence)
    ELSE:
        widen fault interval to include sequence
        increment FaultRevision
        hold affected mutable dispatch
    return

Fault latch is owned by producer, copied through a reserved control mailbox. Only clear after authority acknowledges exact revision/range AND reconciliation or durable unresolved hold is recorded. If a second loss occurs after publication, revision increments; old ACK cannot clear newer gap. Producer retries latest marker until acknowledged. Event ring entry retired only after authority durable event ACK or explicit authority disposition of gap, never on transport ACK. For cross-producer correlation, use session/entity IDs and model timestamps; equal or out-of-order timestamps do not prove order. The authority applies entity lifecycle and receipts under their own evidence contracts.



Critical event slots require both durable disposition and local reader release before reuse. Fault clear also requires current held-scope projection. Telemetry coalescing only for replaceable observations. Each producer owns counter and ring; concurrent callbacks require separately owned proven handoff or affected route disabled.

## 11. Scheduler and watchdogs

Work lanes remain rotating ingress/control, verification, ready requests, observations. Reserve bounded priority for safety and closure; no normal or optional operation may run before current power/safety/fault/closure gate is evaluated. No recurring high-priority work can monopolize a callback: process at most one bounded control notice per lane visit plus constant-time gate snapshot; apply stop latch immediately, process cleanup incrementally.

Ready lane maintains fixed 256-slot occupancy bitmap, rotating scan cursor and bounded per-record dependency/scope metadata. A visit checks at most 8 occupied or empty slots (not 8 complete unbounded traversals); advances cursor for every checked slot even if none eligible. Scan exhaustion is PROGRESS_NO_CALL, not EMPTY, because later records may be eligible. Count it as a step. Empty bitmap is EMPTY. With 256 slots and persistent lane eligibility, any fixed slot gets examined within 32 ready-lane visits, absent rehost/closure. This is a visit bound not a wall-clock/native execution guarantee. If dependency changes during scan, reevaluate on next visit; before actual invocation recheck all guards. Older overlapping unresolved effects remain fences; use bounded scope indexes or conservative global hold, no O(N^2) scan inside callback. Exact index layout belongs to N02B operation schemas; until defined, global serialization is permitted conservative fallback, not a gameplay quota.

FUNCTION ready_lane_step():
    IF ready_bitmap empty: return EMPTY
    FOR at most 8 slot checks:
        slot = next_cursor_slot()
        IF not occupied OR not queued_or_validated: continue
        IF not current permission OR dependency unresolved: continue
        IF effect_scope not known free: continue
        IF operation-specific preconditions not yet validated: validate_step; return PROGRESS
        invoke_once using current gates
        return PROGRESS
    return PROGRESS_NO_CALL

Verification due-time ordered with stable tie-break; one outstanding job per record. After each readback advance due time, do not requeue same model timestamp indefinitely. Bounded essential verification remains allowed under restricted safety lease only if context valid and host policy permits. No normal workload allowed under battery/unknown AC. Observation lane distinguishes required diagnostic evidence from optional samples; skip disabled subscriptions rather than accumulate missed intervals. Critical event capture stays independent.

If a single native call exceeds budget, log actual elapsed time and defer. If native context stops invoking callbacks, guard continues using real clock, authority flags stale observations, no optimistic grants. Do not promise preemption. Measure actual callback cadence before selecting wall-clock latency SLO; 1 ms/8 steps remain provisional.

FUNCTION permitted_context_tick(lease):
    require valid owner/cleanup lease; reject ordinary re-entry
    start=monotonic_now(); steps=0
    observe restrictive latches before any grant
    while steps < 8 and elapsed < 1000 us:
        choose one eligible maintenance or rotating-lane step
        perform bounded step; count publication/reclaim/cleanup too
        increment steps; stop after bounded empty checks
    record duration/overrun; return without waiting

Four rotating lanes: ingress/staging, verification, ready, observations. Maintenance rotates reserved control, publication release, publication, reclaim and closure. Alternate maintenance and regular lanes when both eligible; preserve cursor across callbacks, including when only one step fits. If two steps fit, each class gets a turn. Safety/closure latches always checked before grants independent of queue capacity. Scan exhaustion counts as progress step; no unbounded loop. During closure only eligible cleanup/control/publication/verification; conditional fairness only if callbacks return and budget permits. No per-frame full census or catch-up storm.

TYPE HeldReason = (kind, first_monotonic_us, last_progress_us, affected_scope, last_evidence, next_action)
TYPE WorkProgress = ACTIVE | DEFERRED | HELD | TERMINAL

Proposed diagnostic deadlines, not physical-effect timeouts:
- No adapter callback heartbeat for 5 real s while mission expected advancing -> CALLBACK_STALE; close new mutations for affected context; authority/guard independently observe. Paused model distinguished using valid pause/session telemetry; if unknown, fail closed. Missing callback alone does not prove loss.
- QUEUED or VALIDATED with no progress for 10 real s -> report held reason and age; never silently cancel or refund. If authority explicitly cancels before invocation, terminal NOT_APPLIED.
- VERIFYING uses operation model deadline plus bounded readback attempts. On model deadline -> UNCERTAIN if proof absent. If no model progress or valid context for 30 real s -> report stalled verification; do not fabricate model-time expiration. If session closes, reconcile as UNCERTAIN as appropriate.
- Terminal unacked for 10 real s -> request reconciliation/retransmission using bounded backoff; no eviction. Pinned release for 5 real s -> report worker stalled, stop new admissions in affected arena; no forced release.
- Authority reconnect backoff initial 0.25 s doubling to max 5 s, one attempt outstanding; local timer only. No busy spin. Persistent loss holds mutations; external supervisor decides controlled stop if host safety requires.
- Closure requested -> supervisor uses N02A-H absolute stop deadlines, not simulation time; native cleanup bounded but cannot block external closure. If no authorised termination path, state MANUAL_STOP_REQUIRED stays explicit; do not report stopped until process handle confirms exit.

FUNCTION watchdog_tick(now):
    for bounded rotating monitored record/stream group:
        compute elapsed using local monotonic clock
        if deadline reached AND no current reason:
            latch diagnostic hold or request recovery
        if existing hold: preserve first timestamp; update evidence only
    publish host-only status independent of worker
    never issue native call from watchdog thread

Watchdog observations cannot move an invoked request to NOT_APPLIED. Uncertainty is durable authority hold separate from immutable terminal local receipt. Clearing holds requires exact evidence/revision per section 8. Safety and shutdown are stricter than liveness; no timeout grants permission automatically. Candidate values subject to benchmarking. Use latest valid model timestamp to establish group-mutation tick: advancing model time produces one scheduler epoch in owned mission callback; repeated timestamp or wall tick alone produces none. The guard applies to attempted add/remove, even on error. First eligible advancing epoch may permit one attempt; no catch-up quota after pause.

## 12. Existing constraints and instrumentation

- Aircraft registration: existing default settling 10 model seconds, deadline 40; retirement requires continuous absence 4 seconds; values are current source baseline, subject to later review, not new tuning. Do not inspect fresh return handles. Only native group/unit identity and no player can establish AI registration. Multi-unit formation must not be deleted as one aircraft.
- Native runway direction observed separately from requested. Do not enable clearance override, exact runway assignment or taxi route unless locally proven. Silent ATC does not bypass occupancy. Preserve physical collision/damage.
- Warehouse: supported item IDs only, verify readback; restore once, not each observation. Partial effect stays uncertain; no second ledger.
- Airfield resolution: exact name or unique geometry match; ambiguous alias held.
- Preserve sensor/host telemetry separation. No full-census enemy intelligence leakage.
- Existing observer startup exception remains; never require model clock to advance by preventing all slots.
- Current hook file transport and legacy Lua are fallback/control, not concurrent active dispatch paths. Migration needs one active transport and one native request registry per session.

Record per operation: accepted/rejected/invoked/verified/uncertain counts; queue age and high-water; native call duration and overrun; verification latency (model and monotonic separately); drops/coalesces/gap intervals; connection changes; context, session and build IDs; latest reason. No expensive synchronous log output in callbacks. Aggregate distributions externally. Log identities and counts, never raw pointers or arbitrary Lua. Diagnostic views distinguish bridge health from mission READY and engine status.

## 13. Downstream obligations and readiness

| Gate | Required contract/proof | Default until satisfied |
|---|---|---|
| N02B | full operation/caller inventory, identity, context, scope, class, verifier, bounded payload/evidence/work | production capability unavailable |
| N03 | loader/ABI, callback/thread ownership, transport framing/auth, sole authority fencing, exact ACK/release/reconnect | existing path separate, no dual dispatch |
| N04 | startup observer, one READY authority, restore-only operations, hook lifecycle | no new playable admission path |
| N05 | durable sequence/RequestKey mapping, ledger ownership, reservations, evidence/disposition atomicity, unresolved scopes, checkpoint | no ledger cutover or blind replay |
| N06–N08 | concrete operation contracts fit measured budget | no implicit capability |
| N10 | offline fixtures, C++ layout, isolated native tests, unchanged clients, host sensor/preflight/stop verification | no playable release or unattended tests |

P1–P4 and P5 local design consolidation complete at paper level only. Ready for downstream specification, not production implementation. Owner approval of full pseudocode programme and all relevant proof gates required. No ATC override, loader/threading or hardware safety capability claimed. Revision 6 removes competing retirement loops, invocation paths and cleanup/scheduling rules. If downstream contracts conflict, revise baseline and fixtures together. 32 MiB/1 ms and watchdog thresholds remain provisional.

## 14. Reference fixtures (not executed)

| ID | Input | Expected |
|---|---|---|
| F01 | same bootstrap called twice | one registration, one scheduler, unchanged build ID |
| F02 | new session S2 receives S1 request | STALE_SESSION; zero calls |
| F03 | operation from wrong Lua context | reject; zero calls |
| F04 | unsupported clearance operation | UNSUPPORTED; no effect |
| F05 | duplicate same ID/digest after VERIFIED | same receipt; invocation count 1 |
| F06 | same ID/different digest | ID_CONFLICT; count unchanged |
| F07 | native call returns success, readback pending | VERIFYING, no ledger credit |
| F08 | Lua error after potential native mutation | UNCERTAIN, no automatic replay |
| F09 | native identity differs before retirement | reject; no removal |
| F10 | native death event during registered retirement | buffered evidence linked to retirement; no automatic casualty |
| F11 | inbound queue full before accept | BUSY_NOT_ACCEPTED, no invocation |
| F12 | critical ring overflow | explicit gap marker and affected mutations held |
| F13 | position updates 1,2,3; death between 2 and 3 | latest replaceable position plus retained death, no resurrection |
| F14 | model clock paused; verification timeout in model seconds | deadline does not advance; wall link timeout still works |
| F15 | one native call exceeds soft tick budget | measure overrun, no further new calls that tick |
| F16 | worker E1 -> E2, authority link alive | no session change or native reinitialization |
| F17 | authority link dropped during verification | native task remains; evidence buffered or gap explicitly marked |
| F18 | DLL crashes after invocation intent | hold request uncertain; require reconcile, no blind replay |
| F19 | duplicate slot callback during restoration | existing observer exception retained, no independent READY |
| F20 | capability name found but no proof of effect | UNAVAILABLE for production mutation |
| F21 | stop/rehost while old events outstanding | old session retained until acknowledged; never applied to new session |
| F22 | telemetry coalesced while receipt capacity reserved | receipt retained, no false completion |
| F23 | test request references paid or player object | reject test scope |
| F24 | stale aircraft unit/group identity and matching name | reject; no removal |
| F25 | unverified DLL unload during active mission | require DCS restart; no hot-unload attempt |
| F26 | duplicate seq1 before admission/execution | one record, one ready bitmap entry, <=1 invocation |
| F27 | same live sequence, different digest | ID_CONFLICT; stream held |
| F28 | duplicate sequence <= RetiredThrough | RETIRED_SEQUENCE_NO_INVOKE |
| F29 | seq6 arrives when expected=5 | SEQUENCE_GAP(5); no advance |
| F30 | capacity full on exact next sequence | BUSY_NOT_ACCEPTED; sequence unchanged |
| F31 | valid envelope unsupported op | admitted then REJECTED; sequence consumed |
| F32 | ack terminal v4 with v3 | refuse retirement |
| F33 | ACK seq2 before seq1 | both pinned until contiguous ACK |
| F34 | UNCERTAIN ACK without durable hold | refuse retirement |
| F35 | valid new request tries same live RequestKey with new seq | conflict; no invocation |
| F36 | 256 live records, 257th request | backpressure, no overwrite or gameplay asset deletion |
| F37 | event gap rev2 after rev1 sent | ACK rev1 cannot clear rev2 |
| F38 | telemetry table full | incomplete coverage, critical evidence preserved |
| F39 | all four lanes eligible, eight short steps | exactly two visits per lane |
| F40 | only one step fits per callback | rotating cursor, four eligible steps reach all lanes |
| F41 | reentrant birth during native invocation | copy event; zero nested mutation |
| F42 | stale callback after generation change | no native work |
| F43 | incoming frame from old link after reconnect | discard/revalidate; no bypass |
| F44 | same request after runtime loss | no re-execution; authority reconciliation |
| F45 | model time decreases inside session | clock fault; no timer reset |
| F46 | sequence counter would overflow | explicit fault; no wrap/reuse |
| F47 | receipt mailbox consumer still reading | no overwrite; defer publication |
| F48 | oversized command or evidence before invocation | reject/defer; zero partial effect |
| F49 | archive full and no loss marker capacity | HISTORY_INCOMPLETE, mutations closed |
| F50 | group addition already attempted same tick | second group mutation deferred |
| F51 | 2 context pools plus shared arenas | 33,554,432 bytes bridge-owned arena target |
| F52 | link lost just after final invocation guard | possible invocation, reconcile; no false cancellation |
| F53 | terminal receipt supersedes intermediate status | final version + boundary/evidence sufficient; authority no invented intermediate history |
| F54 | critical event reference missing due to gap | cannot verify using reference alone |
| F55 | same model timestamp repeated | permitted; no fake model progress |
| F56 | mission closes while native call active | no new grant; original generation pinned; result attributed only to original |
| F57 | close before invocation grant | NOT_APPLIED when proven not invoked |
| F58 | environment lost before active return | authority holds UNCERTAIN, no replay |
| F59 | new authority attaches while old connection alive | no simultaneous grants; fenced before resume |
| F60 | old authority sends terminal ACK after fencing | reject; record remains pinned |
| F61 | old invocation evidence after reconnect | forward under original identity, dedup once |
| F62 | consumer still reading while terminal ACK arrives | no physical reuse or retired-watermark advance past pinned head |
| F63 | delayed release for old slot generation | no effect on current slot |
| F64 | archive full while active old consumer holds arena | no new mutable session; no overwrite |
| F65 | blocked A, unrelated eligible B in scan window | B may proceed if all gates pass |
| F66 | blocked A and B shares effect scope | B held |
| F67 | retired UNCERTAIN scope still unresolved | later overlapping write held by authority/native gate |
| F68 | expired HostGuard lease | no new normal/optional grant, essential reconciliation allowed |
| F69 | guard revokes immediately after grant | already-granted call may finish, no new grants |
| F70 | same request after old-generation teardown | no invocation in new generation |
| F71 | close while consumer reading old terminal receipt | retain evidence; no cross-generation use |
| F72 | unknown ownership or conflict scope | conservative hold, not optimistic admission |
| F73 | publication PUBLISHED, owner has newer receipt | immutable published bytes unchanged; latest local dirty |
| F74 | worker release then link fails before durable ACK | terminal local retained; republish on resync |
| F75 | ACK while publication still PUBLISHED | no slot reuse/retirement |
| F76 | receipt and referenced event have separate ACKs | reclaim only independently eligible storage |
| F77 | input exceeds 11,264-byte payload partition | explicit rejection/defer; no hidden heap fallback |
| F78 | 8 checked slots blocked, slot 9 eligible | scan progresses; later visit finds slot 9 |
| F79 | 256 slots, only last eligible | examined within 32 ready visits |
| F80 | newer overlapping write behind blocked predecessor | hold until predecessor resolved |
| F81 | fault reconciled as unresolved durable hold | scope remains denied after latch cleared |
| F82 | held-scope projection too large | fail closed, not truncated permission |
| F83 | cross-context shared scope requested twice | authority grants one; no independent second mutation |
| F84 | DC permission revocation received while ready request queued | no new normal native grant |
| F85 | guard link silent, last lease expires | normal/optional denied, bounded essential only |
| F86 | new engine claims AC permission while guard says DC | reject; no change to independent gate |
| F87 | stop requested, native call in flight | finish if returns; preserve receipt, no subsequent grants |
| F88 | recurring optional samples missed during battery stop | no catch-up backlog |
| F89 | old power generation/lease replay | rejected |
| F90 | process restart loses stop latch | require manual restart and stable AC preflight, never auto-launch |
| F91 | 256 records and ordinary ingress full, terminal ACK arrives | reserved control path accepts ACK; reclaim progresses |
| F92 | control ingress full while guard revokes | independent restrictive latch observed before next grant |
| F93 | owner closure while queued records remain | cleanup lease permits bounded NOT_APPLIED dispositions; no new invocation |
| F94 | closure and native context invalidated | no native cleanup calls; external unresolved hold |
| F95 | authority withdraws next assigned but unsent sequence | exact digest/key tombstone consumes sequence, no native call |
| F96 | cancellation races already granted invocation | TOO_LATE, no fabricated non-effect |
| F97 | withdrawal arrives ahead of expected sequence | sequence gap; no skip |
| F98 | record slot reused for seq257 after seq1 retired | exact sequence/generation check; seq1 cannot execute |
| F99 | 64 control entries and release queue full | bounded backpressure; no publication reuse |
| F100 | terminal ACK head of 256 acked records | one bounded reclaim per step; no unbounded loop |
| F101 | normal caller labels spawn ESSENTIAL | class taken from registry; denied on battery |
| F102 | restoration required before READY under valid AC | only restore allowlist can execute; no normal campaign grants |
| F103 | restoration while DC/unknown power | no load-increasing restore grant |
| F104 | repeated model timestamp with group mutation pending | no second group attempt from repeated time |
| F105 | queued request stalled 10 s | visible held reason, no automatic refund |
| F106 | model clock paused 30 s during verification | stalled status; no model-time expiration fabricated |
| F107 | pinned release 5 s | admissions held; storage not force-freed |
| F108 | malicious/invalid scope projection over limit | GLOBAL hold; never truncated scope permission |
| F109 | valid control ACK flood, only one step fits | nonurgent alternation with rotating lane; safety first |
| F110 | no callback for 5 s and unknown pause state | stale, affected mutations closed; no native call from watchdog |
| F111 | shutdown requested twice | first timestamp retained; deadline never extended |
| F112 | close requested with old arena pinned and archive full | refuse new mutable session; exact blocker visible |
| F113 | per-context reserve allocation arithmetic | exactly 1,048,576 B, total arena unchanged |
| F114 | authority reconnect loses assigned sequence mapping | fence, no guessed sequence reset |
| F115 | old safety lease arriving after newer restrictive revision | reject; no normal grant |
| F116 | critical safety stop while callback blocked | external supervisor requests owned-process close; no callback dependency |
| F117 | ACK head with 255 later ACKed records | one reclaim per step |
| F118 | oversized body with authenticated identity | bounded terminal rejection or BUSY; no call |
| F119 | malformed identity/digest | no sequence advance |
| F120 | publication RELEASED not yet processed | no reclaim until FREE |
| F121 | all maintenance and regular lanes eligible | conditional rotating progress |
| F122 | next withdrawal during restricted ordinary work | authorised control disposition only; no native call |
| F123 | restrictive update after grant | at most already granted call; next denied |
| F124 | archived ACK from fenced link | rejected |
| F125 | operation missing bounded verifier/effect contract | production capability disabled |

## 15. Worked traces (not executed)

T01 Duplicate before invocation:
  start expected=1, retired=0; receive seq1 R digest A twice.
  first -> admitted v1; expected=2; one ready bitmap entry; second -> same QUEUED v1.
  invoke once -> VALIDATED v2, INVOKING v3, VERIFYING v4, VERIFIED v5.
  authority durable ACK(v5) plus owner-observed publication release -> one reclaim step, retired=1, no live record.
  receive seq1 again -> RETIRED_SEQUENCE_NO_INVOKE. Invocation count=1.

T02 Out-of-order and backpressure:
  expected=5; receive seq6 -> SEQUENCE_GAP(5); expected stays 5.
  seq5 with no free slot -> BUSY_NOT_ACCEPTED; expected stays 5.
  after release, seq5 admitted -> expected=6. seq6 admitted next -> expected=7.
  No accepted record or native effect from first two failed submissions.

T03 Out-of-order receipt ACK:
  seq1 and seq2 terminal; ACK seq2 first -> retired=0, both records pinned.
  ACK seq1 -> both eligible; separate bounded reclaim steps advance retired to 1 then 2 only after each publication is FREE and evidence dispositioned.
  Duplicate seq2 -> retired status; no execution.

T04 Fault revision race:
  lose event 101 -> gap revision 1 [101,101].
  send marker; lose event 103 -> revision 2 [101,103].
  ACK revision 1 -> does not clear. ACK revision 2 + reconcile -> clear.
  Event 102 if present still delivered; range expresses incomplete coverage.

T05 Native interruption:
  R invocation boundary crossed; DCS crashes before result.
  Authority knows intent but not effect; R unresolved, reservation held.
  new generation cannot execute R. Reconcile native/session outcome via N05.
  Only separately authorised fresh request if non-effect established.

T06 Scheduler overrun:
  budget 1000 us; first eligible operation consumes 1350 us.
  record overrun 350 us (excluding additional measured finalization).
  no next step, cursor already advanced. Native call not interrupted.
  next permitted callback begins from next lane.

T07 Link loss and pause:
  native verification deadline model=40 s; last model=20 s; mission paused 60 real s.
  real link health can become OFFLINE; model deadline still 20 s away.
  no automatic retry or new spending; verification resumes on model advance.

T08: R1 in INVOKING, close arrives. Gate closes; R2 queued is NOT_APPLIED once closure processed. R1 returns verified evidence to old session, or becomes UNCERTAIN if native context lost. No R1/R2 effect applied to new session solely on matching persistent ID.
T09: receipt v5 published and leased by consumer; durable ACK arrives. Record remains pinned. Consumer releases matching token; owner reclaims, watermark advances. Duplicate before reclaim returns original receipt, duplicate after reclaim returns RETIRED_SEQUENCE_NO_INVOKE.
T10: authority A loses link; B attaches with correct durable state. Gate closed while B reconciles; late A resume/ACK rejected. B proves ownership, receives current generation permission; accepted pending records continue without duplicate invocation.
T11: thermal protect asserted during active operation. Guard stops new work; in-flight operation can finish, evidence remains valid; essential reconciliation bounded. No new normal work until recovery and valid lease.

T12: slot R publication v4 held by worker; local v5 terminal becomes dirty. ACK cannot reclaim while v4 held. Worker releases v4; owner publishes v5; authority commits matching v5 and required evidence; release + ACK enable reclaim, contiguous watermark advances.
T13: ready slots 1..248 blocked, 249 eligible, scan starts at 1. Each visit checks 8; after 31 visits cursor at 249, visit 32 examines eligible record. No guaranteed native grant if safety/identity changed; blocked overlapping scope never bypassed.
T14: unplug at 80%, positive DC notification; guard revokes lease, receiver gates normal work on delivery/expiry, active R may complete. Authority requests one bounded checkpoint if safe; close DCS on confirmed save or 10 s deadline. Replug before close does not clear stop. Explicit restart after stable AC >=30 s and preflight.

T15: queue saturated, seq1 terminal, control ACK arrives independently. One reclaim frees head, watermark advances; next valid sequence admitted into released slot. No deadlock caused solely by command capacity.
T16: authority assigned seq8 then cancels before dispatch, expected8. Exact withdrawal admitted as NOT_APPLIED, expected9; normal seq9 eligible. If seq8 already invoked, cancellation returns TOO_LATE and reservation retained.
T17: session closing, current invocation outstanding. Normal grant revoked, cleanup lease remains valid for old context only. When result returns, old receipt recorded; if context lost, durable unresolved hold. No new-generation memory reuse before leases released.
T18: power changes during launch/restore. Guard revokes generation; final grant sees closed power gate, no restore mutation. Supervisor follows absolute stop deadline independent of DCS heartbeat.

T19: saturated stream; head ACK and release arrive independently; reclaim_step frees only head; subsequent heads wait for further maintenance visits.
T20: exact next uninvoked intent withdrawn while battery stop denies normal work; authorised control disposition consumes sequence, no native grant.

## 16. Acceptance and change control

F01–F125, T01–T20 are specifications, not executed tests. Inspect each operation for caller, owner, input/output, clocks, preconditions, bounded work, terminal states, evidence, recovery and fixture. No production code or playable release changed. Next: N02B native manager and caller catalogue, not implementation.
