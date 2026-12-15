# N05 · Canonical campaign state, receipts and recovery

15 December 2026 · Design baseline 32bf1823 · No migration executed

## 1. Source review and proposed store

rebuild/campaign04.py 34–49, 94–112, 195–208, 253–304 and 422–509
validates digest envelopes, checks complete indexed parts, merges the
mission cut with market history, verifies new files and retains recent
checkpoints. Preserve these checks for existing saves. An atomic file
replacement alone cannot commit a debit, an external journal and dispatch
ownership together. rebuild/manage04.py 133–174 and 249–270 stages a fresh
slot and verifies deletion tokens. Keep both behaviours. Earlier
src/mission/campaign/persistence.lua 276–285 distinguishes journal and
state restoration. Do not restart a second writer or replay native creation
simply because an older persistence module can restore it.

Propose one local transactional database per campaign with the integration
authority as sole writer. Evaluate SQLite WAL with full synchronization on
the actual host. Keep immutable export checkpoints, a separate selector and
the current format until a tested cutover. This choice supports atomic
multi-record updates and consistent reader snapshots. It is conditional
on target durability and latency. A worker or browser never opens the
store for writing. No database access on simulator callbacks.

## 2. Canonical records

IDs are campaign-scoped unless explicitly global. Persist Id128 as exact
16 bytes and unsigned counters as sortable big-endian eight-byte values
where signed integer storage would narrow the N02A range. Compare and
increment with checked arithmetic in the authority. Reject overflow.
Store money in declared integral game units, quantities in typed integer
units and elapsed time in microseconds. Digests bind exact schema versions.
Never round a serial, counter or balance through a browser float.

| Relation and key | Required values and constraints |
|---|---|
| Campaign(campaign) | schema, build fingerprint, content digests, revision, elapsed, selection generation, last interval, calendar anchor |
| Binding(session, adapter generation) | launch, lease owner, context generations, hook proof, authority incarnation, closure outcome |
| Stream(session, producer) | durable through, gap set, scope holds, last coverage revision |
| Event(session, producer, sequence) | immutable digest, fact kind, validity, original times, authority journal revision |
| Channel(session, context) | assigned through, accepted through, retired through, resume revision |
| Intent(RequestKey) | unique ExecutionKey, canonical digest, operation schema, claim references, step, original deadline |
| Receipt(ExecutionKey, version) | exact RequestKey, evidence digest, invocation boundary, phase, terminal disposition link |
| Disposition(effect key) | winning request and proof, original outcome, journal revision, immutable response |
| Claim(entity, epoch) | representation, claim version, role, member masks, generation, unresolved scope and evidence references |
| Checkout(serial, generation) | unique current birth and current serial, seats, recovery attempt, terminal release or loss |
| Balance(location, item, unit) | settled, reserved outgoing, reserved incoming, capacity, ownership revision |
| Posting(transaction, ordinal) | source, sink, item, integral amount, reason and receipt. Pair entries by transaction and unit. |
| Order(order ID) | immutable quoted price, stage, delivery entitlement, physical receipt and settlement |
| Cargo(receipt ID) | checkout, amount, mass phase, field or package link, debit attribution |
| Site(site ID) | binding, owner, ownership revision, current field eligibility, service holds |
| Representation(key) | typed role, entity links, native generation, phase, surviving members and restore evidence |
| Plan(plan ID, version) | approved dependencies, deterministic random state, assignment status and review obligations |
| Journal(revision, ordinal) | canonical ordered changes, input reference, projection revision and digest |
| Outbox(channel, sequence) | original request or withdrawal, immutable payload reference, delivery phase |
| Evidence(digest, schema) | immutable bytes or verified retained object, original identity and reference owners |
| Snapshot(snapshot ID) | revision cut, all stream and channel positions, outstanding intent manifest, digest and status |

Enforce at most one open claim per entity and one terminal checkout outcome.
An awaiting-settlement claim still counts as open. Unique cargo attribution,
order delivery, per-member salvage and income boundary keys are independent
of network request IDs. Issuance and loss use explicit source or sink
accounts. For every item and unit, postings sum to zero including those
accounts. No borrowing capacity from an uncommitted outgoing spend.

## 3. Transaction boundaries

    transact(command):
        verify caller and current campaign for this operation
        begin exclusive writer transaction
        if key already exists:
            compare canonical input digest, return recorded outcome or conflict
        compare expected revisions, permissions, resources and active claims
        reserve funds and scope, assign next channel sequence without gaps
        persist intent, outbox, journal and new state revision together
        commit before exposing accepted status or delivering any frame
        on unknown commit outcome reopen and query same key before retry

    apply(receipt):
        validate current delivery authority and original execution identity
        ignore identical historical version, hold divergent duplicate
        reject illegal phase regression or contradictory proof
        persist verified input and unresolved references before ACK
        if terminal and role-specific proof complete:
            compare immutable disposition key and original holds
            transfer or close claims, post exact amounts, record outcome once
        else retain holds and pending verifier or reconciliation work
        commit receipt, revision, postings and projection obligations together
        only now send the appropriate N03 acknowledgement

A verified native registration may retain a physical claim. A transport
ACK never posts value. A held outcome is not a refund. If capacity or
storage fails after an effect, stop new conflicting dispatch and cache only
what the reserved evidence lanes can safely retain. Record explicit gaps.
An old receipt after a new checkout freezes the conflicting scope rather
than editing a later player's state. N02A local reclamation remains separate.

    ingest_event(event):
        enforce source epoch, monotonic sequence and duplicate digest
        stage out-of-order rows only within bounded receiver credits
        expose gap and hold uncertain scope before processing later negatives
        advance contiguous watermark only over durable facts or gap decisions
        preserve original producer order separately from journal commit order

## 4. Checkpoint and restart

D56 schedules a save every 60 advancing campaign seconds. No pilot or
offline interval contributes income or progress. A manual checkpoint can
share a newer complete cut if the requested minimum revision is satisfied.
Safety stop requests follow N02A-H even when a scheduled save is pending.

    checkpoint(minRevision):
        pin one committed revision R >= minRevision and schema manifest
        include current balances, claims, pending and terminal request indexes
        include evidence references, cursors, gaps, planner state and clock cuts
        stream bounded pages outside native callbacks, hash canonical bytes
        write private candidate, flush, reopen and validate full reference closure
        publish immutable generation then durable manifest pointing at that cut
        report saved revision only after independent readback
        prune eligible older generations only after successful publication

Keep the last five valid automatic generations per active source-compatible
slot where feasible, plus protected selections, manual exports and any
generation required for unresolved evidence. Retention is a proposal.
Do not prune by filename count across damaged entries. A backup must be
a coherent database snapshot with the required journal tail. Copying a live
database file alone is insufficient. Maintain a stable reader snapshot or
use the supported backup facility. Bound snapshot age, pending bytes, WAL
growth and free disk under supervisor limits. On pressure stop optional
exports and close new admission before risking a torn save.

    reopen():
        verify selector generation and exact campaign identity
        verify schema, integrity, manifest, high watermarks and evidence closure
        recover committed tail in contiguous order with digest checks
        reconcile native bindings and outbox with current session or hold
        rebuild derived indexes and recompute balances from verified postings
        publish available scopes only after revision and ownership checks

A corrupt newest export does not authorise replay from an older economy
against newer native facts. Recover an older verified cut plus continuous
tail or require explicit recovery. Preserve the damaged original. Never
silently initialise a fresh campaign from an unreadable one. An empty,
newly selected slot is distinct from a missing previously committed save.

| Restart | Rule |
|---|---|
| Worker only | D153, same session, preserve all physical IDs, process outstanding receipts and give replacement a current snapshot |
| Authority only | close dispatch, acquire exclusive new incarnation, resume N03 and reconcile original evidence |
| New mission, same playable build | retain campaign IDs, invalidate old handles, restore only proven representations under RESTORE_ONLY |
| Changed playable build | stage fresh campaign by default, leave all older saves intact |
| Ambiguous player flight at shutdown | retain Q08 hold for review. Do not treat shutdown as a confirmed D61 disconnect. |
| Surviving airborne AI | D148–149 use last verified state and paid resource references when exact restoration supported. No second charge. Unsupported restoration remains held. |
| Loaded cargo on true rehost | D94 preserve debit. Uncertain mass effects keep separate evidence and require reconciliation. |

## 5. Imports, deletion and compaction

Legacy compatibility is a read-only candidate. Source MAX is 8 MiB for
the save envelope. The legacy mission log path allows up to 375 parts
with 700 characters per generated part. Validate actual framing and the
separate hook restore limit. Never assume the disk limit fits transport.
Reject repeated keys, nonfinite values, unsupported versions, incomplete
parts and incompatible catalogue keys. Verify original digest before any
migration. Transform an isolated copy, calculate full conservation and
identity checks and publish a new slot only after explicit import.
No live data conversion or compatibility guarantee is implied.

Selector changes use prepare then compare-and-publish. Crash before pointer
publication leaves an unselected candidate. Crash after publication must
reopen the referenced immutable generation. Deletion requires the host's
exact current entry token, rechecked path and identity, eligibility and no
active references. Refuse active or dependency-protected records. A repeated
delete cannot remove another file. No automatic deletion of user archives.

Compact only through a verified cut acknowledged by required consumers.
Preserve idempotency keys, request digests, terminal decisions, original
sequence watermarks and all open references. Unbounded browser history is
unnecessary. Expose current state and operational warnings per D57.
Never let a compacted request become eligible for a second effect.

## 6. Acceptance

| IDs | Cases | Expected result |
|---|---|---|
| DB01–03 | duplicate digest, reused key with changed amount, sequence overflow | prior receipt, conflict, closed channel |
| DB04–06 | crash before outbox commit, after commit, before ACK | no effect, original dispatch only, replay same receipt |
| DB07–09 | missing proof, member salvage twice, stock mirror failure | hold, one refund, no second posting |
| DB10–12 | damaged newest file, missing journal segment, empty new slot | verify tail, recovery hold, initialise only last case |
| DB13–15 | selected old export, disk full, stale deletion token | preserve, stop publication, refuse |
| DB16–18 | worker swap, authority restart, changed build | same bindings, fenced resume, fresh slot |
| DB19–21 | aircraft loss, unknown player shutdown, rehosted cargo | permanent loss, Q08 hold, no refund |
| DB22–24 | duplicate income interval, missing pilot evidence, stop deadline | credit once, hold gap, end checkpoint wait |

Trace A. A 100-point account reserves 25 for one request. Before commit
no native frame is eligible. After commit the same key owns 25 and only
75 is spendable. A duplicate acceptance leaves 75. Proven non-effect
can release the hold once. An uncertain native result keeps it held.

Trace B. A worker exits after registration succeeds but before the reply.
The authority applies the original disposition. A new worker sees the
same claim and journal position. Re-delivery returns the same disposition.
No engine owns a second aircraft.

Offline SQLite 3.55.0 scratch test used one account, receipt, outbox and
revision with WAL and FULL synchronization. A child exited at seven cuts
from before BEGIN through after COMMIT. On reopen all pre-commit cuts
showed all original values, and the last showed all committed values.
Three repeated submissions at each cut (21 total) left one 25-point debit,
one receipt, one outbox row and revision one. Integrity checks passed.
This tests process interruption on Linux only. It does not prove Windows
power-loss durability, financial schema completeness or DCS recovery.

Local persistence design complete. DB01–24 and full end-to-end traces
remain specifications. N10 must qualify actual storage, fault injection,
backup restoration, retention, timing and supported fleet recovery.
