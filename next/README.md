# Stasi next — implementation foundation

Syria only. Existing 06a30 launcher and release remain unchanged.
This is an isolated implementation increment, not a playable release.

Build on Windows with Visual Studio C++ tools and CMake:

    cmake -S next -B out/stasi-next
    cmake --build out/stasi-next --config Release
    ctest --test-dir out/stasi-next -C Release --output-on-failure
    out\stasi-next\Release\StasiGuard.exe --probe

On Linux use the same CMake commands and run out/stasi-next/StasiGuard --probe.
Pass an explicit campaign/log path to measure its volume. The probe reports
Windows power, charge, physical memory, system commit and free disk.
Unknown readings remain unknown. Exit code zero means probe execution, not
a launch permit. The probe never launches, attaches to or terminates DCS.
No verified CPU sensor provider is present; normal work cannot be enabled
from actual probe results. A stop coordinator, watchdog, permission cache and Windows owned-process
primitive now exist, but are not connected to the probe or launcher.
No authenticated IPC, actual DCS checkpoint/close route or live supervisor
loop exists yet. Do not rely on this for laptop safety.

The C++ policy is separate from OS acquisition and uses explicit monotonic
timestamps for deterministic offline tests. Missing required readings block
work immediately and sample gaps during a live session latch stop: conservative
initial choices. A sustained protect state requests stop because no verified
load-reduction command exists yet. Remaining N02A-H requirements include
verified sensor provider and profile, independent stop coordinator, process
identity, watchdogs, authenticated expiring permits, battery notifications,
checkpoint and shutdown, optional metrics, WHEA, and target measurement.
No public web listener or network access has been added.

## First implementation evidence

- CMake/GNU C++ 14.2 on Linux built both targets in Release mode; CTest passed (1/1 executable, 472 individual assertions). The four local source files matched fetched main by length and FNV-1a 64-bit fingerprint. The Linux probe correctly returned STARTUP_HOLD, unknown unsupported metrics and protection_operational=false.
- GitHub Actions run 49600986420 reported failure for both jobs; step lists were empty and log retrieval returned BlobNotFound. Windows compilation and target sensor acquisition remain unverified. Do not count CI as passing.
- The preserved 06a30 MIZ SHA-256 matched the recorded digest, its stored Lua CRC was valid, and the five differing source lines were restored. Re-fetched source equals archived Lua (0a7c50b0). Full release checker and prepared-runtime regression still pending.

## Supervisor increment

- Stop coordinator: one checkpoint attempt (10 s), bounded close wait (15 s,
  urgent 5 s), optional single termination escalation only with explicit
  authorisation and owned-process evidence. No successful exit inferred from
  a sent request. Save result is unknown until the matching receipt is verified.
- Watchdog: sequence and monotonic time, 3 s deadline; expired epochs cannot
  be revived. Permission cache: maximum three outstanding challenges, 1 s
  issue cadence, 3 s receiver-local expiry, revision fencing and revocation.
  Transport authentication and provider identity must still be implemented.
- Windows owned-process primitive: retain creation handle and time, no attach
  by PID; harmless child fixture tests denial without authorisation and
  confirmed exit after escalation. The helper is not a production launcher:
  preflight fencing, launch race handling and coordinated close remain open.
- Read-only --watch option emits a diagnostic snapshot every 5 seconds
  (subject to OS delays). Ctrl+C stops it. It does not enforce protection;
  CPU readings remain unknown. Live safety polling needs a separate bounded loop.
- Local Linux Release build and CTest: 2/2 executables, 518 assertions
  (472 policy + 46 supervisor). All nine source files matched main by FNV-1a.
  Windows-only process tests were not compiled or executed locally. Prior CI
  failure still unresolved; no claim of passing Windows CI or DCS tests.

## Integrated guard core increment

- SensorGate binds a locally approved CPU/sensor profile to a provider epoch;
  one pending request, one-use finite Celsius values, 2 s freshness and
  authenticated response prerequisite. Timed-out transport work must be
  reaped before starting another actual provider query.
- SupervisorCore combines the policy, watchdog, sensor gate and stop
  coordinator on a monotonic tick. It denies workload on stale ticks,
  ownership loss or peer timeout, revokes before dispatching stop decisions,
  prevents restart, rejects raw host CPU values and escalates late critical
  heat during checkpoint wait. Unplugged charge <=30% skips checkpoint;
  critical charge <=10% blocks launch. The host adapter must still provide
  authenticated inputs and dispatch actions.
- Windows candidate discovery: run next/guard/Discover-CpuSensors.ps1 with
  an already-running, owner-installed LibreHardwareMonitor WMI provider.
  It returns CPU model and sensor identifiers with diagnostic-only values.
  The WMI interface cannot prove a new hardware acquisition per query, so
  it does not qualify as a trusted guard sensor stream. No auto driver
  installation, elevation, network listener or provider adoption.
  Reference: https://github.com/LibreHardwareMonitor/LibreHardwareMonitor
- Linux Release CTest 3/3 passed, 1,188 assertions (472 policy, 46 supervisor,
  670 integrated); all 12 compiled/test source paths matched main by FNV-1a,
  including the Windows-only files which were not compiled. PowerShell and
  actual Windows sensor/provider behavior remain untested.

## External engine increment

StasiWorker is a separately built C++ executable. Its initial functions
are read-only copies of the arithmetic in rebuild/economy05.py: elapsed
income and carry, site income and flat factory discount, and unit price.
The old Python authority remains the only writer. No production host
module imports or launches this worker yet.

The initial shadow transport is inherited stdin/stdout, not the proposed
N03 authenticated native protocol. Each ASCII frame has a 256-byte limit,
exact operation schema, ordered nonzero sequence, nonzero caller revision
and checked unsigned integer arithmetic. Invalid or replayed frames close
the link. The worker only implements PING, INCOME, POLICY and PRICE; it has
no native-command, save, network or ledger interface. A fresh child can
recalculate immutable inputs without carrying old state.

engine/shadow_client.py launches a trusted absolute executable for a bounded
batch of at most 256 requests, with a timeout. It verifies each returned
operation, sequence and revision, output framing and numeric ranges; any
failure rejects the entire batch. The child is trusted: subprocess captures
its output before validation, not an adversarial-process memory sandbox.
The authority must still recheck its current revision before using a result.
Persistent supervised worker lifetime, authenticated live links, replacement
epochs, durable transactions and dispatch remain unimplemented. The one-shot
transport is a development candidate, not a production selection.

Linux Release CTest: 5/5 passed, 28,609 assertions total (1,188 guard,
27,396 worker and 25 Python client). Worker fixtures use independent Python
integer expressions matching inspected economy05 formulas; they are not a
full legacy-source or saved-campaign replay. Tested new source files and
CMake matched the committed fingerprints. Windows execution remains
unverified. Python 3 is now needed for the CMake test configuration.

## Persistent shadow worker increment

The diagnostic PersistentWorker retains a trusted child and inherited
stdin/stdout across batches. A single owner serialises up to 256 requests
per exchange, checks monotonic frame sequence and exact response framing,
uses a bounded reply read, and kills/reaps only its own read-only child on
timeout or protocol failure. It uses a transfer thread per batch and must
not run on the DCS callback or safety loop. No authenticated live protocol,
production process supervisor, executable sandbox or OS-level guard
integration is implied. The diagnostic child must not spawn descendants;
a timeout during cleanup is an explicit failure, not proof of process exit.

ShadowSession handshakes a candidate before retiring the incumbent, then
increments the in-memory epoch. Rejected candidates leave the incumbent
unchanged. Reviews carry session identity, epoch and caller-owned revision.
A different session, replaced worker, changed revision or dead/closed
worker invalidates the result. The caller must perform a final authoritative
revision check under its own transaction boundary. No durable epoch or
authority transfer exists yet.

EconomySnapshot converts immutable inputs into the existing worker
operations, retaining the prior verified ownership for elapsed income.
The fixed 201-site Syria limit and bounded quote batch are intentional for
the initial scope. The caller must supply validated ownership and time;
this is not a complete live campaign snapshot extractor or ledger.
Legacy parity executes the actual three pure functions and period constant
from rebuild/economy05.py, isolated by AST from the terrain imports.
It compares 200 synthetic snapshots, including income period boundaries,
oil/factory policy and price extremes. No real saved campaign was loaded.

Local Linux Release CTest: 7/7 passed, 31,235 assertions total (1,188 guard,
27,396 worker, 25 one-shot client, 222 persistent worker, 2,404 parity).
New source files, CMake and the legacy reference source matched main by
FNV-1a fingerprint. Actual child stalls, malformed frames and replacement
were exercised. Windows CI and live DCS integration remain unverified.

## Checkpoint and transaction increment

checkpoint_review.py reads an explicitly selected Syria version-5 save,
checks the 8 MiB bound, rejects duplicate JSON keys/nonfinite numbers and
checks the original canonical SHA-256 before invoking the existing
campaign04.unpack validator and territory ownership helper. Returns the
source digest and immutable EconomySnapshot. Call from a trusted host
context with the existing rebuild modules on the import path. A supplied
future comparison cut is not proof of elapsed play. Never select, migrate
on disk or modify an existing save. The fixture uses a synthetic envelope
and injected validator, not the full legacy dependency tree or a real save.

receipt_journal.py is an isolated SQLite WAL/FULL prototype for a single
fictional game account. Reserve and settle commit the intent, receipt,
balance and revision atomically. Identical retries return their original
revision; mismatched identities or conflicting terminal evidence fail.
An unverified result cannot release a hold. Existing files are not silently
initialised; campaign/schema/integrity and simple conservation invariants
are checked when reopening. Only trusted authority code can supply
verified terminal evidence: this flag and digest are not native proof.
There is no native dispatch, outbox, durable conflict-scope latch, general
posting ledger, exclusive authority lease or authenticated receipt
acquisition yet. SQLite signed revisions are a bounded prototype choice,
not the final unsigned-counter encoding in N05. No legacy-save migration
or production treasury connection has been enabled.

Local Linux Release CTest: 8/8 passed, including 77 new assertions.
Actual child processes exited immediately before and after SQLite COMMIT
for both reservation and settlement; reopening retained the correct
all-or-nothing state, and retries did not double charge. This is a process
interruption test, not a physical power-loss or Windows durability test.
The four new/changed source files match tested local fingerprints.
Cumulative prior fixture count plus this increment: 31,312 assertions.
Windows CI and actual DCS integration remain unverified.

Next: test the default checkpoint path with the full legacy host and a
real save; implement durable outbox, authority fencing and conflict holds,
then connect the new journal under the sole existing authority. Benchmark
transport and storage on the target platform. In parallel finish independent
OS-level supervisor, approved fresh sensor acquisition, authenticated
permission IPC and DCS close/save dispatch. No laptop protection or
playable cutover is enabled. Run full release checks.
Keep proven Lua and Python functions behind the integration boundary; no
second authoritative ledger. Commander is private authenticated LAN-only;
friends have no access. Bulk native tests follow offline validation.
