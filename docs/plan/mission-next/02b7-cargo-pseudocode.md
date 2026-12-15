# N02B.7 · Player cargo and field receipts

15 December 2026 · Local design · Source baseline 9cea414c · Pseudocode only

## 1. Scope and source comparison

D94–97 separate an aircraft's cargo from its checkout, local supplies from
HQ funds and service availability from construction. The authority owns
balances. N02B.6 owns player identity. N02B.3 owns ground placement and
registration. The cargo manager binds them without authorising a second
spawn, warehouse debit or new vehicle purchase.

| Reference | Preserve | Change and reason |
|---|---|---|
| src/mission/order.txt, legacy/ctld.lua 97–108 and 182–185, campaign/fleet.lua 484–505 | aircraft eligibility, cargo identity and departure linkage | Current supplies are virtual deposits. A parallel legacy crate owner could double issue them. |
| rebuild/ground06.py 195–225, src/Commander/GroundCatalogue.json | generated allowed amounts, unit masses and recipe links | Pin one catalogue revision across menu, admission, restore and settlement. |
| rebuild/lua/supply_transport.lua 10–82 | stock conservation, field cap, package identity, loaded cargo remains charged at rehost | Persist pending mass effects separately. A restore cannot turn an uncertain effect into a delivered one. |
| Same 87–142 and 144–234 | exact carrier checks, one active load, distinct package unload and field routes | Current mass setter accepts a protected call with no explicit false result. That does not verify mass. Avoid compensating writes on ambiguous placement. |
| Same 249–297 | native group F10 actions and stale menu removal | Revalidate live membership at execution. A ten-second missing roster interval alone cannot prove loss. |
| Same 301–335 | deposits and funded foundation | Reserve complete receipt set before native creation. A nearby guide has no spending authority. |

The legacy saved states l, x, f, b, d and u denote loaded, lost, field,
field funding, direct FARP deposit and deployed package. In source the
transport debit excludes u because construction then carries the cost.
A second independent debit for u would double charge. Do not silently
interpret an older snapshot as evidence of new intermediate phases.

## 2. Profiles and capabilities

| Carrier model | Supply points per permitted load | Separate package capacity in kg |
|---|---|---:|
| Mi-24P | 25, 50, 100 | 800 |
| UH-1H | 50, 100, 200 | 800 |
| Mi-8MT | 100, 250, 500 | 800 |
| CH-47Fbl1 | 250, 500, 1,000 | 5,000 |
| C-130J-30 | 250, 500, 1,000, 2,000 | 15,000 |

Source profile only. Supplies weigh five game kg per point. Unit packages
use the separate catalogue mass, never their price multiplied by five.
The two capacities are independent. Apply the exact list, not every smaller
amount. Loading a package and supplies together is unsupported. These
profiles grant neither an aircraft nor a fixed-wing FARP slot.

| Boundary | Proof before enabling |
|---|---|
| CARGO.MENU | group generation and exact menu ownership, bounded registration, supported cleanup and current group authorisation |
| CARGO.OBSERVE | current checkout, carrier birth, live group, role permission, terrain and stationary evidence |
| CARGO.MASS | exact aircraft, exclusive mass ownership, verified baseline and independent before/after evidence in kg |
| CARGO.DEPOSIT | verified mass clearance, unchanged authorised destination and reserved capacity |
| CARGO.PACKAGE | verified mass clearance and N02B.3 paid package handoff |
| CARGO.FUND_FIELD | exact deposit set, one N02B.3 foundation and verified service prerequisites |

Native profiles start UNAVAILABLE. No known independent mass readback is
established here. Disable affected load, unload and restoration effects
until proven. Neither callback success nor a shadow number proves native
mass. Do not silently replace mass handling with weightless cargo. A
separate mass writer or unaccounted pre-existing load blocks the carrier.
A named setter must prove binding continuity through invocation. Read-only
status can explain the reason while mutations remain closed.

## 3. Transaction and state model

    CarrierKey = (Checkout, ClaimRef, Birth, membership revision, model)
    MenuKey = (session, group generation, CarrierKey, menu generation)
    CargoKey = (campaign, receipt ID, checkout generation)
    Action = (RequestKey, CargoKey, expected revision, action, payload digest)
    MassIntent = (Action, CarrierKey, beforeKg, afterKg, ownership revision,
                  native execution key, proof references)
    Destination = (kind, stable ID, generation, owner revision, capacity revision)

Menu events enqueue typed requests. No mass writes, ground creation or
blocking persistence in callbacks. A group menu may not identify the
individual caller. Require verified group-wide permission and exactly one
eligible carrier for that menu, otherwise status only. Never infer a pilot
from the first roster row. A stale menu cannot act on a new group ID.
Retain the original decision for exact request replay. Conflicting reuse
of a request key holds the affected action. A double click with a new key
must still pass the active cargo and revision checks.

    load(action):
        require current gate, verified checkout and complete eligible crew
        require original carrier landed and stopped at authorised HQ
        verify exact model, source stock, allowed load and supported mass
        for unit cargo pin ordered recipe, price, model mappings and capacity
        transaction:
            compare carrier and catalogue versions, reject existing load or hold
            reserve source points once and claim carrier cargo slot
            reserve record, evidence and native verification capacity
            persist LOAD_PENDING with original baseline and requested mass
        invoke one bounded mass step through N02A after fresh local checks
        on verified target: atomically convert reservation to debit and ABOARD
        on proven non-effect: cancel reservation and load claim once
        on uncertain result: retain reservation and claim in MASS_HELD

The reservation removes funds from spendable stock immediately. Converting
it to a debit does not subtract them again. A verified mass change followed
by a disconnect still requires durable debit reconciliation. If verification
is absent keep the amount unavailable. Record the exact original baseline.
Only a proven Stasi-owned zero baseline is supported by this first profile.
Never clear unrelated cargo.

    unload(action):
        require ABOARD and exact carrier, original checkout and current stop
        bind one legal destination, reject route incompatible with cargo kind
        transaction: compare cargo revision, reserve destination and MASS_PENDING
        recheck movement, binding, permissions and power immediately before call
        request baseline mass once, retain intent through readback
        if proven non-effect: release destination, return to ABOARD
        if uncertain: retain both claims, stop
        persist MASS_CLEARED and its immutable proof before destination effect
        if carrier or destination no longer eligible: UNPLACED_HELD, stop
        if supplies: commit exactly one field or FARP receipt
        if package: submit exactly one paid N02B.3 registration intent

After clearing mass, refusal of a ground proposal does not put the cargo
back aboard. Restoration would require a distinct authorised effect with
verified no placement, unchanged carrier and complete mass proof. Keep it
disabled by default. Ambiguous creation retains both the package claim and
cargo. Complete registration converts spend attribution exactly once.
Never try a different site after uncertain invocation.

## 4. Destination decisions

    choose_farp(position, amount):
        enumerate complete current registered friendly living fields
        filter within 150 m and usable storage, including incoming reservations
        rank by squared distance then stable field ID
        pin selected binding and compare ownership again at commit
        reject rather than silently redirect after selection changes

    place_deposit(position):
        round horizontal coordinates as floor(value + 0.5)
        inspect the four source offsets (+35,0), (-35,0), (0,+35), (0,-35)
        use N02B.5 terrain and whole footprint coverage
        if coverage missing: retain candidate, yield for evidence
        find first eligible existing deposit within 100 m in stable receipt order
        if merging: repeat placement and domain checks at actual merged coordinates
        compare area revision and capacity, reserve final cell before mass change

The current code checks the offset before snapping to another coordinate.
A valid offset cannot certify the merged position. Serialize nearby inserts
against the observed neighbourhood revision, including empty searches.
A virtual cache holds at most 2,250 points at one location. Local FARP
stock is capped at 2,000. No HQ return action is defined by this profile.

    reserve_field_build(centre):
        freeze exact rounded centre and complete set of unspent deposits within 150 m
        require 250 <= sum <= 2250, no conflicting build or reserved receipt
        atomically compare area revision, claim each receipt and one foundation ID
        submit N02B.3 field creation with immutable funding references
        on complete verified handoff in one transaction:
            consume the exact deposits, attribute 250 to construction
            set opening local balance to sum minus 250, retain all links
        on proven non-effect: release only this reservation
        on uncertainty: hold deposit set and foundation together

Do not silently choose a subset to fit an overfunded radius. Recheck the
scope before grant. After grant a new deposit cannot be included in the
original sum. A confirmed foundation alone does not unlock aircraft,
service, warehouse or local spending. Keep N02B.3 included services distinct
from paid recoverable components.

    spendable = openingLocal + settledDirect - committedLocalSpend
                - outgoingReservations
    freeIncoming = 2000 - (openingLocal + settledDirect - committedLocalSpend)
                   - incomingReservations

Pending outgoing spend cannot create incoming capacity. A direct deposit
uses one reservation and converts it to settled stock once. Failed mirror
publication cannot replay that credit. Handle capture against the original
owner revision and territory contract, never an implicit HQ fallback.

## 5. Interruption and restore

| Last durable phase | Recovery action |
|---|---|
| Reserved with affirmative no-invocation proof | cancel only the relevant reservation once |
| Setter possibly invoked | freeze carrier and funds, recover original proof or hold |
| ABOARD in same running mission | D153 rejoin original checkout and mass evidence before resuming |
| Confirmed loaded cargo at actual rehost or confirmed last-crew disconnect | retain D94 debit, close as lost once, never blindly zero another occupant's mass |
| Cleared with no committed destination | hold as unplaced until original destination and effect reconciled |
| Registration invoked | follow original native verifier, forbid a second creation |
| Terminal receipt with lost reply | replay same result, no balance change |

A transient missing seat or a departing second crewmember is not a confirmed
carrier disconnect. Separate financial loss from physical mass cleanup.
An unverified residual load holds the affected carrier against unsafe
reissue. A new occupant cannot inherit the old menu. D153 worker handoff
is distinct from a new mission generation. Stop new work on power loss,
retain intent and obey the single N02A-H stop deadline.

    validate_restore(snapshot):
        verify schema, catalogue, unique receipt IDs and monotonic revisions
        join original checkout, mass intent, source debit and destination link
        reject duplicate component claims, destination generations or funding reuse
        recompute all source holds, local balances and exact field funding sums
        compare authoritative debit total including transferred package costs once
        quarantine malformed or incomplete scopes before enabling menu mutation

The current source accepts at most 512 transport records and a 24,000-byte
legacy input. These are independent constraints. Preflight encoded bytes
before accepting another load. Never trim old receipt IDs or silently reset
stock at capacity. N05 owns future compaction and durable tombstones.

## 6. Bounded execution and acceptance

Supply transport uses the existing 11,264 B payload. Proposed header
256 B, carrier and destination 256 B each, eight 64 B dependencies and
512 B action data total 1,792 B. A maximum legacy 512-receipt selection
uses 8,192 B for 16 B IDs, total 9,984 B. Pin immutable versions and
the selection digest separately. Any unrepresentable selection is held.
Do not embed ground definitions or duplicate a census. The ground manager
takes a separate request against retained proof. Inline evidence budget
is 256 B header, eight 64 B facts, sixteen 32 B references, eight 32 B
digests and 512 B status = 2,048 B. N03 must measure actual encoding.

Charge one bounded selection row per visit, preserving the original area
epoch, cursor, running checked total and deadline. Revalidate frozen set
by authoritative revision at commit. Do not lock the native callback for
a 512-row scan. Return a pending status while evidence is incomplete.

| IDs | Cases | Expected result |
|---|---|---|
| CG01–03 | stale group, shared ambiguous group, duplicate click | no old action, status only, one cargo |
| CG04–06 | unsupported smaller amount, exact capacity package, supply/package mix | reject, permit profile check, reject |
| CG07–09 | setter returned nil, external mass present, name reused | unknown, block, reject old binding |
| CG10–12 | verified load then disconnect, worker handoff, second crew leaves | charge once, rejoin, preserve load |
| CG13–15 | movement after clearing, timeout after spawn, duplicate registration | unplaced hold, no retry, one link |
| CG16–18 | direct balance 1,975 plus 25, plus 50, simultaneous last space | accept exact fill, reject overflow, one reservation |
| CG19–21 | invalid merged position, new neighbouring deposit, unknown coverage | reject, re-evaluate, retain cursor |
| CG22–24 | 249, 250, 2,250 funding points | insufficient, zero local, 2,000 local |
| CG25–27 | 2,251 funding, two builds sharing receipt, capture before commit | reject, one winner, hold ownership change |
| CG28–30 | malformed snapshot, 513th legacy receipt, saved package link reused | reject, defer, quarantine |
| CG31–33 | mass proof lost on stop, restored loaded receipt, stale terminal ACK | hold, no refund, no repeat credit |
| CG34–36 | incomplete service, failed stock mirror, failed restoration | keep disabled, no duplicate credit, hold mass |

Trace A. A 100-point load reserves 100, then converts it to a single
debit after verified 500 kg. A FARP with 1,900 available and no holds
reserves 100 incoming. After verified clearance and commit it has 2,000.
Losing the reply changes neither balance.

Trace B. Two deposits of 150 and 200 fund one field. Two simultaneous
builds compete for the same receipts. One wins. Verified handoff leaves
100 local and 250 spent. A worker restart before verification resumes the
same foundation request. Partial registration leaves both receipts held.

Trace C. Package mass is cleared and creation invoked. A crew change and
worker disconnect follow. Protect the new occupant, resolve original
registration under N02B.3 and never issue another mass write or spawn
from a missing reply. A verified success transfers cost once.

Offline catalogue check found five models, 16 exact supply options and
13 mass-compatible carrier/package pairs out of 20. Arithmetic tested
all 16,008 starting balance and amount combinations (11,883 fit) and
funding totals 0 through 2,300 (2,001 within the numerical bounds).
A reduced two-request model checked 20,736 combinations of starting
balance in 25-point increments, amounts, settlement order and cancellation
of the first request, with repeat settlement attempts. No balance plus
reservations exceeded 2,000. These checks do not validate DCS mass.

Local design complete. CG01–36 and three traces are unexecuted native
specifications. Reopen on any incompatible mass or identity evidence.
N03 owns packing, N04 capability discovery, N05 durability, N07 field
integration, N08 crew permissions and N10 interruption and native tests.
