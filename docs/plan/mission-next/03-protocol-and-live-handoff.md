# N03 · Protocol, transport evaluation and live worker replacement

15 December 2026 · Local design · Baseline d48e829e · No production selection

## 1. Preserve the right process

D153 and [the integration contract](../ai-implementation/09-live-integration.md)
require compatible updates within one native session. Preserve the player
hook, mission adapter, supervisor, authority, immutable requests, holds and
verified event streams. Replace only the planning worker. N02A remains
authoritative for native execution. N05 owns the durable storage engine.

| Source | Retain | Limitation |
|---|---|---|
| rebuild/launch03.py, installed_debug_hook and main | owned hook protection and scoped cleanup | rerunning the whole launcher would change lifetimes during worker replacement |
| rebuild/debug_bridge.py 143–194, 238–247 | exact pending ID, file cleanup and acknowledgement handling | one pending command cannot be treated as a durable parallel queue |
| rebuild/StasiDebugHook.lua 162–196, 235–305 | typed whitelist, server role and bounded reads | half-second polling, separate restore and ordinary input. Ordinary read rejects length ≥4,096. A full new record cannot be stuffed into this line. |
| assembled.lua 2603–2604 and legacy arrival reload | separation of an idle module update from session restart | no general source transport or evaluation endpoint |
| [Reference review](../ai-implementation/10-external-references.md) | compare existing files, local stream and restricted gRPC | integration, licensing, deployment and native tick measurements remain candidate-specific |

Separate lanes connect the authority to the adapter, the worker to the
authority, and Commander to its role-filtered service. Only the authority
can dispatch accepted work. The supervisor owns independent safety leases.
A worker epoch is never a native authority incarnation or a safety token.

## 2. Wire proposal v1

Binary unsigned integers in network byte order. Id128 is 16 opaque bytes.
Counters start at one and never wrap. No transport of pointers, closures,
native handles or executable text. A fixed 160 B prefix is proposed for
the new framed candidates. Existing hook file syntax remains its own
comparison baseline, with no automatic dual dispatch.

| Byte range inclusive | Value |
|---|---|
| 0–3 | ASCII STAS |
| 4–7 | protocol major and minor, two U16 |
| 8–11 | message kind and required flags, two U16 |
| 12–15 | body length U32, excluding prefix |
| 16–47 | campaign ID and mission session ID |
| 48–79 | adapter generation, authority incarnation, link generation and directional frame sequence as four U64 |
| 80–95 | correlation ID, unique in sender link scope |
| 96–127 | SHA-256 of exact body bytes |
| 128–159 | HMAC-SHA-256 over bytes 0–127 followed by body, using direction-specific authenticated link key |

Use a supervised local bootstrap before frames. The launcher must establish
verified peer process ownership and deliver independent per-role, per-link
secrets through protected local handles. Never put them in logs, command
lines, mission archives or browser responses. Bind role, launch identity,
challenge, channel, direction and negotiated protocol to the link key.
Rotate on reconnect, expire old links and require independent guard
permission. An authenticated transport and platform review are prerequisites.
The tag provides no confidentiality. An unavailable secure bootstrap disables
that candidate. Discovery before mission binding belongs to N04 and cannot
dispatch requests. No partial frame can grant work.

| Body kind | Maximum B | Handling |
|---|---:|---|
| HELLO, STATUS, RESUME_PAGE, ACK, WITHDRAW, GAP | 2,048 | separate typed schemas, constrain to smaller reserved local slot or paginate |
| REQUEST | 11,360 | 96 B operation envelope plus at most 11,264 B N02A data |
| RECEIPT | 2,048 | bounded original identity, version and immutable proof references |
| EVENT | 512 | nonreplaceable producer stamp and scoped fact or fault |
| SAMPLE | 256 | replaceable, quality and expiry mandatory |
| BULK | 65,536 | N02A body including job metadata, one credited page |
| WORKER_PROPOSAL | 11,264 | host-only, no native dispatch rights |

Request body offsets 0–15 request ID, 16–23 dispatch sequence, 24–31
manifest revision, 32–35 operation ID, 36–39 schema major and minor,
40 context, 41 requested mode, 42–43 reserved zero, 44–47 payload length,
48–79 immutable request digest, 80–95 reserved zero. Derive CampaignId
and SessionKey from the authenticated prefix for new requests. Never
rewrite an old receipt's identity from this prefix. Each receipt or
archived event includes the original session and execution or event key
inside the body, even on a different current link.

Canonical request digest = SHA-256 of the fixed domain bytes STAS-REQ-1,
campaign ID, mission session ID, adapter generation, request body bytes
0–47 and 80–95, followed by exact canonical payload. Exclude delivery
sequence, link key, worker epoch, retry count and transport correlation.
Same request on a new link therefore has the same execution identity.
Specify payload by registered operation schema, lengths before strings,
valid UTF-8, exact enums, explicit optional fields, zero reserved bits,
sorted unique map keys, finite numeric values with fixed declared units.
Normalise negative zero. Reject duplicate keys, ambiguous variants,
invalid lengths and out-of-range conversions before admission.

    receive(frame):
        validate prefix, negotiated kind, length ceiling and checked sum
        reserve one bounded body credit before reading body
        enforce partial-frame deadline on receiver monotonic clock
        require exact body length and authenticated direction and current link
        verify tag with constant-time comparison, then body digest
        require next exact directional sequence, no wrap or unexpected flags
        validate typed schema and role before touching owner queues
        release transport interest only after bounded handoff or explicit refusal

Malformed framing closes that link and ordinary grants until resynchronised.
A valid REQUEST envelope with an unknown operation enters the N02A ordered
rejection path. Do not confuse it with an unknown frame kind. Frame
sequence is independent of dispatch sequence. An exact logical resend
requires a new transport sequence and the original immutable execution.
Never scan arbitrary trailing data for a new header after corruption.

## 3. Credits, journals and acknowledgement

A maximum framed bulk message is 65,696 B. Reserve prefix and metadata
as well as body against the shared 4 MiB pool. A theoretical 63 full
frames fit before other costs. Do not allocate that many by default.
Use receiver credits expressed in bytes and slots with separate control
capacity. Bulk and optional traffic cannot consume control, stop or
critical-event reservations. A stream with head-of-line blocking needs
independent control progress or must be rejected. Safety never waits for
any of these lanes.

    submit(proposal):
        verify current worker epoch, exact session and dependency versions
        in sole authority transaction:
            deduplicate proposal and reserve verified resources
            persist request ID, original digest, channel and next dispatch sequence
            advance allocator exactly once, record outbox entry
        send when link and receiver capacity permit

    reconcile_outbox(record):
        if exact durable terminal disposition: replay local result only
        if admitted remotely: query original receipt, do not invoke anew
        if exact next assigned record never admitted:
            deliver original envelope or exact authorised WITHDRAW_UNINVOKED
        if remote watermark already retired it: use durable history or hold
        if session changed or evidence unavailable: hold original affected scope

| Signal | Meaning | Still outstanding |
|---|---|---|
| Frame accepted | authenticated bytes transferred | owner admission and execution |
| Native receipt | original owner reports phase and version | verification and authority disposition |
| Durable disposition ACK | exact terminal evidence and outcome committed | local reader releases and contiguous retirement |
| Local token release | one immutable reader finished | all other pins and authority ACK |
| RetiredThrough | owner reclaimed contiguous prefix | no permission to execute old sequence again |

Separate journal positions for each event producer. Acknowledge only
contiguous durable coverage including explicit gap dispositions. Lost
ranges latch their affected scopes. A later complete census may resolve
current membership but cannot invent a missing economic event. Old-session
evidence can settle an old intent under current authentication. It cannot
authorise a new intent. Unknown affected scope closes all conflicting work.
An exact cancellation after invocation returns TOO_LATE and retains holds.

## 4. Reconnect and worker change

    reconnect_authority(candidate):
        fence previous link and close ordinary dispatch
        require exclusive durable writer, new incarnation when authority restarted
        bind current session, role, version, manifest and receiver generations
        exchange per-channel next expected and retired watermarks
        exchange bounded pages of outstanding keys, digest, phase and version
        exchange producer high waters, missing ranges and held-scope projection
        compare immutable snapshot digest and final page counts
        reconcile original outbox and every conflicting scope
        require fresh power lease and current resume revision before reopening

No simultaneous file and socket writers. Lost connection during resume
invalidates the staged view. A restarted authority without a trustworthy
ledger remains read-only. An old writer cannot ACK, cancel or release a
new binding. Exact current reader tokens are local ownership controls,
never accepted directly from a remote frame.

    replace_worker(candidate):
        validate build, major, shared minor features, required profiles and schema
        test migration against private immutable snapshot, no writes
        acquire exclusive update guard and revalidate incumbent
        revoke old proposal epoch, preserve accepted native work and events
        journal revision R, per-stream positions, claims and pending receipts
        detach incumbent worker only, start candidate read-only
        supply snapshot at R and replay strictly ordered authority changes
        repeat within update deadline:
            validate candidate READY against current dependency versions
            if tail lost or invalid: resnapshot under bounded policy
            else if stale: send verified tail, remain read-only
            else atomically compare current revision and issue fresh exclusive epoch
            on successful grant: publish new build and return
        on failure: attach compatible prior binary to current state with fresh epoch
        if rollback also fails: leave worker offline, preserve authoritative state

Use the authority journal order for committed state and source watermarks
for provenance. Neither fabricates causal order between DCS contexts.
Incumbent can continue through preflight rejection. Once fenced, never
restore its old epoch. A crash before epoch publication permits querying
the durable grant record by update ID. A lost reply is not grounds for
another grant. A plug-out invalidates candidate activation immediately.
No rolling back saves, respawning aircraft or restarting the admission
sequence on compatible update. Mission or hook changes require their own
reload. Normal changed playable launches keep fresh-campaign behaviour.

## 5. Comparison evidence and remaining experiments

One Linux scratch run with Python 3.12, synchronous single-process echo,
256-byte status payloads, 50 warm-ups and 1,000 measured round trips per
candidate. Median, nearest-rank p95 and maximum in microseconds. Timing
excluded deliberate reconnects. No simulation, Windows hooks, polling
sleep, authentication, durable fsync or production queueing in these numbers.

| Benign mock | Median µs | p95 µs | Max µs | Repeated deliveries recognised |
|---|---:|---:|---:|---:|
| Temporary file replace, read, append log and read last record | 18.84 | 582.70 | 4170.88 | 10/10 |
| Persistent local TCP echo | 5.31 | 8.37 | 1127.82 | 10/10 |

Both retained 1,050 distinct IDs including warm-up. Every hundred measured
messages the file reader reopened the last record or the local socket pair
reconnected and resent the last reply. The receiver used an in-memory set.
This does not test in-flight loss, process death or durable deduplication.
The current hook's polling delay is absent from these timings. They cannot
select a production transport or predict DCS overhead.

A third candidate, version-pinned DCS-gRPC, remains unmeasured. No gRPC
runtime or DCS host was available in this environment. Retain the existing
reference review's licence and deployment checks. An isolated status-only
comparison must pin exact versions, examine installation and removal,
verify no arbitrary evaluation and preserve the same sole-writer semantics.
Do not bundle or adopt it on the basis of these mocks.

For each candidate on the target host measure idle CPU and resident bytes,
installation changes, cold startup success, native callback median/p95/max,
queue ages, frame loss, duplicates, reconnect time and worker rollback.
Repeat with a paused mission, busy slots and a peer stopped midway through
a frame. Compare the same workload with bridge disabled. Record failures
as well as durations. Apply N02A-H safety validation before unattended
laptop work. Selection remains open until these measurements and compliance
checks exist. Keep legacy baseline for comparison with no new dispatcher.

## 6. Adverse checks

| IDs | Injection | Expected result |
|---|---|---|
| IP01–03 | short header, body over kind limit, changed body | refuse before owner admission |
| IP04–06 | stale link, wrong audience, unsupported major | close link, refuse exposure, preserve incumbent |
| IP07–09 | unsupported valid operation, sequence gap, replay retired sequence | ordered rejection, no skip, no invocation |
| IP10–12 | lost ACK, duplicate receipt, missing journal | republish original, one disposition, hold |
| IP13–15 | paused model, late old ACK, full bulk lane | local deadline still works, reject, preserve independent control |
| IP16–18 | worker dies after acceptance, stale snapshot, event overflow | continue verifier, catch up, hold affected scope |
| IP19–21 | failed candidate, lost epoch reply, old worker returns | current-state rollback, query grant record, reject old epoch |
| IP22–24 | replacement on battery, live player, changed mission capability | no activation, preserve player, require proper reload |
| IP25–27 | archive arrives on new link, wrong session dispatch, concurrent dispatcher | evidence only, refuse, close competing path |

Offline framing arithmetic checked 512, 2,048, 11,360 and 65,536-byte
body ceilings and one extra byte. A reduced integrity harness checked a
416-byte frame, flipping one bit at every byte position and truncating at
every earlier length. All 832 invalid inputs failed. Concatenated frames
were rejected as a single frame. This is a length and integrity test only.

A second model enumerated 120 orders of incumbent fence, snapshot,
candidate READY, original receipt, duplicate receipt and old proposal,
with fence before snapshot before READY. Exactly one disposition survived
in all orders. In 24 orders the first receipt changed the revision after
snapshot and before READY, requiring catch-up. The other 96 passed the
model's revision comparison. This assumes atomic authority operations.

Local N03 protocol and handoff design complete. IP01–27 and the earlier
H01–H12 require implementation and end-to-end proof. Transport selection,
platform authentication, native latency, bounded codecs, language benchmarks
and actual service recovery remain open implementation gates. N04 may use
the transport-neutral handshake only. Reopen on any incompatible evidence.
