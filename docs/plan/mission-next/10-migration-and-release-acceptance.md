# N10 · Migration and release acceptance

**Owner decision — 15 December 2026:** No built-in hardware watchdog or AC-only restriction. The owner monitors the host independently. All earlier host-safety, hardware permission, sensor qualification and protective shutdown requirements in this design programme are superseded. Retain the ordinary launcher, campaign persistence, native DCS controls and owner-only Commander access.


15 December 2026 · Design review based on 293ce28c · No playable cutover

Keep the [roadmap](../roadmap.md), [regression catalogue](../tests.md)
and [live run cards](../live.md). The checks below add migration evidence
to those controls. A passed synthetic case never clears a native gate.

## 1. Release evidence

The current 06a30 archive contained seven entries and passed ZIP CRC and
its recorded SHA-256 check. Its 1,199,889 bytes hashed to
c1d06857d291fabb3048da5459437d1f27e5f975156bcb8d8eb1a92809366959.

**Historical release check (source mirror reconciled).** The embedded foundation.lua is 191,448 bytes and
the source mirror is 192,322 bytes. Lines 724–728 differ in five garrison
template definitions. The raw equality predicate in tools/check_release.py
therefore fails. Both inputs through world04.patch_runtime yielded the same
448,574 bytes and SHA-256 recorded in the [N02 audit](02-native-adapter-catalogue.md).
That equivalence does not waive the release check. Preserve the signed-off
archive and its digest. Before a future playable increment, retain the raw equality check. On owner-approved implementation start, the archive SHA-256 was recomputed and matched the recorded digest; the stored Lua entry passed CRC and differed from the mirror only at lines 724–728. The mirror was restored from the preserved archive in commit 0a7c50b0; fetching both at that commit confirmed exact text equality. No archive was replaced and no check was weakened. Full tools/check_release.py execution, Lua 5.1 compile and prepared-runtime regression still need a checkout/CI run.

Prepared two isolated archives using world04.prepare, the archived template,
the source atomic writer, a synthetic identity and empty livery overrides.
A used 0 elapsed seconds and development visibility. B used 601 seconds
and campaign visibility. Both had eight entries, valid ZIP CRC, matching
copy tags and one labels file. Mission, options, warehouses, labels and
runtime compiled as Lua 5.4 text in each case. No script was executed in
DCS. This bypassed actual host selection and authentication. It does not
test the N02B.8 stale-copy or nested-option fixes. Target Lua 5.1,
multiplayer, Windows startup and hardware behaviour remain unverified.

## 2. Migration order

| Step | Enable only after | Failure response |
|---|---|---|
| Control | record installation, profile, hook ownership, hashes and known working save | preserve original and resolve mismatch |
| Independent guard | verify sensors, AC transitions, stale permissions and owned process identity with harmless fixtures | refuse unattended launch |
| Read-only adapter | prove exact loader, callbacks, identity, bounded event capture and closure | disable binding and retain baseline |
| Transport | compare N03 candidates with identical status workload, timing and reconnect cases | no new dispatcher |
| Shadow authority | replay isolated checkpoints and compare balances, holds, clocks, membership and evidence | preserve differences, no writes |
| Scoped cutover | drain or reconcile old intents, fence previous owner, prove new journal and exclusive scope | hold unresolved work, never activate two writers |
| Multiplayer | verify local gate, two-player races, disconnect, parking, cargo and map permissions | isolate first failing slice |
| Release | owner approval, original release checks, new MIZ and digest, clean campaign and rollback evidence | leave prior release selected |

    migrate(scope):
        freeze new affected proposals and keep receipt ingestion alive
        reconcile original claims, versions and pending native effects
        compare immutable checkpoint and verified tail with shadow projection
        if differences or unknown ownership: retain prior safe state and stop
        revoke old writer, independently verify fence
        publish one new ownership generation and current revision
        activate only approved profiles with fresh independent permits

After invocation, rollback must preserve current facts. Never rewind cash,
replace occupied units or replay a native effect to restore an old binary.
Reattach a compatible previous worker to current state under a new epoch.
If the authority cannot prove continuity, hold affected writes for recovery.

## 3. Run cards

| ID | Exercise | Required observation |
|---|---|---|
| RG01 | build same source twice, inspect raw archive and both prepared slots | exact source and digest checks, unique paths, supported syntax |
| RG02 | observer startup, premature entry and stale READY | observer path usable, zero premature aircraft grants |
| RG03 | two clients request one airframe, join secondary seat, leave and rejoin | one debit, protected crew, no duplicate representation |
| RG04 | interrupt at intent, grant, readback, commit and ACK | original proof or explicit hold, zero repeated effects |
| RG05 | final storage space, simultaneous deposits, interrupted registration | balances conserved and no duplicate credit |
| RG06 | player enters during streaming retirement | protect before grant or verify issued effect before wake |
| RG07 | no pilots across a payment boundary and compatible worker replacement | no offline advancement, no double income or slot reset |
| RG08 | unplug, unknown power, replug and expired lease in supervisor fixtures | one stop record, no new ordinary workload, no automatic restart |
| RG09 | repeated full queues and stale map generations | bounded memory, independent stop path, no false clearance |
| RG10 | restore a known checkpoint and reject a corrupt one | preserve original, reconcile journal, never silently start fresh |
| RG11 | viewer and two host tabs submit conflicting requests | no viewer writes and one accepted revision |
| RG12 | clean changed-build launch followed by same-build restart | fresh initial slot, then correct continuation, older saves retained |

Record exact build and test IDs, real and model times, participant count,
focus state, queue high waters, callback median/p95/max, guard response,
memory and longest hitch. Compare at least three matched baseline runs.
Separate host and client measurements. Record absent telemetry as unknown.
Do not claim a pass from missing logs. Preserve diagnostic evidence locally
without committing private logs or identities. Any duplication, unintended
deletion, access leak, safety bypass or unexplained ledger drift blocks the
affected release. An unresolved required capability cannot be silently
replaced with a simulated success.

## 4. Decision

N01–N10 now have design coverage. RG01 has partial offline evidence; the previously open source-mirror mismatch was reconciled. Full release checker execution remains pending. RG02–12 require integrated proof.
Owner approved starting implementation. Keep release and native verification gates before playable cutover. Reuse existing DCS functions and collect native results in bulk, except required safety and genuinely new capability checks. No unmeasured transport or unsupported native capability is approved by this change.
