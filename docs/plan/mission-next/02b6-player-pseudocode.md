# N02B.6 · Player admission, checkout and recovery

15 December 2026 · Revision 1 · Design only · Source baseline c625b38b

A player occupies a seat. A campaign serial represents one airframe. Crew
can change without moving the airframe through stock. A slot request, an
observed seat, a verified native unit and a committed checkout are separate
facts. Preserve the listen-server startup path and the ability to rejoin
without assuming that DCS can grant every requested seat.

## 1. Current source and decisions

Read against N02A, N02B.1–2, N02B.5 and decisions D09, D60–62, D79,
D94 and D153. Q08 shutdown while airborne remains separate. Source trace
only. The prepared mission and a multiplayer server were not run.

| Source under rebuild/ | Finding and design consequence |
|---|---|
| StasiDebugHook.lua 69–103, 119–170 | During startup the hook exempts spectators and Blue Observer, intercepts changes and checks a later census after forcing spectator. Its startup poll stops at READY. Require continuing authority freshness. A missing slot field or malformed census entry cannot establish a clear census. |
| lua/foundation.lua 29–51, 387, 569–622 | Name plus unit ID deduplicates multicrew. Claim picks an available model after observing a nearby grounded player. Unknown models are omitted from the roster. Keep one serial per unit, preserve unknown contacts and prove the owning field independently of proximity. |
| lua/foundation.lua 698–708, 3149–3154 | Birth and entry delay sync. Ejection shares a loss path with destruction. Loss recording depends on an active key or display name. Preserve pre-bind events and distinguish crew departure from confirmed airframe destruction. |
| world04.py 189–197 and recovery26.py 19–45 | Assembly replaces the two-missing-poll release with a waiting state and inserts recovery after display updates. Reappearing players clear recovery. Never discard an outstanding effect when a player returns. |
| lua/player_recovery.lua 4–25, 40–59, 60–126 | Snapshot, parking and native takeover candidates. Six seconds waiting, ten seconds stopped, 0.5 m/s and 12 m stand distance are legacy inputs. Controller call success alone cannot prove transfer. |
| lua/player_recovery.lua 128–158 | Missing unit with grounded nearby snapshot may release immediately. Replacement uses a recent sample and new native identity. Proximity alone cannot prove parking. Sampled ferry creation does not establish identical retained state. |

The owner wants cold and hot starts to share stock. A surviving aircraft
safely parked at a friendly airbase returns there. Else prefer a supported
AI return to HQ, then a single verified HQ recovery for an eligible survivor.
Loss consumes the serial without another penalty. A released parked aircraft
does not retain campaign damage. Cargo remains under its own receipts.

## 2. Identities and writers

    Connection = (SessionKey, hook generation, native player ID, join generation)
    Seat = (Connection, slot generation, role, seat index, assignment revision)
    Aircraft = (SessionKey, native unit ID, exact name, group ID, birth generation)
    Checkout = (campaign, serial, checkout generation, aircraft, field, model)
    Recovery = (Checkout, attempt generation, phase, evidence refs, effect refs)

Use existing N02B representation and binding keys for the native aircraft
and field. Values here describe mandatory joins. An absent generation or
ambiguous seat is UNKNOWN. Never create identity from display name, callsign,
seat text, proximity or a reused player number. Reconnect creates a fresh
connection. Link it through supported server identity and fresh assignment
evidence. Publish opaque IDs only to authorised consumers.

| Owner | Exclusive responsibility |
|---|---|
| Server hook | Observe connections and seats, intercept supported slot attempts, enforce authorised spectator transitions |
| Native mission adapter | Observe units, crew evidence, presence, parking and lifecycle events under existing callback budgets |
| Campaign authority | Hold and settle serials, retain receipts, publish one admission revision to hook and Commander |
| Aircraft manager | Perform separately authorised and verified native transitions, never ordinary retirement of an occupied player unit |

All native profiles start UNAVAILABLE pending exact build and context proof.
PLAYER.CENSUS and PLAYER.UNIT_OBSERVE are read candidates. PLAYER.SLOT_CHECK
requires synchronous local denial semantics. PLAYER.TO_SPECTATOR requires
exact connection and seat fencing plus later readback. PLAYER.ADOPT binds a
verified player-created unit to a checkout without spawning anything.
PLAYER.RETURN requests an aircraft-manager operation with its own capability.
No direct controller, group removal or inventory bypass in this family.

## 3. One admission decision

    on_mission_begin:
        rotate challenge and session binding, close ordinary admission
        invalidate old publications, retain unresolved evidence by original key

    publish_gate:
        require matching session, challenge, hook and authority generations
        require current AC permit, valid lease, completed critical restore
        require fleet and required warehouse proof, complete current census
        require premature occupants resolved and no global continuity gap
        publish immutable gate revision with reason and expiry

    try_slot(connection, requested):
        if verified spectator exit: allow normal DCS checks
        if verified non-unit Blue Observer during startup: allow normal checks
        if unknown mapping or expired gate or gate closed: deny with reason
        if applicable role or field disabled: deny with reason
        if fresh primary checkout and exact stock scope known exhausted: deny
        if additional crew: require current eligible existing aircraft binding
        if reconnect to held unit: require compatible role and no pending effect
        otherwise pass through normal DCS restrictions

The hook reads only local bounded state. Never wait for Commander, a worker
or disk in a slot callback. Passing through is provisional. Dynamic slots
may lack a pre-spawn serial mapping. Require a proven post-entry enforcement
path for those profiles or keep them closed. Never infer an aircraft from an
empty field in a failed read. Observer cannot acquire an aircraft, command
role or pilot count. Startup must advance before the first pilot. Campaign
progress pauses with no pilots while startup, monitoring and permitted
reconciliation remain independent. Unknown pilot coverage blocks progress
without synthesising disconnects or advancing recovery dwell.

    after_slot_change:
        collect fresh seat and native evidence even when precheck was skipped
        if confirmed unauthorised entry:
            fence exact session, connection and assignment again before action
            if authorised and supported: request spectator once
            require later census proving spectator or exact disconnect
            otherwise keep admission affected scope closed and explain why

A delayed enforcement request cannot evict a new occupant. A missing census
entry alone is insufficient proof of disconnect. Close ordinary admission
again on stale readiness. Preserve already verified players on a worker
handoff. Stale readiness alone does not authorise ejecting existing pilots.
Keep Commander read-only for friends. Gate expiry and safety stop take
precedence over cached READY messages.

## 4. Stock race and multicrew

    bind(observation):
        require current gate and complete assignment-to-unit join
        resolve exact field, side, model, role and applicable local permissions
        reject ambiguous field, unresolved loss or stale representation
        in one serialised authority transaction:
            compare original gate, source revisions and seat assignment
            if exact duplicate receipt: return original outcome
            if aircraft already bound:
                require same checkout generation and compatible crew role
                attach seat once, retain any pending recovery effect
            else:
                require admissible primary checkout and no conflicting claim
                choose one available serial of exact model at resolved field
                require display handoff and native stock reconciliation proven
                compare serial revision and unbound aircraft index
                atomically bind both indexes, hold serial and attach first seat
            persist receipt and new projection revision together
        publish after commit, never block native callback on durability

Read durable duplicate decisions before new work, including after gate expiry.
An old receipt grants no new permission. Additional crew observed before the
primary join remain protected and unresolved. They cannot spend another
serial. Protect every detected occupant immediately, including unsupported
models. Hold conflicting stock writes at the narrowest proven scope, or
globally when unbounded. Quarantine ambiguous units without deletion.
A proven no-stock entry follows exact spectator enforcement. A failed
transaction never settles by adjusting the warehouse to match a stale count.

Two players may both see one available aircraft. Only one transaction can
change its revision. The loser rereads state and joins only with independent
proof of an additional seat on the winning unit. A different aircraft cannot
share that serial. Switching seats within one unit updates membership.
Switching aircraft begins a separate checkout while the old serial remains
held until its own disposition. A local stock mirror is never a second debit.

## 5. Disconnect and recovery

    observe_departure(event):
        record event once against exact seat and observation order
        if assignment stale: retain historical evidence only
        request fresh complete hook and mission coverage
        if anyone remains or an entry is pending: protect unit, block new effects
        if evidence conflicts or coverage missing: retain checkout for review
        if last exit verified: start WAITING with checkout still held

    review(checkout):
        reconcile confirmed destruction and pending effect outcomes first
        if contradictory, ambiguous or stale: hold for scoped reconciliation
        if verified destruction of exact representation: settle loss once
        if crew present:
            if no effect crossed invocation: cancel unissued plan, resume occupied
            else: retain receipt, protect crew, reconcile without further mutation
        if crew absence unproved or grace incomplete: wait
        if safe parking proven at friendly field:
            require current stand, same identity, uninterrupted stationary dwell
            require no human control, no pending join and verified handoff
            settle surviving serial once at that field
        else if surviving original eligible for supported AI handoff:
            verify exclusive control transfer before requesting return to eligible HQ
            follow original until parked, lost or uncertain
        else if original conclusively relinquished and survival independently proven:
            evaluate approved replacement or HQ fallback exclusively
        else: hold with last reliable evidence

Each terminal branch returns immediately. A task request, retirement or
replacement already issued always resumes its original verifier. Repeated
polls cannot issue another request. Freeze competing effects across the
entire checkout. A contradictory late loss and apparent release requires
reconciliation before reuse. A crash, ejection or single missing sample alone
does not establish the outcome. Preserve loss evidence arriving before bind.

For a replacement require supported model and state mapping, same campaign
serial, new representation generation, original conclusively absent, current
placement and no pending reconnect. Keep it disabled pending native proof.
A vanished replacement cannot spawn another. Unsupported transfer may use
D61 fallback only after positive survival and exclusive relinquishment proof.
No fallback on uncertain invocation. A capture invalidates destination
eligibility and triggers fresh review without moving stock. Preserve D94
cargo deductions independently. Never credit cargo because a serial returns.

Compatible worker replacement preserves session, checkouts, assignments,
receipts and claims under D153. Rejoin observations before admitting new
work. A mission restart invalidates native identities. Q08 remains open.
On battery or unknown AC close new work immediately and follow N02A host
checkpoint and stop policy. Do not keep simulation running for a return.

## 6. Adverse cases

| IDs | Injected cases | Expected result |
|---|---|---|
| PL01–03 | startup observer, premature aircraft, old READY challenge | allow observer, deny aircraft, stay closed |
| PL04–06 | malformed census row, delayed eviction after seat change, failed force readback | incomplete census, discard request, keep scope held |
| PL07–09 | simultaneous hot and cold last serial, duplicate bind, second seat first | single winner, original receipt, protected pending join |
| PL10–12 | repeated roster entry, one crew exit, crew moves seat | one checkout, protect remaining crew, no new debit |
| PL13–15 | reused player number, reused native name, unknown model | reject stale connection, require birth identity, hold affected scope |
| PL16–18 | ejection only, confirmed loss before bind, disconnect with coverage gap | review, fence matching identity, retain checkout |
| PL19–21 | reconnect before invocation, reconnect after invocation, repeated leave | cancel unissued work, retain effect and protect, no duplicate timer |
| PL22–24 | nearby missing unit, verified friendly parking, stand changes during dwell | no automatic return, settle locally once, reset dwell |
| PL25–27 | takeover call succeeds without control proof, replacement disappears, duplicate fallback receipt | no inferred transfer, no second spawn, no second credit |
| PL28–30 | owner worker replaced, no pilots, AC lost during return | rejoin existing ledger, pause progress, checkpoint and stop |
| PL31–33 | stale stock display, field captured during review, cargo aboard disconnected aircraft | use authoritative serial, recheck destination, no automatic cargo refund |

### Offline review and next pass

Enumerated 40,320 permutations of two competing primary requests, second
crew join, pilot leave, second crew leave, pilot reconnect, recovery grant
attempt and a loss fence for the single modelled serial. The simplified
ordered model grants at most one checkout. It ignores unmatched seat events
and treats loss before checkout as a fence. Of 1,500 issued recoveries,
682 also saw subsequent crew presence requiring a hold. This checks serial
order only. It cannot establish actual native event ordering, a durable
transaction or correct multicrew detection. PL01–33 remain unexecuted.

Next refine the exact join evidence, reconnect order and bounded seat
census. Audit the interval between a slot precheck and native appearance,
including simultaneous secondary seats, admission expiry and loss before
binding. Verify adoption, control transfer and disconnect proof separately
before closing this family. No playable changes.
