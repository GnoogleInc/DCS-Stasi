# N02A — Level 4 native foundation: pseudocode baseline (revision 1)

15 December 2026. Owner selected Level 4 native plugins as maximum access for now; accept simulator API limitations. Design all subsystems in pseudocode, progressively refine before production code. N02A is an initial draft, not completed N02 or permission to begin implementation.

## 0. Scope and evidence

Read N01, N01B, live integration contract and LEARNED.md. Current baseline main a72d6abd. Inspected current rebuild/StasiDebugHook.lua (startup, onSimulationFrame, typed mission relay), rebuild/lua/aircraft_manager.lua (spawn, registration, retirement, departure, onField), ground_manager.lua (spawn/verify/placement), airfield_resolver.lua (name and geometry resolution), intelligence_manager.lua (unit controller detections), warehouse_catalog.lua (supported items and read-back). Inspected legacy src/mission/campaign/fleet.lua (layout, stillFree, allocate): retain stand geometry/arrival reserves but not immediate readback of fresh native handles. Existing Fleet managers remain single mutation boundaries during migration; no parallel active writer. Full caller inventory and method catalogue remains N02B onward. N01B capability findings remain pending live proof.

Decision: small host-loaded native C++ DLL, external replaceable campaign worker, persistent integration authority, thin stable Lua interfaces. C++ DLL is a design target, not verified installation. Do not modify DCS engine binaries, reverse engineer private interfaces, bypass integrity controls, control AI flight surfaces or assume undocumented ATC overrides. No remote evaluation, arbitrary Lua, generic native pointer access or unrestricted commands. Native plugin can expose its own typed functions; DCS APIs still run on their permitted execution context. Exact loader, Lua ABI, transport and threading constraints are open.

## 1. Refinement discipline

For every subsystem maintain pass P1 structure, P2 behaviour, P3 exact types/units/transitions, P4 adverse fixtures, P5 implementation readiness. Each pass produces pseudocode, examples, unresolved items and a traceable change log. No real campaign code until owner agrees the reviewed pseudocode baseline. Design may proceed with explicit native proof gates, but unsupported capabilities are disabled. A design gate is not a live verification gate. Stop at current subsystem until reviewed; if a later pass invalidates a previous contract, revise affected upstream/downstream pseudocode and tests together.

FUNCTION review_design(module):
    FOR each exported operation:
        require defined caller, owner, input/output, clock, allowed contexts
        require explicit preconditions, errors, terminal states, recovery
        require evidence definition, idempotency and resource ownership
        require no unresolved placeholder masquerading as a supported API
        require fixture with exact expected observable outcome
    FOR each dependency:
        require referenced contract OR named open native proof gate
    IF contradiction OR undefined behaviour: return NEEDS_REFINEMENT
    IF untested native operation: mark capability UNAVAILABLE_BY_DEFAULT
    return READY_FOR_OWNER_REVIEW

No arbitrary strategic sortie quotas. Queue and time budgets are engineering flow control, not gameplay restrictions. No automatic policy changes in the bridge.

## 2. Ownership and execution contexts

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

## 3. Loading and registration

ON trusted_plugin_bootstrap():
    IF existing runtime: return existing immutable build identity
    validate installed plugin/ABI and local configuration
    IF incompatible: return explicit failure, do not enable mutations
    construct bounded queues, metrics, capability catalogue
    start communication worker (no simulator calls)
    register whitelisted typed Lua binding in supported context
    return build identity

ON server_mission_load_begin():
    mark previous session CLOSING
    revoke previous context leases and reject old pending uninvoked requests
    retain previous session receipts/evidence until authority acknowledges
    clear only session-local handles, caches and registration tokens
    create fresh AdapterGeneration and challenge
    phase = STARTING
    publish lifecycle message
    keep existing observer startup exemption
    do not call mission Lua before model clock permits

ON mission_adapter_bind(challenge, adapter_build, mission_identity):
    require trusted mission bootstrap context and matching current challenge
    IF already bound same identity: return same binding, do not add callbacks
    IF conflicting identity: mark DEGRADED, reject
    obtain session identity from existing startup/session authority
    validate explicit operation registry (section 4)
    register one owned event handler and one owned scheduler
    phase = RESTORING
    publish capability manifest and native readiness evidence

ON native_restore_completed(evidence):
    require verified session, inventory, ownership, startup gates
    use one existing admission authority; no independent DLL READY flag
    phase = READY if admission authority says ready ELSE RESTORING

ON mission_stop():
    phase = CLOSING
    refuse new mutations
    remove or invalidate owned callbacks using supported APIs
    report final evidence without blocking simulator
    detach Lua state bindings before their lifetime ends
    keep unresolved receipts; do not invent a shutdown save
    phase = UNBOUND

ON plugin_shutdown():
    prohibit new requests and callbacks
    signal worker stop; do not wait for network in simulation callback
    join worker only at validated safe host lifecycle boundary
    if unloading safety cannot be proven, require normal DCS exit

Plugin hot unload is not assumed; plan full DCS restart for DLL/bootstrapping changes. Isolated trusted Lua reload only after its own proof gate. External worker replacement does not reload the DLL or reset admission.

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

## 5. Request and event handling

ON transport_receive(bytes):
    decode bounded typed frame using negotiated schema
    validate peer, session and message type
    IF malformed: reject without executing
    IF inbound queue full: signal BUSY_NOT_ACCEPTED; no silent discard
    enqueue owned immutable value
    send transport ack only; never label mutation verified

ON permitted_context_tick(context, now_model, now_monotonic):
    enter context token
    drain critical event copies and pending verification within measured work budget
    WHILE budget remains AND matching queued request exists:
        pop eligible request for this context
        execute_request(request, context)
        check elapsed monotonic time before next call
    sample only due observation subscriptions within remaining budget
    publish immutable snapshots/events/metrics nonblocking
    leave context token

No hard real-time guarantee: one synchronous native call may exceed the soft budget. Record overrun and defer additional work; never interrupt a native call or issue calls concurrently to compensate. Paused model time does not advance native verification deadlines; wall-clock link health continues separately. Budget tuning in N03 after measurement; no per-frame full census. Critical verification cannot starve normal observations forever: separate queues and bounded rotating service; exact fairness policy refined N03.

FUNCTION execute_request(req, context):
    require current context token
    IF wrong session/generation: reject STALE_SESSION, no mutation
    IF request key already in local registry:
        IF digest differs: reject ID_CONFLICT
        ELSE: return last recorded receipt, do not invoke again
    IF !accept_operation(req.op, req.mode): reject UNSUPPORTED
    validate parameters (types, finite ranges, identity and role)
    IF failed: reject INVALID_REQUEST
    IF insufficient receipt capacity OR authority not ready: defer without mutation
    resolve native identities immediately before call
    IF missing/mismatch: reject with exact reason
    record local INVOKING intent before native API call
    publish invocation evidence through reserved receipt capacity
    result = call existing shared native manager on context
    IF precondition failure proven before call: transition NOT_APPLIED
    ELSE IF Lua error OR ambiguous native result: transition UNCERTAIN
    ELSE IF observation sufficient for operation contract: transition VERIFIED
    ELSE: transition VERIFYING; schedule bounded readback
    publish phase/evidence, never infer completion from transport ack

FUNCTION poll_verification(record):
    require current session, identity and operation verifier
    read native evidence at operation's allowed interval
    IF contract proves effect: VERIFIED
    ELSE IF contract proves no effect and no competing mutation: NOT_APPLIED
    ELSE IF deadline passed: UNCERTAIN
    ELSE remain VERIFYING
    notify authority only on meaningful changes
    do not repeat mutation automatically

Durable intent is accepted by authority before native dispatch; local invocation record may be in-memory until event delivery. A DLL/DCS crash between intent and receipt is inherently uncertain. Do not promise exactly-once native execution. Authority applies durable receipt once, reconciles before replay; failed discovery or missing acknowledgement cannot establish absence.

ON native_event_callback(e):
    copy required scalar data while valid; no native object retained
    attach SessionKey, event sequence, model time
    tag pending identity/retirement intent when available
    IF critical ring capacity available: enqueue owned event
    ELSE:
        latch loss interval and affected scope using reserved fault marker
        enter DEGRADED for affected mutations
    return promptly

Coalesce only replaceable telemetry by session + entity + field; never coalesce deaths, births, landing, inventory transaction receipts or slot events. Critical overflow must be explicit even if event details are lost; reserve fault-marker channel, retry until acknowledged, resnapshot and reconcile unresolved records. Cannot reconstruct every lost event; unresolved loss or stock held for review.

## 6. Connection and worker replacement boundary

ON authority_link_lost():
    LinkPhase = OFFLINE
    stop new mutable dispatch from link
    already invoked verification and native tasks continue
    buffer bounded evidence; mark gaps if full
    do not clear mission, ledger, native objects or admission

ON authority_link_reconnect(peer):
    negotiate versions and session
    reject stale session; no replay of old commands
    exchange request/receipt positions and observation watermarks
    resynchronise identities and held uncertain requests
    only then permit new mutations

Engine process never connects to native plugin directly. Engine replacement is managed by integration authority using D153 exclusive epochs. DLL sees the same authority and session; no new bootstrap, native object recreation, or admission reset. Integration-service crash is different from worker restart; recover durable state and reconcile before new dispatch.

## 7. Native management constraints carried forward

- Aircraft registration: existing default settling 10 model seconds, deadline 40; retirement requires continuous absence 4 seconds; values are current source baseline, subject to later review, not new tuning. Do not inspect fresh return handles. Only native group/unit identity and no player can establish AI registration. Multi-unit formation must not be deleted as one aircraft.
- Native runway direction observed separately from requested. Do not enable clearance override, exact runway assignment or taxi route unless locally proven. Silent ATC does not bypass occupancy. Preserve physical collision/damage.
- Warehouse: supported item IDs only, verify readback; restore once, not each observation. Partial effect stays uncertain; no second ledger.
- Airfield resolution: exact name or unique geometry match; ambiguous alias held.
- Preserve sensor/host telemetry separation. No full-census enemy intelligence leakage.
- Existing observer startup exception remains; never require model clock to advance by preventing all slots.
- Current hook file transport and legacy Lua are fallback/control, not concurrent active dispatch paths. Migration needs one active transport and one native request registry per session.

## 8. Instrumentation

Record per operation: accepted/rejected/invoked/verified/uncertain counts; queue age and high-water; native call duration and overrun; verification latency (model and monotonic separately); drops/coalesces/gap intervals; connection changes; context, session and build IDs; latest reason. No expensive synchronous log output in callbacks. Aggregate distributions externally. Log identities and counts, never raw pointers or arbitrary Lua. Diagnostic views distinguish bridge health from mission READY and engine status.

## 9. Reference fixtures (specified, not executed)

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

## 10. Open questions and refinement targets

P1/P2 baseline: boundaries, lifecycle, capabilities, requests and errors now explicit. P3/P4/P5 not complete. Next refinement within N02A: specify exact states/transitions for local receipt registry (including pending queue vs duplicate, bounded tombstones), queue capacity/overflow policy and context fairness, authority handshake and callback sequencing, concrete synthetic traces and schema constraints. Avoid duplicating N03 wire protocol. Native loader ABI, separate Lua contexts, actual callable set, timing limits, DLL lifetime/reload, unchanged-client multiplayer all require local experiments. N02B later inventories all actual callers and formalizes entity/airfield contracts. No gameplay code or playable release changes.
