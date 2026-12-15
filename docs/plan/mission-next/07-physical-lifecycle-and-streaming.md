# N07 · Physical lifecycle, warehouse and streaming integration

15 December 2026 · Local design · N02B.1–7 and N05 are normative

## 1. Policy by representation

Earlier src/mission/campaign/streaming.lua 6–7, 170–213 and 242 retains
templates, budgets wakes, disables sleep by default and expands on failed
sampling. Preserve bounded work and the prohibition on retiring under
uncertainty. A global wake on missing coverage can overload a small host.
Instead retain active groups, record gaps and consider only independently
verified wake needs.

The N02 intermediate lines 1650–1704 uses repeated missing observations,
distance checks and 90 seconds of quiet. The existing loop computes minimum
distance from an initially infinite value. Never interpret an empty or
unavailable player list as proven distance. Three missing reads alone
cannot prove a loss or permit regeneration. Preserve the verified stable
member slots in rebuild/territory06.py and N02B.3.

| Representation | Eligibility |
|---|---|
| Active aircraft of every side, including civilians, players and deliveries | D121 never retire by distance. Use landing, release, loss or explicit role handoff. |
| Occupied, pending or ambiguous unit | protect until identity, control and claim agree |
| Friendly ground, service and registered field | retain current physical representation under D121. No generic distance retirement. |
| Eligible hostile garrison | bounded wake and retirement below subject to profile, pinned activity, complete coverage and N02 proof |
| Scenery | N02B.3 separate decorative profile. Disable optional new work first. |
| Inventory, unissued orders and unspawned reserves | authority records only. A display is separately claimed and cannot add inventory. |

## 2. Evidence and scheduling

    StreamKey = (campaign, site, role, template revision, membership revision)
    StreamState = (StreamKey, claim, last verified survivors, loss and recovery masks,
                   desired presence, active pins, quiet start, coverage and proof)
    Pin = (owner operation, generation, reason, scope, release condition)

    review(site, frame):
        fence stale ownership, membership and template revisions
        if physical transition outstanding: continue original verifier only
        if active aircraft or protected role: keep representation
        if uncertain control, event gap or incomplete roster: reset quiet and hold
        if no eligible pilots: suspend new distance work and clear quiet start
        if no verified survivors: mark cleared only with complete disposition
        if pin or current supported demand:
            reset quiet, propose wake only for verified dormant membership
        else if verified active and strictly beyond exit boundary:
            accumulate distinct continuous eligible model samples
            if quiet threshold met: propose retirement review
        else reset quiet and preserve current state

A forced display request is a host-scoped pin, never proof a group exists.
Claims, active transport, service, recovery, capture, pending interactions
and relevant player occupancy take priority over optional release. Use
approved role-specific simulation coverage. An undefined profile cannot
be replaced with a guessed radius. Existing distance constants are reference
behaviour only. Re-entering the outer boundary at equality cancels quiet.
A stationary paused clock earns no dwell. Limit the maximum accepted gap
per profile. Unknown sampling breaks continuity.

Use N06 conservative candidate lookup then fresh native observations.
Maintain an explicit active set alongside the spatial index. A group
outside the latest viewport still receives verification. Rotate pending
jobs by age within priority class, preserve cursors and expose starvation.
Service verifier deadlines first under N02A. Do not turn a callback budget
into a campaign sortie quota. Keep existing content limits separately
versioned pending D150 qualification.

## 3. Physical transition transactions

    wake(key):
        in authority transaction compare dormant claim, proof and exact survivors
        reject active, pending, held, permanently lost or recovered members
        persist one new representation epoch and frozen original member mapping
        recheck placement and ownership at N02B.3 grant
        create once, register exact membership through delayed N02B.1 watch
        make eligible for presence only after complete independent evidence

    sleep(key):
        freeze verified positions, supported condition, membership and pin revisions
        if required survivor state cannot be restored: retain active group
        reserve handoff claim without changing stock, cash or site ownership
        recheck group, control, entrants, activity and same membership at invocation
        retire once, verify whole-group absence under N02B.1
        on verified role handoff commit dormant survivors and close old physical claim
        on ambiguous outcome retain HELD, never spawn a second group

If a player arrives before grant, cancel only the unissued transition.
After grant retain a new wake demand but wait for absence and settlement.
A death during removal needs independent attribution. Never convert a
partial handoff into an automatic fresh group. A later wake restores only
supported surviving members with original slot IDs. A cleared garrison
cannot be rebuilt by streaming. Unverified or virtual defenders block a
negative capture conclusion. A display or queued unit is not physical
friendly presence.

## 4. Stock and ownership boundary

rebuild/lua/foundation.lua 648–673 and 1090–1153 project aircraft stock
and reconcile deliveries. Preserve native readback. Keep aircraft serials,
warehouse quantities and ordered entitlements separate.

    reconcile_location(location):
        pin verified owner generation, binding and affected inventory revision
        compare current native read to the last acknowledged projection
        account for authorised use and any pending handoff or receipt
        if discrepancy lacks a cause: hold affected item, no blind top-up
        if authorised projection needed: dispatch N02B.4 one item at a time
        on complete readback publish new availability at same revision

Ownership changes close dependent admissions before service reconciliation.
Never discard incoming obligations on capture or duplicate them at new HQ.
Stock shown as incoming becomes usable only after its own settlement.
A full ramp cannot erase a paid entitlement. Use stock-only handoff only
when independently verified by the applicable role. Local field spending
and cargo receipts use the same N05 transaction boundaries.

## 5. Acceptance

| IDs | Cases | Expected |
|---|---|---|
| ST01–03 | distant aircraft, inactive camera, empty roster | no distance retirement |
| ST04–06 | equality at exit, gap during dwell, late pin before call | reset, reset, cancel unissued retirement |
| ST07–09 | pin after call, ambiguous death, survivor mapping changed | queue demand, hold, reject stale creation |
| ST10–12 | dormant defenders, released component, duplicate wake | block negative proof, omit component, one claim |
| ST13–15 | storage full, captured destination, mirror mismatch | retain obligation, revalidate, withhold affected availability |
| ST16–18 | worker restart, power stop, lost absence ACK | resume original, deny new effects, reconcile once |

Trace. A group begins with four stable slots. One is confirmed lost and
one recovered. A verified handoff stores only the other two. A returning
player while removal is pending creates demand but cannot cause a second
representation. After settlement the two survivors alone are eligible.

Offline review enumerated 256 combinations of airborne role, pin, crew,
uncertainty, busy state, complete coverage, far position and quiet dwell.
252 protected the current state, three kept it and one could proceed to
further retirement checks. No actual removal was executed. ST01–18,
survivor fidelity, callback cost and ownership concurrency remain N10 gates.
