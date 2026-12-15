# N09 · Campaign economy, objective reviews and task scheduling

15 December 2026 · Baseline 4a4d1b6b · Generic simulation administration

## 1. Source and authority

Use the existing [module contracts](../ai-implementation/README.md),
especially 02, 03, 04 and 07. The planning worker proposes versioned
reviews. N05 alone spends, reserves or settles. No LLM, training, external
inference or raw simulator commands. All examples concern game accounting
and benign logistics. Native simulation remains with DCS.

src/mission/campaign/income.lua preserves period carry. rebuild/economy05.py
uses integer game currency, 600-second periods, doubled oil income and
a flat factory benefit. rebuild/campaign04.py 300–304 applies the prior
territory to the elapsed interval. Keep prospective ownership and explicit
cuts. rebuild/market03.py 85–133 quotes freight and supported aircraft per
unit. Keep the source price scope pending a separate balance decision.
rebuild/sandbox_economy11.py and D105 supersede the historical bankruptcy
path. Zero cash does not terminate the session. No loans or automatic
bailout. Treat any separate last-airbase transition through its own
verified campaign rule, never infer it from the treasury.

## 2. Clock and balances

    advance(previous, verifiedCut):
        require contiguous eligible campaign time and exact prior revision
        oldRate = baseRate * (count(ownedSites) + count(ownedOilSites))
        periods, carry = divmod(previous.carry + creditedSeconds, 600)
        record each crossed boundary once using campaign and period ordinal
        credit periods * oldRate with checked integral arithmetic
        persist new carry, elapsed high water and postings together
        then install verified ownership changes prospectively

Split at ordered ownership cuts. A change at a payment instant applies
after that payment. Carry retains elapsed progress through changes. Keep
fractional microseconds until whole seconds accrue. Do not round each
callback. The starting base pays once like any other site. No retroactive
payment for missing coverage, offline time or an unverified capture.
Use one authority ordering for simultaneous transactions. Outstanding
boundary ranges block spending against uncredited income.

    quote(basket, current):
        require exact catalogue, cost policy, HQ and eligibility revisions
        discount = 10 if at least one verified factory else 0
        unitPrice = max(1, floor(listPrice * (100 - discount) / 100))
        total = checked_sum(unitPrice * positiveIntegerQuantity)
        return frozen quote and its dependencies

The percentage applies only to eligible source catalogue entries. Additional
factories pay normal income but do not stack the discount. Requote pending
drafts when policy changes. Do not reprice committed orders. A host debug
adjustment is a separate authorised posting with matching verified save,
session and journal revision. It cannot take committed or reserved money,
bypass a validation failure or grant a viewer mutation rights.

    cash = opening + verifiedIncome + approvedAdjustments - settledDebits
    headroom = cash - unpaidBindingHolds
    ordinaryAvailable = max(0, headroom - applicableReserve)

Use one active hold per immutable obligation. A guaranteed paid delivery
retains entitlement after supplier acceptance. Other pending aircraft
remain reserved until their confirmed charge point under the order role.
Debit and release the corresponding hold atomically. A lost paid shipment
cannot be charged again. On uncertain receipt retain the hold and do not
fabricate a refund. Merge saved and recent orders by ID, never by adding
their totals. Negative headroom is a reconciliation fault.

## 3. Forecasts and deterministic allocation

D147 separates a planning reserve from binding commitments. The source
Commander cash reserve remains in force. Only an explicitly eligible
planning exception may consume its own soft reserve. Neither policy may
spend more than headroom. Forecasts use closed verified periods and retain
their dependency revision. Recompute on material changes.

    forecast(candidate):
        B = current headroom
        for each bucket in bounded horizon:
            add expected income from the verified schedule
            subtract predicted recurring costs not already paid or held
            subtract scheduled commitments not already counted
            test candidate once at this date against later remaining commitments
        report earliest feasible date or deferred with limiting reason

Do not count a forecast as present stock. Example from module fixture F20:
250,000 cash, 180,000 price and 75,000 planning reserve leave a shortfall
of 5,000 now. A later net 55,000 gives 305,000 before purchase. Recheck
on receipt. With 100,000 already held, current headroom is only 150,000
even under an exception.

    allocate_batch(requests):
        order by descending fixed-point priority, stable task ID and attempt
        for each request:
            replay exact existing outcome and continue with next request
            verify epoch, affected revisions, all gates and supported capability
            aggregate duplicate stock lines with checked sums
            reject duplicate serials within the request
            in one writer transaction compare current headroom and balances
            reserve all required assets and cash together or reserve nothing
            record reasons and affected dependency keys for deferred work

A rejected or duplicate first item must not terminate the batch. A stale
global revision unrelated to the proposal does not invalidate it. Changes
to a cited balance, role or location do require a fresh comparison.

## 4. Review scheduler

    invalidate(key, version):
        for each dependent ID using a resumable reverse index:
            raise its dirty revision, enqueue once unless already scheduled

    cycle(allowance):
        advance due queue by (campaign time, class, stable ID)
        pop next runnable item in stable FIFO order
        if affected versions changed: discard only speculative cursor
        take one bounded evaluation step and charge its cost
        if unfinished: move continuation to tail
        else publish only if all cited inputs still match
        yield on allowance or real watchdog deadline between steps

Use checked integer basis points and one final round-half-up for weighted
reviews. Missing inputs remain UNKNOWN. Expired facts retain historical
identity without current eligibility. Persist the rule version, deterministic
random stream position where applicable, due times, dependency revisions
and accepted outcome. A superseded calculation cannot advance committed
random state twice. The 256-step comparison budget limits computation only.
257 independent one-step reviews leave one queued after a full cycle.

    validate_graph(template):
        reject unknown schema, duplicate nodes or edges, missing endpoints
        compute indegrees, push zero-degree nodes into stable min-heap
        repeatedly remove lowest ID and decrement each sorted successor
        if emitted count differs from node count: reject cycle before reserving

Gate results are MET, UNMET, UNKNOWN and UNSUPPORTED. Only MET permits
progress. An unknown high-priority node cannot block unrelated eligible
work. A receipt for physical registration does not complete a subsequent
delivery or storage node. Node identity survives retry. Attempt identity
changes only after confirmed non-effect and an explicit new decision.

| State | Evidence required to advance |
|---|---|
| Pending | all required gates and atomic reservation |
| Reserved | durable outbox entry before submission |
| Submitted | verified active or complete receipt, or exact rejection |
| Verified active | role-specific completion or confirmed failure |
| Held | explicit reconciliation of original effect, no inferred success |
| Complete, failed or cancelled | immutable outcome, revised work gets linked new identity |

A verified unsent cancellation releases only its own reservations. Retain
issued tasks across worker replacement. Stop new proposals on power loss.
No pilot pause stops new campaign reviews while session and receipt
maintenance remain governed by the independent safety lease.

## 5. Verification

| IDs | Inputs | Expected |
|---|---|---|
| EC01–03 | oil plus two factories and HQ, zero cash, price 1 | five base rates and one discount, continue, minimum price 1 |
| EC04–06 | carry 599 plus 1, simultaneous ownership change, repeated cut | one old-rate payment, prospective change, no replay |
| EC07–09 | 70,000 then 40,000 against 100,000, stale quote, overlapping items | second deferred, requote, aggregate first |
| EC10–12 | duplicated accepted request, uncertain callback, changed worker | continue batch, retain hold, original receipt |
| EC13–15 | cycle, absent predecessor, unknown high priority | reject, defer, permit independent eligible work |
| EC16–18 | 257 reviews, changed input, expired observation | retain continuation, recompute affected job, unknown |
| EC19–21 | late forecast income, exhausted reserve, battery stop | no early spend, respect real headroom, suspend proposals |

Offline tests used source income and price functions for 4,800 carry
and elapsed combinations and 20,000 price/discount pairs. A four-site
example at base rate 100 yielded 500 and 10% discount. Independently
checked Kahn ordering against exhaustive permutations for all 4,096
directed graphs without self-loops on four nodes. Both recognised 543
acyclic graphs. These checks cover arithmetic and graph validity only.
EC01–21 and integrated planner, performance and economy proof remain open.
