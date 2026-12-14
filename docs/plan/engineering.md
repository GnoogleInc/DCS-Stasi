# Engineering contracts

[Plan index](README.md) · Proposed implementation boundaries · [Current code boundaries](../architecture.md)

## Repository and build strategy

Keep releases runnable after a pull. Keep legacy maintenance under src, with the original archive and parity manifest frozen. New game logic belongs under rebuild. tools assembles the exact MIZ, tests load the packaged script as well as the source, and records holds reviewed evidence. Never edit dist as a source. Never modify an already published comparison build in place.

Today tools/session.py imports tools/foundation.py, reads the pinned 031x template, removes old content and adds one group. Before adding many placements, produce a reviewed clean template and an inventory of permitted differences. Test semantic equivalence before retiring that extraction path. A changed map export must cause a clear build failure if the expected structure changes. Test both the editable trigger definition and the compiled startup actions.

Proposed small components, extracted only as needed:

| Boundary | Owns | Must not do |
|---|---|---|
| Campaign state | Pure validation, identities, revisions, transitions, invariants | Call DCS, use real time or trust UI state |
| Session adapter | Read current units, turn observations into primitive records, local status | Save native handles, infer a loss from a missing sample |
| Placement adapter | Check capacity, associate displays and clients, confirm effects | Recreate a group every polling interval |
| Clock and work queue | Active seconds, due work, deduplication, bounded batches | Replay wall-clock time or scan the entire theatre each tick |
| Local storage | Snapshots, journal, verification, backup selection | Treat partial files as committed state |
| Command bridge | Typed requests, host permission, session checks, acknowledgements | Accept script text or arbitrary paths from a page |
| Projection | Host and viewer read models with revision and age | Expose private state then rely on a hidden button |
| Content | Versioned site, module, price and compatibility data | Override a running campaign from fresh defaults |
| Diagnostics | Short transition markers, counts and timing | Dump state every frame or retain pilot names in shared records |

Use the DCS-compatible Lua subset for shipped code. A desktop Lua pass cannot prove compatibility with the game. Build one ordered runtime until a tested alternative is needed. Pass simple data across boundaries. Keep large datasets out of hot callbacks.

## Ownership and invariants

| Record | Stable key and minimum facts | Invariant |
|---|---|---|
| Campaign | campaign ID, schema, content version, revision, session epoch, active seconds | A restore keeps the campaign ID and starts a fresh session epoch |
| Airframe | serial, model, base or last confirmed position, condition, status, representation ID | One serial has at most one usable representation and one active pilot reservation |
| Session | join generation, unit ID, slot name, role, last observation, reservation ID | A late event from the old generation cannot release a new occupant |
| Stand | site ID, stand key, eligibility, clearance, claim | At most one committed or pending occupant |
| Site | key, controller, contest state, facilities, stock scope, HQ flag | Exactly one designated HQ, even if temporarily inaccessible |
| Inventory line | site, item, unit of measure, on hand, reserved, discrepancy | Available equals on hand minus reserved. Incoming stock is excluded. |
| Manifest | line ID, source, destination, holder, quantity, state | Each item has one current holder. Split quantities sum to the original. |
| Order | order ID, committed quote, lines, supplier, destination revision, outcome | Debit and each line receipt are unique even after replay |
| Transaction | transaction ID, signed integer amount, reason, related record, resulting balance | Opening balance plus posted movements equals balance. Reservations cannot be spent twice. |
| Defeat | terminal status, reason, revision | Zero confirmed cash or no owned airbases ends the campaign; persist defeat and prohibit further spending and earnings |
| Group | group key, member IDs, current task, location and survivors | A surviving member belongs to one group or one inventory location |
| Objective | instance, eligibility, start revision, participants, outcome, reward receipt | One terminal payout per payable instance |
| Receipt | request ID, normalised input, outcome, revision, relationship to physical action | The same request and inputs produce the same result without another effect |

Use entity identifiers separate from changing DCS IDs. Restore links through stable keys. Bound the ledger of old requests only after proving that expired IDs cannot be replayed as new. Name matching in 02 is diagnostic and insufficient as authorisation. Treat multicrew seats as participants in a single reservation.

### Life of one aircraft

1. **Available.** Confirm the location, eligibility and service state. Only a verified serial can appear in the usable list.
2. **Reserved.** Claim the serial and stand using an expected revision. A second reservation sees the conflict. Expiry applies only to a confirmed unoccupied reservation.
3. **Handoff pending.** Record intent before changing the display. Confirm removal of the prior representation and appearance of the expected occupant. If acknowledgement is missing, inspect before retrying.
4. **Occupied.** Associate the current generation and crew. Accept service observations. Leaving a seat is an observation, not confirmation of safe parking.
5. **Flying or landed.** Retain the serial until a verified safe return, genuine loss or unresolved interruption. Never grant HQ stock on a landing event alone.
6. **Parked.** Reconcile service, location and inventory. Return the serial once. A missing visual model leaves placement pending.
7. **Lost.** Record a terminal outcome. Ignore a late return for that generation. A newly purchased aircraft always gets a new serial.
8. **Uncertain.** Hold the record and show a reason. Retry observation with a bound. Escalate to host review if no reliable conclusion exists. Never guess in the player's favour or silently destroy the asset.

### Example order and reconciliation

An order for ten items receives a single commitment. Six unload before the carrier is lost. Record one debit, a six-item receipt, four lost items, no second debit and no normal-loss refund. On reload the last confirmed records still total ten. An interrupted receipt remains pending until the native count or another reliable observation establishes whether it already happened.

For money, the local durable ledger posts accepted financial events. For physical availability, the DCS adapter confirms what happened. Pick one writer for each value. Browser code never mutates either authority. Native stock changes from ground crew must be observed and reconciled before allowing a conflicting campaign issue.

## Command sequence and failure points

1. Receive an action name, campaign ID, session epoch, request ID, expected revision and a small validated payload. Determine actor privileges on the host. Reject unknown actions, invalid numbers, excessive quantities and references outside the current campaign.
2. Check existing receipts before rejecting a legitimate retry as stale. Reject reused IDs with different payloads. Serialise conflicting changes and verify available funds after reservations.
3. Persist the accepted intent and necessary reservation. A failed durable write stops the action before native work. Display a pending reason to the host.
4. Dispatch only the typed action. Confirm the physical outcome through a fresh observation. If a timeout occurs, query current state instead of repeating an uncertain native operation.
5. Commit the result and linked financial or inventory movements. Publish the new projection after the commit. The same receipt is available if the connection died before the reply.
6. On restart, classify every pending operation as demonstrably applied, demonstrably unapplied or uncertain. Reconcile, retry only when proven safe, or hold. Each intervention gets an auditable reason.

A request ID provides deduplication inside this protocol. It cannot give an external simulation atomic transactions. Exercise both sides of every native call and disk boundary.

## Local persistence and shutdown

Proposed layout under a private writable campaign directory outside versioned source: one folder per campaign containing effective settings, two snapshot generations, an append journal, receipt index, backups and local diagnostics. Preserve this folder when updating the checkout. Never store credentials, runtime saves, logs or user profiles in Git. A backup must be restorable without the original machine's absolute paths.

**Storage selection experiment.** First prove a supported local mechanism can deliver a complete, versioned, bounded message and an acknowledgement. Compare reliability under a busy mission, interrupted transmission, malformed data and slow storage. The old 825-part recovery stream is evidence to study. Do not assume ordinary log output is a transactional database. Keep default game protections intact and document any separately required host component before introducing it.

**Checkpoint.** Freeze a consistent primitive revision. Write a candidate generation, flush through the chosen storage mechanism, reload, verify schema, counts, digest and invariants, then publish as current using a safe local replacement. Retain the previous verified generation. Compact journal entries only after the recovery point is durable. A checksum demonstrates data integrity, not a playable world.

**Normal local shutdown.** While running, persist changes incrementally and show the last verified revision. For planned exit, stop accepting new writes, settle or record pending work, request a checkpoint and confirm its result where supported. End the mission and return to the menu. The host must also be able to close normally without a special exit sequence destroying the save. An unavailable final callback falls back to the latest verified checkpoint and replayable journal.

**Unexpected exit.** Copy evidence first. Load the newest verified generation for that campaign, replay subsequent complete journal entries once and ignore an incomplete tail with a warning. If both generations fail, preserve them and offer a backup preview. Never auto-start a fresh world on top of a failed load. Rebuild missing physical representations in small batches after the world is ready. Do not materialise anything already matched.

**Time.** Persist accumulated simulation seconds plus remaining task durations. A new process establishes a new model-time origin. Clamp negative deltas and log a clock reset. Time while the server is shut down adds zero. Do not advance overdue tasks in a burst on startup. Store UTC only for human audit. No remote daemon is needed between sessions.

**Migration.** Copy first, validate the old schema, transform one version at a time, recompute derived indices and compare balances, ownership, reservations, defeat status and unreceived quantities. Keep a migration receipt. Reject a newer unsupported save without writing. Reverting a MIZ does not automatically downgrade its save.

## Runtime limits and diagnostics

Begin with measured controls and compare matched runs. Use one scheduler with a due-time queue, explicit per-category budgets and a maximum age for outstanding work. For idle sites use data records. Materialise only what gameplay needs. Prioritise current occupants and pending receipts over display refresh. Test cap saturation, starvation, backlog recovery and stale data indications.

Record actual model time and wall duration separately. Measure frame time distribution, longest hitch, work duration by category, queue age, live entity counts, Lua memory where available, process memory, snapshot size, save latency, restoration duration and request acknowledgement time. Compare the same machine, map, build, camera, role, hooks and speed. Use at least three matched trials before proposing numerical budgets. Do not promise a universal frame rate.

Keep a low-volume heartbeat and bounded transition history. Include build, epoch, revision, simulation time, subsystem, operation ID, begin or end, count and outcome. Never log credentials or raw personal details in shareable summaries. When tracing a native failure, compare with tracing disabled. Logging overhead can move the failure window.
