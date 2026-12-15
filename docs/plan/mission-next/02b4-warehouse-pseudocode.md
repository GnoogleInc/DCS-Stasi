# N02B.4 — Native warehouse observations and stock projection

15 December 2026. Design only. Runtime source baseline [593a0923](https://github.com/GnoogleInc/DCS-Stasi/tree/593a09238361fea64b82f5abe3edeb33e5edfce97e0c1d2a68fb8a76c76588c2). Apply [N02A](02a-native-foundation-pseudocode.md), [host protection](02a-host-safety-pseudocode.md), [entity claims](02b1-native-entity-lifecycle-pseudocode.md), [field geometry and identity](02b2-aircraft-airfield-pseudocode.md) and [ground field proof](02b3-ground-static-pseudocode.md). All native changes remain disabled pending evidence.

## 1. Source audit and selected changes

| Source | Finding and decision |
|---|---|
| src/mission/legacy/warehouse_manager.lua 467–505 | The earlier restore compares counts, skips equal entries and treats a failed comparison as an empty table. Keep difference-only writes. An unreadable baseline cannot permit a write. |
| rebuild/world04.py 159–185, 189–220 | Preparation scrubs aircraft, requests finite aircraft and munitions and unlimited fuel. Validate actual prepared field records. Template intent alone cannot certify a dynamic field. |
| rebuild/warehouse_catalog.py 9–32, 54–71 | Four leading keys plus sorted additions, unique native keys, active count bounds, availability mask and exact template replacement. Inspect the generated block before judging the four-key fallback. |
| rebuild/lua/warehouse_catalog.lua 20–35, 109–159, 181–203 | Support is initialised from a resource map and a warehouse. Unsupported reads may substitute saved quantities or zero. Keep prior entitlement separate from native evidence and bind capability per location. |
| Same 161–179, 204–231, 292–317 | HQ and secondary share helpers. Utility sweeps and captured-site loops can process many entries. Schedule bounded work by binding and recheck ownership before every effect. |
| Same 238–259 and rebuild/lua/foundation.lua 1135–1165 | Paid order survives supplier loss. A failed additive batch can leave some increments applied before an absolute target is checkpointed. Preserve the guarantee with durable line decisions and a distinct availability state. |
| foundation.lua 646–674 | Aircraft publication enumerates inherited keys, targets unknown aircraft at zero and suppresses credit while slots settle. Keep exhaustive coverage and the no-early-credit rule. |
| rebuild/lua/ground_construction.lua 146–171, rebuild/ground_manager.py 48–57 | Field registration and captured ownership need separate warehouse proofs. Rebinding must invalidate old support and readiness. |

A native count is evidence about a specific simulator location. The campaign owns durable entitlements, claims and funding. Aircraft availability is derived from eligible fleet claims. Finite consumable counts can change through native use. Utility reserves, unlimited fuel and general construction supplies have separate semantics. Never add a saved snapshot to its native projection.

## 2. Identity and proof types

```text
WarehouseKey = (SessionKey, FieldBindingKey, WarehouseGeneration)
Scope = (WarehouseKey, OwnerRevision, CatalogueRevision, PolicyRevision)
ItemKey = (CategoryId, CatalogueId, NativeKeyRevision)
StockKey = (Scope, ItemKey)
Mode = FINITE | UNLIMITED | UNKNOWN
Support = SUPPORTED | UNSUPPORTED | UNREADABLE | CONFLICT
Quantity = KNOWN(U32) | UNKNOWN(reason) | UNBOUNDED
Sample = (StockKey, Mode, Support, Quantity, Sequence, ModelUs,
          CoverageRevision, Source, ValidityMask)
Coverage = (Scope, ScanId, ProducerGeneration, DictionaryDigest,
            RequiredSetDigest, ObservedSetDigest, FirstSeq, LastSeq,
            NativeChangeFence?, MissingMask, Complete)
LineKey = (CampaignId, IntentId, OriginalLineOrdinal)
Projection = (LineKey, StockKey, PriorStockRevision, BaselineProof,
              ExpectedBefore, ExpectedAfter, Purpose, RequestKey)
```

WarehouseGeneration advances on physical replacement, uncertain continuity or changed binding. A field alias must resolve through the approved field binding. Never use location text, proximity or a saved native pointer as authority. If supported native identity cannot distinguish replacement, disable continuity-dependent writes. A field under construction may receive an inspection-only provisional key from verified static and airbase evidence. This breaks the cycle between field registration and warehouse inspection. Promote it only in the transaction committing that same FieldLink and warehouse proof. Invalidate on any change. No projection into provisional fields.

| Evidence | Classification | Consequence |
|---|---|---|
| Verified finite mode, exact supported key, valid integer zero | KNOWN(0) | eligible empty count |
| Known unlimited mode | UNBOUNDED | cannot satisfy finite stock or empty field proof |
| Missing category, failed API, unknown mode or incomplete enumeration | UNKNOWN | no zero substitution or write |
| Catalogue key absent from complete supported map | UNSUPPORTED for that binding/build | block affected purchase, preserve saved entitlement |
| Map and direct read disagree or key alias ambiguous | CONFLICT | hold affected category |
| Cached desired value with no native sample | entitlement only | never advertise as observed or available |

Require native integers 0 through 1,000,000 for the inspected finite item protocol. Reject nonfinite, fractional, negative and out-of-range values. Do checked addition before creating any line. Unknown native keys must be preserved in coverage. A key outside the catalogue cannot silently become renewable. Airframe keys follow the aircraft policy even when absent from the market.

## 3. Operation and resource contract

| Operation | Class and phase | Bound |
|---|---|---|
| WH.INSPECT | NORMAL in READY or explicit restore observation in RESTORING | one scoped page of evidence |
| WH.AUDIT | OPTIONAL READY | read-only page with cursor and age |
| WH.RESTORE_ONE | NORMAL RESTORING, RESTORE_ONLY | one absolute target, exact restore permit |
| WH.PROJECT_ONE | NORMAL READY | one approved delivery, capture initialisation, aircraft projection or inherited-stock correction |
| WH.UTILITY_ONE | OPTIONAL READY | one approved renewable item, never a paid item |
| INTERNAL.WH_VERIFY / INTERNAL.WH_RECONCILE | ESSENTIAL in allowed contexts | one outstanding execution or precise held case, read-only |

All writes use N02A invoke_once. Internal checks cannot request a new projection or start a background census. Pre-READY reads require the specific permitted startup observer context. The observer exception never permits a write. Startup aircraft or stock writes require restoration authority. No generic item setter, arbitrary delta, caller-selected native key or category wipe.

Candidate inspection page = 128 B header + 32 × 48 B rows = 1,664 B. A row carries item ID U32, flags U32, quantity U32, reason U32, sequence U64, model time U64 and evidence reference Id128. Scope, catalogue, request and scan references live in the header. A single-write descriptor reserves 256 B for scope and immutable identity, 128 B for four digests, 64 B for counters/values and 64 B for four proof IDs. Total 512 B. Single-write evidence reserves 128 B header, two rows and six 32 B proof digests, 416 B total. Zero padding, validate all lengths and references. Use N02A buffers and backpressure. No extra arena. Native inventory tables created before paging require independent worst-case allocation and timing measurement. Slicing a returned table does not bound the native call.

```text
inspect_page(job):
    check same session, binding, owner, catalogue, policy and cursor
    reserve output and scheduler allowance before reading
    resolve current warehouse in permitted context
    for each due requested key up to page capacity and work allowance:
        validate exact dictionary entry and category mode
        copy typed direct result or explicit unavailable reason
        record sequence, coverage and sample age
    emit actual covered range and next cursor
    no progress -> yield with reason, never skip unavailable keys

finish_scan(job):
    reject mixed generations, conflicting duplicate pages, gaps or overflow
    require exact requested set and validated end of enumeration
    require independent category completeness for inherited keys
    if no proven stable change fence across pages:
        classify as time-series only, never one atomic inventory
    publish revision only after completeness and current binding checks
```

Allow identical retransmission of a page by exact digest. A mutable native world can change between two identical reads. For an atomic claim require a proven stable revision, exclusive validated quiescence during restore or one supported coherent observation. Otherwise use independently current per-item evidence only. If a full proof is mandatory, keep the affected readiness gate closed. Do not assume player slot closure also excludes native AI or automatic resupply.

## 4. Guaranteed orders and interrupted writes

Use separate campaign and native states. A paid manifest remains owed when the supplier disappears. When delivery is due, authority records the entitlement once. Only verified projection makes that quantity usable locally. Present unprojected amounts as pending or under review. Never count an entitlement again in both incoming and spendable stock.

```text
record_delivery(order):
    transaction:
        if prior matching order and manifest digest: return existing result
        if reused ID with different manifest: hold and report conflict
        require original debit and valid destination decision
        combine repeated item keys using checked sums, retain source line links
        persist guaranteed entitlement and ordered line keys exactly once
        set delivery = OWED, projection = PENDING

prepare_projection(order):
    pin destination HQ, binding, ownership and policy revisions
    preflight all nonzero lines for support, finite mode and capacity
    if any blocked: retain entitlement, issue no writes
    for next unsettled line in deterministic order:
        require no outstanding or held predecessor touching this stock scope
        read current count and establish exclusive change evidence
        target = checked current + original unprojected quantity
        transaction: pin baseline, target, proof, stock revision and intent
        submit one immutable request

before_grant(line):
    verify authority, capabilities, HostGuard and current physical binding
    reread item, category mode, scope, slot constraints and change fence
    if intervening change: deny before invocation, invalidate baseline
    if queued restore became redundant: withdraw before grant and reassess
    require current == ExpectedBefore and exclusive change evidence
    return prepared operation to N02A for one approved absolute set

verify_line(line):
    sample exact key under same generation and continuity proof
    if identity changed or competing use cannot be excluded: UNCERTAIN
    if exact target and supported attribution:
        via authority disposition transaction: mark line APPLIED, advance stock revision once,
                     consume only corresponding pending entitlement,
                     publish new observed availability and persist disposition
    otherwise wait within verifier contract, then hold
    ACK only after durable disposition or durable unresolved hold
```

The no-work comparison happens in planning. A queued obsolete request is withdrawn under N02A before recording any no-work result. Equality alone never proves an owed delivery was applied. Absolute set is a candidate only where competing native changes can be excluded for the complete read/write/verify interval. If live exclusivity cannot be proved, queue the entitlement for an eligible controlled window. Do not overwrite player consumption. A separately proven additive route would require its own capability, evidence and review. No additive replay or automatic absolute correction after ambiguous invocation.

Candidate verifier target first permitted subsequent callback, then 2 model seconds, inclusive 10 s deadline. Immediately close on proven conflict. Missing coverage cannot mature into success. A terminal native exception remains terminal. Later proof goes to a separate held case. Wall-time safety drain never waits for that deadline.

| Interruption | Recovery |
|---|---|
| Before durable intent | no grant possible, plan from fresh evidence |
| Durable but unsubmitted | require transport proof of non-submission before dispatch |
| Queued, withdrawal acknowledged before grant | release operation reservation only, keep entitlement |
| Granted, result lost | recover original execution and change history, hold without replay |
| First lines verified, next line uncertain | preserve applied prefix and freeze remaining order work. Never roll back verified lines. |
| All lines committed, ACK lost | return original disposition and repeat exact ACK only |
| Native use after verified application | newer count supersedes projection. Do not refill from old target. |
| Rehost with unresolved previous use | resolve old effect and use history before constructing new absolute target. Never reuse native IDs. |

One authority transaction finalises a parent when every child is durably accounted. If unverified stock is physically accessible, Commander must flag the discrepancy and close affected admissions where possible. A ledger hold cannot prevent DCS from using native stock already present.

## 5. Restore, capture and access

1. Load campaign revisions, prior line dispositions, protected claims, catalogue and unresolved scopes. Reject incomplete saved vectors. Preserve unsupported quantities without exposing them as usable.
2. Resolve HQ first. Establish actual category modes, inherited inventory coverage and per-key support. Verify native field identity and owner. Build difference-only restore work. A known new captured location requires an explicit authority opening balance. Missing saved data for an existing location is a restore fault, never an instruction to adopt inherited stock.
3. For finite inventory apply only approved targets and explicit inherited-stock corrections. Do not infer expendability from a string prefix alone. Unclassified items hold the affected policy gate. Keep renewable keys disjoint from finite keys. Never change global unlimited flags at runtime to satisfy one item.
4. For aircraft compute the union of all native aircraft keys and authoritative fleet keys, including inherited modules. Unknown unowned types target zero under the approved aircraft policy. During unresolved slot transitions prohibit credit. Require separate proof that a restrictive correction cannot affect an active occupant. A warehouse count never creates a persistent aircraft serial.
5. Require complete current HQ stock, aircraft publication and restored local prerequisites for the single D123 readiness authority. Distant location failures stay local unless scope is unknown. Do not allow slot access to an unverified local warehouse. Optional audits and renewable sweeps cannot publish READY.
6. Capture or HQ relocation fences the old owner revision. Suspend dependent grants, finish old receipts under their original identity and reconcile transfers. Do not silently move paid orders to a new binding. Require a durable routing decision before projection. Do not copy an HQ support mask or fallback count to a secondary site.
7. Utility policy uses approved renewable keys and finite target reserves. Preserve the current 100,000 and 1,000 target classes as provisional catalogue policy. Skip if already at or above target. A failed refresh cannot be reported as unlimited availability. Keep fuel mode separate.
8. Rotate site and item cursors with explicit backlog age. Prefer readiness-critical local inspections, then paid settlements and captured-site work, then optional audit. Retain the existing 10 s ordinary sync and 60 s local utility review as scheduling candidates. Prevent starvation by carrying cursor and age across ticks. On power denial stop all new work, including utility refresh. Checkpoint pending line identities through bounded essential drain.

## 6. Adverse fixtures and worked traces

Each cell below names an independent proposed check. These are specifications, not executed simulator tests.

| IDs | Cases in order | Expected outcomes in order |
|---|---|---|
| WH01–04 | finite zero, absent category, unlimited mode, false API result | known zero, unknown, unbounded, unreadable |
| WH05–08 | negative, fractional, NaN, 1,000,001 | reject each count without a corrective write |
| WH09–12 | duplicate native key, zero mass, changed catalogue, unknown alias | reject configuration, reject configuration, invalidate scan, hold scope |
| WH13–16 | identical page, changed duplicate, page gap, mixed owner | deduplicate, conflict, incomplete, discard scan |
| WH17–20 | empty secondary, HQ-only support, lost field identity, provisional field | require complete proof, re-probe locally, invalidate generation, inspection only |
| WH21–24 | equality on restore, equal count after lost grant, concurrent use, target overflow | skip verified no-work, hold, deny or reconcile, no batch dispatch |
| WH25–28 | duplicate order, changed manifest, duplicate item rows, missing debit | return prior result, freeze, combine checked totals, no entitlement |
| WH29–32 | failure before grant, exception after grant, worker replacement, lost ACK | retain owed quantity, hold, reconnect to execution, no rewrite |
| WH33–36 | inherited aircraft, unknown occupant, stale friendly ownership, remote read fault | restrict safely, deny credit, invalidate, isolate site |
| WH37–40 | utility overlaps paid item, high utility count, unsupported refresh, fuel unlimited | reject overlap, skip, show degraded, no finite credit |
| WH41–44 | battery mid-batch, paused verifier, late evidence, repeated callback | no next grant, drain independently, reconcile only, no duplicate settlement |
| WH45–48 | incomplete prior save, captured balance missing, concurrent native refill, unclassified inherited key | block affected restore, require decision, hold attribution, hold policy gate |

**Partial delivery.** Initial counts [6,8,3], cargo [4,2,1]. The first target 10 verifies. The second call loses its response. Keep first applied, second held and third pending. A later reading of 10 on the second key cannot prove causality without continuity. If the first count has since fallen to 7, do not rewrite it to 10. Resume only the remaining independently eligible work after reconciliation.

**Stale secondary.** A saved entitlement of 12 survives a failed lookup. Show 12 saved, native availability unknown. HQ support for the same key cannot unlock that secondary. A subsequent valid finite zero is new evidence and requires restore or consumption reconciliation according to phase.

**Inherited aircraft.** Native enumeration reports 16 aircraft of an unowned type. The fleet has no eligible serial. Deny slot admission. Only a safely verified correction to zero plus complete current publication permits that part of readiness to pass.

**Power cut.** A line has been granted when the receiver observes lease revocation. Keep the original execution identity and any returned proof. No next line or utility sweep may run. A later explicit launch starts with unresolved dispositions before any restore.

## 7. Evidence and remaining gates

Offline inspection of CampaignDefaults.json at the baseline found 484 finite-market catalogue entries, 484 distinct native item strings, positive integer masses throughout and 50 starting keys all within the catalogue. That is 16 pages at 32 rows, with four rows in the final page. Actual support, native inherited keys and renewable entries are separate. A source key count cannot prove native availability.

Before implementation acceptance require generated mission inspection, complete binding and category-mode probes, tested native change attribution, bounded full-table calls, proof of zero duplicate effects under every interruption, no inherited aircraft access before verified publication and measured guard behaviour. N03 owns wire and bounded page transport. N04 owns single readiness. N05 owns durable ledger and corrective dispositions. N07 owns projection cadence and integration. N08 owns pending/usable display. N10 owns live acceptance. Reopen the design if DCS cannot provide the proposed change fence. Until verified, live writes requiring it stay disabled.

Local paper review covers ownership, operations, behaviour, failure fixtures and implementation gates. Next section is terrain and world-query coverage, including native clearance and incomplete search semantics.
