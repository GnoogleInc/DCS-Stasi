# N02B.6 · Player admission, checkout and recovery

15 December 2026 · Revision 4 · Design only · Source baseline c625b38b

A player occupies a seat. A campaign serial represents one airframe. Crew
can change without moving the airframe through stock. A slot request, an
observed seat, a verified native unit and a committed checkout are separate
facts. Preserve the listen-server startup path and the ability to rejoin
without assuming that DCS can grant every requested seat.

## 1. Current source and decisions

Read against N02A, N02B.1–2, N02B.5 and decisions D09, D60–62, D79,
D94, D129 and D153. Q08 shutdown while airborne remains separate. Source trace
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
        if verified destruction with no conflicting effect or occupant: settle loss once
        if crew present:
            if no effect crossed invocation: cancel unissued plan, resume occupied
            else: retain receipt, protect crew, reconcile without further mutation
        if may_start_recovery(checkout) fails: wait or hold with reason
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

## 7. Revision 2 · Joining hook and mission observations

Reviewed main e4fff285. This refines sections 2–5. The server hook can
observe an attempt without seeing a successful assignment. The mission
can observe a birth before the hook reports a seat. Neither producer may
invent the missing half. The existing hook's onPlayerConnect sends a stage
message and onPlayerChangeSlot enforces startup restrictions. Neither
alone implements the ongoing assignment ledger below.

### 7.1 Keys, order and invalidation

    SourceStamp = (SessionKey, producer, producer generation, sequence)
    Attempt = (Connection, attempt sequence, requested role, slot reference,
               gate revision, scope, original local expiry)
    Assignment = (Connection, assignment revision, current role, seat index,
                  native binding reference, hook stamp)
    Birth = (SessionKey, mission generation, birth sequence,
             exact unit ID, exact name, group ID, side, model)
    JoinProof = (Assignment, Birth, mapping profile revision, field binding,
                 hook watermark, mission watermark, continuity revisions)

Sequence is monotonic within one producer generation. Compare neither
sequence nor timestamps across producers. Apply N02A gap handling before
using a later negative observation. An exact duplicate is inert. Different
bytes at one source stamp quarantine that stream. New player ID reuse
requires a new join generation even if the name and slot are identical.
An assignment change increments its own revision even on the same unit.
Never recycle a missed birth into a later incarnation. An already present
unit at attachment needs a proven baseline identity under the same session
or remains protected and unbound.

    join(hook, mission, profile):
        require current session and uninterrupted coverage of both sources
        require current assignment, current birth and supported seat profile
        resolve hook slot through verified build-specific mapping to this birth
        require exactly one matching instance and compatible side, model and role
        require no conflicting assignment to this seat or connection
        require field proof for new checkout, existing binding for additional crew
        recheck both source watermarks for relevant changes before publication
        return immutable JoinProof or a scoped reason for withholding it

An exact mapping must distinguish slots reused across births. If DCS
exposes only a display name or an ambiguous dynamic slot string, disable
automatic adoption for that mapping. A multiplayer roster deduplicated
by aircraft can confirm presence but cannot count occupied seats. Preserve
positive human evidence from either producer even when the join fails.
A missing player name never establishes a vacant aircraft.

### 7.2 Bounded census

Each producer owns its own snapshot. No shared Lua handles. A snapshot
manifest binds capture ID, producer generation, start and end watermarks,
assignment or birth revision, row count, page count, profile and content
digest. Validate the manifest against a supported enumeration contract.
A failed list call, sparse or malformed entry, unresolvable identity,
overflow or truncated range marks incomplete coverage. An explicit,
verified empty enumeration has zero data pages and a complete manifest.
A missing page is never an empty enumeration.

    begin_capture(source):
        require permitted callback and bounded enumeration profile
        reserve existing read capacity and capture original deadline
        pin coherent source membership revision and expected enumeration
        if enumeration cost or coherence cannot be bounded: return UNSUPPORTED

    capture_visit(job):
        check generation, deadline, continuity and available scheduler step
        stage at most one bounded row from the pinned membership
        validate identities, append indexed row, advance cursor once
        if same index repeats with different content: invalidate capture
        publish full or final page under immutable token when complete
        if relevant membership changed: invalidate negative evidence and restart
            only with fresh budget and a new capture ID

    finish_capture(job):
        require all indices exactly once after deduplication and matching digest
        require unchanged relevant revision or proven coherent barrier
        publish complete projection with original ages and watermarks
        otherwise publish coverage failure, retain independent positive facts

Use N02A shared bulk credits, with no second roster arena. Proposed
standalone page layout within a reserved 11,264 B bulk slice is 256 B descriptor plus
32 × 320 B rows = 10,496 B, leaving 768 B. Each row budgets 64 B source
and connection keys, 64 B assignment and birth references, 64 B scope and
role, 64 B evidence references and 64 B validity, order and lengths. Exact
variable strings require pinned lossless storage or rejection. No truncated
identity. Keep the admitted request immutable. Reserve the slice before capture
or defer the read.
The 2,048 B receipt holds a bounded reference, never the entire page.

Page size limits copying work, not player count. Admit one outstanding page
per capture. Reserve bounded destination storage for the expected rows and
indexes before transfer. Require exact acceptance and reader release before
buffer reuse. Apply N02B.5 transfer and quarantine rules. A complete census
cannot depend on retaining every native request slot until the last page.
If a full list is materialised by one native getter, paging afterwards does
not bound that call. Measure the getter and reject unsupported sizes. No
full roster scan inside slot denial. Normal reads share N02A scheduler
limits. Hook callback safety and the cost of simultaneous hooks need
separate proof. On critical ring overflow record the lost range and hold
the affected scope, globally if unknown. A later successful list alone
cannot reconstruct a missed destruction or authorise releasing stock.

### 7.3 Between selection and appearance

    on_attempt(request):
        permit verified spectator exit and startup observer per section 3
        validate current local gate, profile and bounded attempt capacity
        before passing a supported request to normal DCS restrictions:
            publish local pending interest for affected seat and aircraft
            record exact Attempt and increment relevant admission revision
        if capture fails: deny ordinary attempt and latch coverage gap

    on_assignment_or_birth(fact):
        retain original source order, immediately mark possible human presence
        supersede only the matching older assignment, never its effect receipt
        if matching half absent: WAIT_JOIN with original deadline
        else resolve JoinProof and recheck gate, claims and continuity
        submit idempotent authority transaction only for a current join

A selection is neither a serial reservation nor permission to remove an
existing display. A later hook veto may produce no assignment. Expiry
invalidates the attempt for checkout but leaves occupancy unresolved until
fresh complete evidence excludes assignment and any transition in flight.
If the platform cannot prove transition completion, hold for review. Never
extend the deadline on duplicate messages. A pending request with unknown
aircraft identity protects the narrowest provable scope. If even the scope
is unknown, block competing recovery globally.

An expired gate between selection and appearance prevents new checkout.
Protect the observed player and reconcile the actual entry. Distinguish
a confirmed forbidden entry from a missing authority heartbeat. Only the
former can enter scoped spectator enforcement. If DCS bypasses precheck,
require an independently proven post-entry policy, fresh gate and exact
join. Do not fabricate an attempt or backdate the gate. A revision change
requires fresh evaluation. No replay of an earlier pass.

### 7.4 Serial and seat transaction

    commit_join(proof, intent):
        if durable receipt exists for exact intent and digest: return it
        if intent key reused with different digest: hold conflict
        in one authority transaction:
            compare gate, source revisions, mapping, field and stock scope
            reject superseded seat revision or pending destruction evidence
            inspect unique indexes by connection, birth, seat and serial
            if birth already bound:
                verify original checkout and compatible role
                if recovery issued: attach protection and hold effect for review
                else attach verified seat and cancel only unissued recovery
            else if secondary seat:
                retain protected pending join without stock movement
            else:
                require primary eligibility and verified display handoff
                compare available serial and aircraft index, bind both once
            persist membership, decision and projection revision together

A pending join is a nonterminal observation. A new proof revision can
advance it. Never cache a pending status as a final checkout receipt.
On simultaneous secondary arrivals with no primary, protect both. When
primary arrives, revalidate pending seats individually against the winning
birth. Same seat contested by two current connections remains unresolved.
Do not pick by arrival order. Different seats cost no additional serial.
On a seat swap, apply a verified complete membership delta atomically or
retain both protections until reconciled. Never infer a last exit from the
intermediate removal. Releasing an old seat cannot free its aircraft.

A destruction report before binding fences the exact birth and any
possibly consumed stock scope. If a unique serial had already been
committed, settle only its verified loss. If assignment is ambiguous,
retain the stock discrepancy for reconciliation. Never charge the first
available serial of that model. A later birth with reused name cannot
inherit that loss. Keep unknown stock held until authoritative evidence
resolves it. On a post-commit late event, reopen reconciliation by original
receipt without repeating the debit.

### 7.5 Reconnect versus recovery

    may_start_recovery(checkout):
        require exact current checkout and proven last exit
        require complete coherent seat and mission coverage
        require no pending attempt, assignment, swap or positive human evidence
        require uninterrupted eligible grace and current normal AC permit
        require no loss, outstanding native effect or competing representation
        require proven exclusion of new entry through the native grant boundary

A census followed by another read still leaves a race. The required
exclusion is a capability to prove, not an assumed hook lock. A worker
message cannot synchronise two independent DCS contexts. If entry can
bypass the fence or an earlier accepted transition can still materialise,
keep takeover, removal and replacement disabled. Never wait in a callback
for the other producer. Existing occupied or uncertain units remain protected.

    reconnect(checkout, new_assignment):
        protect current seat immediately, including unexpected native entry
        if effect not invoked and cancellation proven:
            retire only the old proposal, advance recovery generation
            rejoin verified seat to original serial without a new debit
        else:
            retain original effect and receipt, stop competing actions
            reconcile native control and occupancy before further transition

A delayed leave must match connection generation and exact assignment
revision. Ignore stale removal for membership but retain any independent
airframe event. A newer leave starts a fresh grace interval only after
proven vacancy. Reset dwell on coverage gaps. Neither a paused campaign
nor a worker outage advances grace. A new pilot may rejoin while campaign
progress is paused. Do not make admission depend on the recovery timer.
An issued effect survives even if the lease expires before its reply.

## 8. Revision 2 fixtures

| IDs | Injection | Expected result |
|---|---|---|
| PL34–36 | birth first, hook first, only display name matches | wait for join in either order, refuse ambiguous adoption |
| PL37–39 | reused slot after respawn, late leave after reconnect, conflicting producer duplicate | require new birth, retain new seat, quarantine stream |
| PL40–42 | verified zero rows, missing last page, changed row at same index | empty manifest, incomplete, invalidate |
| PL43–45 | 32 rows, 33 rows, unbounded list getter | one page, two pages, no operational negative proof |
| PL46–48 | veto after pass, attempt expiry during transition, lost pending event | reconcile vacancy, preserve protection, hold affected scope |
| PL49–51 | gate expires before birth, bypassed precheck, post-commit duplicate | no stale grant, independent review, original receipt |
| PL52–54 | two secondary seats first, contested seat, seat swap | no debit, hold conflict, no transient recovery |
| PL55–57 | unbound destruction, unrelated birth reuses name, late verified loss | scope hold, no inherited loss, reconcile original debit |
| PL58–60 | reconnect pending before grant, entry after invocation, delayed old leave | block grant, preserve effect and protect, retain current seat |
| PL61–63 | no cross-context exclusion proof, worker outage during grace, battery during census | disable mutation, freeze grace, close normal work |

### Reduced offline checks

Checked page indices for every size 0–336 and the proposed payload sum.
A serial ordering model permuted hook and mission evidence for A and B,
a secondary join on A, a loss report for A and gate closure. It conservatively
held the shared stock scope on pre-bind loss. Across 5,040 permutations
3,696 admitted neither, 672 admitted B and 672 admitted A. Of A's wins
384 attached the secondary before the first fence. These counts describe
initial checkout decisions, not surviving aircraft. Admission was checked
against the earlier completed pair before either fence. A second model
ordered reconnect interest, verified join and new departure, interleaving
a stale leave and one grant attempt. Of 20 orders, ten blocked the attempt,
five needed post-grant protection and five placed the attempt after the
new departure. That model assumes all other gates including grace satisfied.
Neither model proves native exclusion, callback timing or real transport.

## 9. Revision 3 · Adoption and recovery effects

Reviewed main 4bf49ec1 against the N02B.1 claim and retirement rules,
N02B.2 parking watch, N02B.5 coverage contract and the source in section 1.
These rules refine section 5. In particular, the last recorded crew exit,
a return request and verified absence answer three different questions.

### 9.1 One serial through the whole transition

    RecoveryKey = (Checkout, original ClaimRef, recovery generation)
    StepKey = (RecoveryKey, operation, step generation)
    StepIntent = (StepKey, RequestKey, ExecutionKey when assigned,
                  current ClaimRef, membership revision, evidence digest,
                  role revision, admission fence, destination revision if used)
    DecisionKey = (campaign, serial, checkout generation, representation generation)

The recovery key keeps the original identity for audit. Each step compares
the current claim version. A replacement changes the representation and
claim epoch, never the serial. The checkout generation remains fixed until
terminal release or loss. Successor registration is an intermediate step,
not another stock credit. Use a unique disposition per representation and
a unique terminal outcome per checkout across all recovery attempts.
A different request ID cannot evade either uniqueness constraint.

    adopt_player(proof, serial):
        run section 7.4 transaction with the following extra checks
        compare exact live birth, member list and registered control class
        require no overlapping representation or unresolved display handoff
        record the native identity under PLAYER control and PHYSICAL_REGISTERED
        bind checkout and claim atomically, without native creation or tasking

Adoption is an authority record for an existing player aircraft. It gives
no permission to remove or retask that unit. A crew change updates the
membership revision, invalidating an old transfer proposal. Unknown or
mixed group membership blocks transfer for the whole affected group.
A duplicate adoption must match the original receipt and birth. A different
birth requires a separately verified transition even for the same pilot.

### 9.2 Control and return are distinct operations

| Operation | Required evidence before use | Successful observation |
|---|---|---|
| Observe control | Supported build-specific interpretation of all seat, unit and group sources | HUMAN_PRESENT, AI_CONFIRMED, UNCONTROLLED or UNKNOWN with source interval |
| Transfer control | Exact surviving original, proven exclusion of entry, no occupied or uncertain member, supported transfer primitive | Fresh independent proof of exclusive AI control of that same representation |
| Request return | Verified AI control, current eligible HQ, original model, exclusive group and valid role | Supported readback of accepted return assignment or role-specific verified progress |
| Verify arrival | Current aircraft, friendly field, current geometry and occupancy proof | Verified safe parking under section 9.3 |

All native effects remain UNAVAILABLE until demonstrated in the exact
context. A process call returning normally, a missing player name, a
controller handle or movement alone cannot supply control proof.
If DCS already transferred control and that state is verified, skip the
transfer effect. If no supported transfer exists, never experiment on an
occupied or ambiguous unit. No arbitrary route command as a control probe.

    advance_return(r):
        if any step granted but unsettled: resume its verifier only, return
        if any conflicting loss, occupant or continuity evidence: protect, hold, return
        if parking candidate at eligible friendly field: advance parking watch, return
        if original missing: evaluate relinquishment evidence only, return
        if not may_start_recovery(r.checkout): defer, return
        if control UNKNOWN or HUMAN_PRESENT: protect, return
        if control UNCONTROLLED:
            if transfer supported and no prior transfer: propose transfer once
            else hold original against duplicate representation
            return
        if control AI_CONFIRMED and no prior return for this attempt:
            propose one return through the aircraft manager
        else observe existing return without resubmitting it

Each proposal first reserves bounded verifier capacity and persists the
exact intent outside the native callback. Recheck current identity, authority,
normal AC lease, seat exclusion and destination where relevant in the
permitted native turn. A changed HQ before grant invalidates an unissued
destination. After grant preserve the original receipt and reassess the
actual aircraft. No automatic second task, deletion or stock relocation.
A captured destination cannot authorise a local return. If the aircraft
parks at another eligible friendly field, use its observed location.

A verified control transfer preserves the physical claim. A return
assignment never counts as arrival. Uncertain transfer or task outcome
blocks new commands. Continue safe observation under the applicable lease.
If independent arrival evidence later resolves the role, reconcile the
outstanding receipt explicitly before settlement. A pilot who reappears
after grant remains protected even when the aircraft still follows the task.

### 9.3 Parking, relinquishment and absence

    observe_parked(r, sample):
        bind the N02B.2 ParkingWatch to the exact aircraft and membership
        also bind stand ID, field owner revision and N02B.5 CoverageKey
        verify eligible friendly field, compatible stand and ground state
        check motion, runway exclusion and required layers for this role
        account for the exact aircraft as stand occupant, reject other conflicts
        update ordered watch using distinct model times and approved gap
        on missing coverage, movement or changed binding: invalidate current run
        on VERIFIED: retain the evidence for the handoff decision only

Parking an existing aircraft differs from requesting a free stand. Its own
verified presence belongs in the observation. Never demand a free stand flag
for the occupied stand or exclude an object by its name. A nearby location,
taxi stop, runway stop or touchdown alone cannot pass. The legacy 10 model
seconds and 0.5 m/s remain test candidates. An unsupported dwell profile
cannot produce VERIFIED. A historical or duplicate sample adds no dwell.

    prepare_release(r):
        require verified parking, current field eligibility and no live crew
        require original checkout and complete surviving membership
        if still a player object or control uncertain:
            observe supported native slot relinquishment only
        else if independently certified for this player recovery role:
            freeze handoff intent and move claim to HANDOFF_PENDING
            use the approved manager boundary with final same-turn fences
        otherwise hold without removing anything

The normal group remover never handles a player object. For DCS-managed
slot disappearance require an ordered link between the last verified safe
parking, exact departure, surviving airframe and explicit native release.
Absence without a supported release cause cannot establish survival. If the
unit disappears before enough evidence exists, retain the checkout for
review. Absence monitoring begins after the authorised effect or verified
native relinquishment, never during parking dwell.

    confirm_absence(r):
        inspect original group and every frozen member under N02B.1
        require three complete distinct samples spanning at least 4 model s
        require adjacent gaps at most 3 model s and no unresolved event gap
        reject reused names, unexpected members and contradictory identities
        if timed out or evidence conflicts: hold, never repeat removal
        if absence and role relinquishment both proven:
            record ABSENT_AWAITING_SETTLEMENT with immutable references

For example, observations at 0, 2 and 4 after relinquishment meet the time
rule. Samples at 0, 1 and 5 break continuity. The first 0, 2 and 4 sequence
with a missing member lookup at 2 also fails. Recheck field ownership at
commit. Preserve the original parking evidence after removal instead of
demanding another live parking sample from an absent unit.

### 9.4 Select exactly one disposition

| Verified situation | Authority transition |
|---|---|
| Confirmed destruction outside a competing handoff | Retire exact claim as loss once. No stock credit or extra financial penalty. |
| Surviving aircraft safely parked and relinquished at a friendly field | Release to that field once under D62 and D79. Keep any preferred stand as a hint. |
| Away from a safe field, surviving original conclusively relinquished, supported equivalent recovery representation | Transfer the held serial to one reserved successor in the same transaction. No availability interval. |
| Same survivor proof, AI return unavailable, no outstanding effect or successor and valid HQ | Apply the D61 HQ fallback once with explicit destination revision. |
| Presence, survival, control, destination or cause unresolved | Keep the serial unavailable and record the missing evidence. |

Prefer the live original. A replacement requires approved equivalent state
mapping, current placement, entry protection and original absence. The
legacy snapshot alone cannot pass. Bind a new representation under the
same checkout and use the normal single creation and registration watch.
An uncertain or vanished successor cannot trigger another successor or
HQ credit. A verified pre-invocation cancellation releases only the new
reservation after restoring the prior held disposition atomically.
A replacement cannot manufacture a second replacement. Never infer that
a still-live original can be credited to HQ just because AI is unavailable.

    settle(intent, proof):
        in the sole durable authority transaction:
            match immutable request, execution when assigned and proof identity
            if identical committed disposition exists: return original receipt
            if same key with differing evidence: hold conflict for review
            compare current checkout, representation, claim epoch and version
            compare event continuity, seat revisions and destination as applicable
            require no unresolved competing effect, protected occupant or loss conflict
            validate the chosen row and its exact evidence
            consume old disposition once and write exactly one successor state
            persist receipt, current indexes and projection revision together
        publish committed outcome and reconcile stock projection separately

A serial can be available at one location, held by one checkout or lost.
A recoverable successor is still held. A failed native stock update keeps
the affected slot projection closed until readback. Never replay the ledger
credit to repair the mirror. Damage reset follows confirmed parked release
only. Preserve D94 cargo charges independently. No automatic restoration
of expendables from a returned aircraft.

### 9.5 Interruptions and late events

| Interruption | On resume |
|---|---|
| Intent prepared, grant status unknown | Revalidate or cancel only with exact no-invocation proof. Otherwise hold. |
| Grant recorded, native result missing | Invocation possible. Recover original verifier and identity. No repeated command. |
| Native result copied, readback incomplete | Resume bounded verification with original deadline. Timeout remains uncertain. |
| Verified proof durable, accounting missing | Replay settlement using that evidence and current conflict checks. |
| Transaction committed, ACK missing | Republish the same receipt. Do not repeat the effect or credit. |
| Later conflicting loss after release or successor checkout | Freeze affected availability and linked current claims. Protect current occupants. No automatic deletion, reversal or reassignment. |

A death event during authorised removal may result from the removal itself.
Preserve event attribution and distinguish an independently confirmed loss
from an ambiguous cause. Never count both. An old ACK cannot clear a newer
hold. A compatible worker restart rejoins the exact journal under D153.
A new mission generation requires independent reconciliation under Q08.
The supervisor deadline always wins over verification. Battery shutdown
retains uncertainty without prolonging the session to finish a return.

## 10. Revision 3 fixtures

| IDs | Injection | Expected result |
|---|---|---|
| PL64–66 | duplicate adoption, changed birth, mixed group | return existing receipt, reject reuse, deny transfer |
| PL67–69 | missing crew name, verified existing AI, controller call succeeds without readback | unknown, skip transfer, no control claim |
| PL70–72 | crew after grant, HQ changes before grant, alternate friendly parking | protect and reconcile, invalidate proposal, use verified field |
| PL73–75 | own occupied stand, second conflicting occupant, runway stop | check exact occupant, invalidate parking, no release |
| PL76–78 | duplicate dwell time, field validity changes, disappearance before parking proof | no progress, reset watch, retain claim |
| PL79–81 | absence at 0/2/4, absence at 0/1/5, incomplete middle observation | time rule passes only first sequence |
| PL82–84 | death during removal, independent confirmed loss, lost transfer ACK | hold ambiguity, settle once, replay receipt only if committed |
| PL85–87 | live original with no AI, successor registration timeout, fallback competing with successor | no HQ credit, hold, reject second disposition |
| PL88–90 | crash before settlement, failed stock projection, late loss during next checkout | reconcile proof, close scope without extra credit, protect current occupant and hold |

### Offline review

Checked 2,916 combinations of three integer observation times in 0–8 s
and either no missing observation or one missing position. Only 26 met
the timing and completeness conditions. This excludes native identity
and physical evidence checks.

A reduced settlement model covered four outcomes, seven interruption
points, stale identity and conflicting evidence (112 combinations).
With three replay attempts per case, 100 stayed held and 12 produced one
disposition. The model assumes atomic durable writes. It did not inject
faults into a real database or DCS.

A second model permuted release proof, two settlement attempts, a
contradictory loss, the next checkout attempt and an old ACK. All 720
orders ended under review. At conflict, 540 had no credit, 132 had one
unused credit and 48 had a subsequent checkout. None credited twice.
These are synthetic orderings, not observed rates.

## 11. Revision 4 · Final local review

Source baseline e08f0b50. The earlier src/mission/campaign/fleet.lua
375–408 avoided destroying a player after failed spectator enforcement.
Keep that protection. Lines 484–505 recorded cargo, removed the active
binding, tried immediate cleanup after safe parking and otherwise treated
departure as loss. Keep the cargo link and field destination. Replace early
release and assumed loss with sections 7–9. This costs extra observations
but allows reconnect and delayed native outcomes to be distinguished.

### 11.1 Capability and cost limits

Every row begins UNAVAILABLE. Exact build, role, mission context, timing
and callback coverage determine eligibility. READ_ONLY_TEST requires explicit
lab approval and isolated evidence. No test evidence opens normal admission.

| Boundary | Enable only with | On failure |
|---|---|---|
| PLAYER.CENSUS | coherent bounded seat list and join generations | preserve positives, hold negative conclusions |
| PLAYER.UNIT_OBSERVE | exact birth, ordered events and group coverage | protect possible human, hold claim |
| PLAYER.SLOT_CHECK | synchronous local refusal, applicable observer and dynamic-slot mappings | close affected ordinary entry, preserve verified exit |
| PLAYER.TO_SPECTATOR | exact compare before request and later independent assignment proof | no blind retry or destructive cleanup |
| PLAYER.ADOPT | authority transaction, verified join, display and warehouse reconciliation | hold discrepancy, no new unit |
| PLAYER.RETURN | separate control, assignment, arrival and relinquishment capabilities in section 9 | enable only proven steps, never infer next step |

For each step reserve one ordinary N02A record and publication slot.
Do not reserve a chain of dependent native records. Retain each accepted
proof in separately budgeted storage before releasing the source. The
next step uses a fresh record only after its inputs are independently
retained. A verified effect awaiting settlement holds the claim even when
its native record has been reclaimed under N02A.

| Proposed representation | Size and bound |
|---|---|
| Player step request | 256 B header, three 256 B identity blocks, eight 128 B dependencies, eight 64 B revisions = 2,560 B of 11,264 B |
| Inline evidence | 256 B identity, eight 64 B observations, eight 32 B digests, sixteen 32 B references, 512 B status and interval data = 2,048 B |
| Critical transition | 128 B header, six 32 B references, eight 16 B IDs, 64 B status = 512 B |
| Census | one 11,264 B shared slice per credited capture, 10,496 B used at 32 rows. Two simultaneous producer slices reserve 22,528 B. |

Use the normal 2,048 B receipt and immutable publication copy. All numbers
are proposed byte budgets, subject to actual alignment, pinned references
and N03 encoding. Limits count references, never a licence to truncate
crew, membership or event history. If proof does not fit, defer admission.
Critical events use the existing ring. Overflow during a real join must
latch a gap even when no space remains. Stop and entry protection cannot
depend on acquiring a normal slot. No growth beyond N02A arenas.

### 11.2 Order of decisions

    evaluate(checkout):
        latch stop and close new workload before considering any job
        preserve pending effect references independent of crew or power
        if possible human or pending join: assert protection immediately
        if issued: route to original verifier only under permitted lease
        if stop or stale lease or worker not reconciled: no new grant
        if protected or continuity incomplete: no recovery grant
        otherwise apply exact section 9 checks before each proposed effect

The first three actions can coexist. Protection never discards an issued
receipt. Verification routing is not authority to run on battery. The
supervisor owns the sole StopRecord. On unplug at known charge above 30%
with safe readings and save path, allow only its single checkpoint within
10 real seconds of the original trigger. At 30% or below or unknown charge
skip the wait. Urgent escalation supersedes any remaining wait. Never add
a player grace period to shutdown. The ordinary 15 s close window is
independent of the game clock. Replug does not cancel the stop. Require
an explicit launch after the N02A-H stable AC preflight. A compatible
worker handoff preserves identity only within the same running mission.

### 11.3 End-to-end acceptance traces

1. Host starts in Blue Observer. Premature ordinary entry is denied.
   Restore and complete census publish one revision. Cold and hot attempts
   on one serial produce one checkout. A second seat adds zero debits.
2. Pilot exits while another crew member remains. Campaign pilot eligibility
   and crew protection are separate. No takeover. A delayed leave for the
   old assignment cannot remove a new primary or release stock.
3. Last exit at a friendly stand. Dwell passes, native release is observed,
   absence samples pass. Worker changes before accounting. Resume the same
   receipt, settle once locally and publish availability only after readback.
4. Pilot disconnects away from a field. Confirmed AI control permits one
   return request. Reconnect after grant protects the unit and retains the
   verifier. A missing response cannot create a replacement.
5. Unplug during a pending handoff at 25% charge. Close immediately without
   waiting for recovery. A later plug-in cannot restart the mission. Keep
   unresolved evidence across launch without adopting old native identities.
6. Confirmed loss before new birth reconciliation. Hold uncertain scope.
   A similarly named new unit does not inherit loss. Keep the old cargo
   debit and settle the original serial only against exact evidence.

| IDs | Injected cases | Expected result |
|---|---|---|
| PL91–93 | evidence one byte over, page credit unavailable, critical ring full | defer, backpressure, latch gap |
| PL94–96 | outstanding effect with human present, stale worker, missed lease refresh | protect and retain verifier, block new work, close admission |
| PL97–99 | 30% unplug, replug during close, urgent alarm during checkpoint | skip wait, remain stopped, shorten deadline |
| PL100–102 | old mission identity, cargo on return, repeated settlement ACK | reject reuse, preserve debit, no further credit |

Offline review checked storage sums and 512 Boolean combinations of
AC permission, lease, gate, scope, pending join, seat presence, issued
effect, proof and worker readiness. With protection first in the diagnostic
classification, 384 were protected, 64 routed to existing verification,
63 held and one eligible for further checks. This does not measure latency
or execute native effects.

Local player design consolidated. PL01–102 and six traces remain native
specifications. N03 must prove context ordering and bounded encoding, N04
admission and role discovery, N05 retention and unresolved Q08 shutdown,
N07–08 adoption and cargo joins, N10 multiplayer timing, native capability
and supervisor behaviour. No production authorisation.

### D129 compatibility check

Retain the six-second grace after verified last crew departure in advancing
eligible model time. Explicit departure, a recent healthy airborne sample,
fuel evidence and original group absence are necessary for the historical
single same-model unarmed ferry option. Native loss or ejection excludes
replacement. Ejection alone does not settle a financial loss. Preserve one
campaign serial and use a fresh native identity. Exact livery, damage or
loadout replication is not established. Hold unsupported state rather than
asserting equivalence. The verified HQ parking path remains supported in
the design, with D79 local return only for a fully proven friendly field.
Keep an in-progress recovery held at rehost.
