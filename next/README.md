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

## Durable outbox increment

durable_outbox.py is a new isolated SQLite WAL/FULL candidate schema, not
a migration of receipt_journal.py or the existing campaign treasury.
It commits reservation, immutable payload digest, channel sequence and
revision together. Only claim() grants a candidate delivery envelope:
reserve() and exact replays return identity data, never dispatch permission.
Claim commits the uncertain phase before returning, and recovery never
automatically resends an uncertain command. Verified terminal settlement
atomically updates the reservation, balance and receipt. Conflicting
terminal evidence for an exact existing command latches a persistent global
hold, including after reopening. No automatic hold clearing exists.
Opening checks command identity, contiguous sequence and conservation.

A trusted supervisor may CAS the authority epoch and issue a fresh token.
Old connections fail reservation, claim and settlement after replacement.
This is database fencing only, not authentication, OS-exclusive ownership
or a guarantee against an old process sending an already-issued envelope.
The real dispatch adapter must fence at invocation and verify independent
power permission. No native commands can be sent by this prototype.
It intentionally supports one account, fixed session and one unresolved
delivery at a time, with conservative global conflict holds. Full multi-
channel scope isolation, unresolved-command enumeration, cancellation,
receipt proof acquisition, rehost and durable reconciliation workflow
remain open. No separate live ledger has been enabled.

bridge_review.py interprets the existing DebugBridge status and saved_receipts
projection supplied by its caller. It never calls the bridge, clears a
request, sends an order or settles a receipt. Even applied or saved-delivery
candidates require independent verification. The adapter was tested against
synthetic projections using inspected legacy field names; actual host
connection and exact request ID control remain outstanding.

Local Linux: 62 new targeted assertions passed, including six real process
exits before/after commits for reserve, claim and settle. Verified replay,
authority fencing, durable conflict latch and bridge hint isolation.
The combined CTest run passed all eight existing suites but the execution
window ended before the ninth completed; the ninth passed separately.
Four new/changed repository paths match local fingerprints.
Windows CI, native DCS behaviour and physical power-loss durability remain
unverified.

## Recovery and host review increment

The outbox now exposes revision-pinned recovery pages of at most 64
unresolved records and exact request lookup (including terminal evidence).
Both require the current database authority token; stale pages restart
from the first page. Reading never claims, resends, changes the revision
or releases a hold. Reopening can locate an original uncertain envelope
without creating a second command. A durable global conflict hold remains
visible and blocks new dispatch.

host_review.py reads the existing DebugBridge economy_view and territory_view
under its existing lock, checking both session identities and the bridge
session. It uses the saved seconds in economy_view rather than the
Campaign.saved_seconds field, which is updated outside the bridge lock.
It releases that lock before the worker exchange and compares the paired
source cut again before returning a diagnostic review. The default uses
territory06.owned_kinds and the existing CONFIG; no _status() or dispatch
call is made. This is an optional adapter matching inspected existing
host fields, not wired into the active launcher. A content digest cannot
detect every ABA change and is not an authoritative revision or live
readiness proof. A caller-supplied comparison time is not credited play.

Targeted Linux tests: 23 new recovery/host review assertions passed and
62 existing durable outbox assertions passed. The new fixture exercised
70 queued records, stale cursor rejection, authority replacement, exact
terminal lookup, durable hold, a real C++ worker and a changed host cut.
The host projection and ownership helper were fixture substitutes, not
a running DebugBridge or full legacy validation. Four new/changed paths
matched the tested local FNV-1a fingerprints. The full CTest attempt
exceeded the execution window; the existing outbox also passed separately
under CTest. Do not claim a complete new regression run or Windows proof.

## Exact-ID native handoff increment

native_dispatch.py is an opt-in candidate for zero-cost existing airfield
controls only. It validates the typed payload before claiming the exact
head envelope. Claim commits uncertainty; a second transaction rechecks
the current authority token and guard predicate and keeps database epoch
activation fenced during synchronous publication. No automatic resend,
settlement or refund is possible after a publication failure. Use the lock
order database then bridge, off native callbacks. The predicate must be
fresh and independently authenticated; a real guard channel does not
yet exist. No launcher calls this adapter.

The existing rebuild/debug_bridge.py now has a private-host-only
submit_owned_airfield method using its existing _send implementation.
The original request ID is retained, an occupied request/staging file
is not overwritten, and permission is checked again immediately before
publication. The ordinary legacy path retains generated IDs and its
previous behavior. The existing hook wire format, MIZ and save files
are unchanged. No new HTTP route has been added. Actual exclusive bridge
ownership, native-consumption fencing and role-specific verified receipt
acquisition remain required before activation. Database fencing alone
cannot stop the hook consuming an already published file or another
legacy writer. An acknowledgement is not proof of a completed effect.

Targeted Linux results: 48 dispatcher assertions and 18 existing bridge
method assertions passed (66 new). The latter executed the two exact
source methods in a mock host against temporary files; source fingerprint
matched main. The existing outbox (62) and recovery/host (23) suites also
passed. No actual DCS process, full legacy host, Windows or full CTest
regression was exercised in this increment. Existing known CI failure
and laptop protection enforcement remain open.

## Bridge ownership and airfield evidence increment

DebugBridge.claim_owned_dispatch explicitly claims one bridge instance
for its current mission session when the pending request and spool are
clear. The claim is one-way for that instance; an opaque object token
must match at the existing _send boundary. Once claimed, ordinary legacy
submission and purchase through _send are refused. A second claim,
missing token or incorrect token is denied. The old launcher never
activates this mode. The native_dispatch candidate requires the owner token
and passes it to the bridge, while retaining its authority and guard checks.
This is in-process ownership only: no cross-process exclusive lease,
hook-side consumption fence, guard authentication or live enablement.
It does not control separate save/restore paths or other writers.

airfield_receipts.py reviews bounded contiguous post-publication log
windows of the existing 06a30 format. A matching queued acknowledgement,
preceding same-session state report and applied acknowledgement can
corroborate Normal/Silent, RapidOn/Off and runway preference changes.
The current Lua applyControl calls airfieldReport before ack. Alignment
is not present in airfieldReport and therefore cannot be corroborated by
this reader. Missing, contradictory or incomplete records remain review
states. Even corroborated candidates do not establish native effect proof:
the state report does not carry the request ID, and a trustworthy log
cursor, continuity and exclusive writer are not yet established. Runway
preference is not actual landing direction. No receipt auto-settlement.

Local direct Python tests: 66 airfield evidence assertions, 56 dispatcher,
23 bridge publication and 62 existing outbox assertions passed (207 total
in this increment). The bridge fixture executes the three exact changed
methods from a partial source mirror; the other tests use synthetic log
records and isolated SQLite databases. Full and targeted combined CTest
attempts exceeded the tool execution window; direct runs are the evidence.
Windows and live DCS remain unverified. The existing MIZ and saves have
not changed.

## Log acquisition and cooperative ownership increment

LogCursor opens an explicit existing log at a complete-record boundary
and retains its handle, file identity, read offset and 256-byte trailing
anchor. Subsequent polls retain complete lines, preserve partial-record
prefixes and fence on observed rotation, truncation, rewrite or missing
identity. The evidence window is bounded to 256 KiB, 512 records and
4096 bytes per record. Exceeding a bound or losing continuity permanently
invalidates that window; never silently restart it. This is a diagnostic
append-only reader, not proof against malicious edits, a rewrite outside
the retained anchor, or unobserved truncate-and-regrow. No persistent
cursor, authenticated producer stream or proof of a terminal cut exists.

ProfileLock provides a nonblocking cooperative per-profile OS file lock
using flock on POSIX and a one-byte msvcrt lock on Windows. It keeps
the lock file rather than unlinking it on release; close or process exit
releases the handle. The owner PID and file identity are checked.
An unmodified legacy host or DCS hook does not honour this lock. Do not
treat it as cross-process exclusivity of the current playable launcher.

DispatchWindow connects the lock, pre-publication log cursor, existing
dispatcher and receipt reader. It checks the bridge/profile/log relationship
and wraps the supplied guard predicate with the held-lock check.
Each window is single-use. A successful submitted response can be
reviewed against subsequently observed logs; a lost lock or log gap
returns incomplete_window. Corroboration never settles the outbox.
No launcher activates this candidate and no hook-side consumption fence
or independently authenticated safety permission is supplied here.

Local direct Python tests: 24 cursor/lock assertions and 24 integrated
dispatch-window assertions passed. Real filesystem appends, partial
records, rotation, truncation, and competing/crashing cooperating child
processes were exercised on Linux. One earlier cursor fixture run
timed out on child launch; rerun passed. The integrated fixture uses
the actual outbox, dispatcher and receipt parser with a simulated bridge.
Targeted CTest passed native_dispatch, owned_bridge, airfield_receipts
and dispatch_window before the execution limit interrupted cursor_lock;
its separate run is the evidence. The six new/changed paths plus three
existing dependency files match local source fingerprints. Windows,
complete host and DCS tests remain unverified.

## Syria catalogue and launcher ownership increment

The existing Start Stasi.cmd entrypoint invokes rebuild/launch03.py.
That launcher now loads the shared profile lock module by its fixed local
path (without importing the Python 3.10+ diagnostic engine modules).
It resolves the selected log path and acquires the profile lock before
the DCS process check, Reader, HTTP server, DebugBridge construction,
hook installation or autosave. The lock encloses normal and exceptional
teardown of those context managers. The profile directory must already
exist; failure to acquire ownership stops startup. No release archive,
mission script, hook wire format, new dispatch activation or save schema
was changed. Older checkouts or unrelated writers can bypass this
cooperative lock; it is not a native-consumption fence. Windows locking,
real DCS startup and outstanding request-thread teardown require testing.

syria_map.py reuses territory06.SITES and frontline21.EDGES rather than
creating a second catalogue. It provides immutable site/airbase indexes,
neighbour lists, nearest-site queries and ownership boundary projections.
Legacy ownership validation deliberately retains the current original-owner
or Blue-capture policy; future enemy recapture is not implemented here.
The 566 frontier segments are map abstractions, not navigable routes or
unit locations. No DCS command, new map format, terrain elevation cache
or authoritative state write is added.

Evidence: direct Linux tests passed 12 synthetic map assertions and 8
launcher assertions. Launcher fixtures execute the exact main and
profile_authority method bodies with mock host components and a real
file lock; contention stops startup before any of those components,
and normal/exceptional cleanup retains the lock until context exit.
The fetched production JSON independently checked out as 201 sites,
44 airbases, 566 distinct valid edge pairs in one connected graph,
and Rayak site 131. The full Python catalogue integration fixture is
registered but not executed locally because the complete legacy
catalogue/modules are not present in the local mirror. No complete
CTest run, Windows launcher run or DCS session is claimed.

## Physical manager observation increment

physical_review.py adds immutable, read-only projections of the existing
fleet heartbeat, saved inventory and multipart native object census.
The fleet view validates the recent Rayak heartbeat for the expected
release and preserves available, occupied, held, lost and visible parked
counts. Parked is a subset of available, not additional stock. Available
but not displayed is not proof of free parking. The heartbeat does not
itself carry a session ID or report the total usable stand count, so this
does not authorise aircraft allocation or estimate actual parking capacity.

The saved inventory reader captures the existing campaign.inventory_view,
economy_view and territory_view under the bridge lock with matching
session and checkpoint seconds. It copies fleet counts, HQ and friendly
secondary ammunition counts, and persistent ground identity/condition.
The saved fleet projection is not a live availability or multi-base
aircraft inventory. No separate inventory ledger is introduced.

The census reader invokes existing unitmap07.latest for the multipart
checksum, session and mission-time validity checks, then validates bounded
object rows and preserves the limited and fog-of-war flags. Ground matches
use explicit Blue persistent ground record IDs only; duplicate matches,
contradictions and absent observations remain distinct states. Absence
never implies destruction, including in a nonlimited census. Neither
census nor checkpoint authorises a repair, refund, spawn or capture.
No new telemetry producer, physical object creation or lifecycle mutation
is enabled.

Local direct Python results: 29 physical projection assertions and 11
legacy wire assertions passed. The latter exercised the actual complete
unitmap07.py source (fingerprint matched main) with a minimal release
prefix stub and synthetic multipart frames, including stale, incomplete,
corrupt and duplicate records. The host snapshot fixtures were simulated.
All three new files and the reused parser matched local fingerprints.
Both suites registered in CMake; no combined regression, complete
legacy host, Windows or live DCS run is claimed for this increment.

## Parking stand observation increment

native/parking_observation.lua is a standalone candidate producer, not
installed into the playable mission. It reads the existing DCS
getParking(false) and getParking(true) interfaces, applying the same
40/72/104 terminal-type and TO_AC exclusions as the existing native
parking allocator. It compares identities and rounded geometry, rejects
an inconsistent free subset and emits bounded multipart records tagged
with session, site, sequence and mission seconds, followed by Adler-32.
The candidate limits observations to 512 stands and 4096 scanned rows.
It neither calls the native allocator nor creates or removes objects.

parking_review.py parses the new candidate wire format into immutable
stand observations. It rejects incomplete newer frames rather than
silently falling back, checks identity, order, checksum and mission-time
freshness, and exposes the existing Parking.fits compatibility classes.
Universal stands can appear in multiple candidate sets and must never
be added together as independent capacity. A native free flag is not
world.searchObjects clearance, an exclusive reservation, or verified
availability for a specific airframe footprint. The original mission
continues to own actual stand allocation, collision checks and delivery
reservations. No scheduling, trusted site binding, continuous acquisition
or cross-poll sequence fencing is enabled by this module.

Local tests: 12 Lua 5.4 mock-airbase checks, 20 Python checks including
two cross-language comparisons of actual Lua output (one 512-stand
frame), plus 29 existing physical projection and 11 legacy census
assertions passed. The first Lua fixture run exposed an erroneous test
pattern; corrected to a plain string comparison and reran successfully.
All four new source fingerprints match main. CMake registers the Python
fixture and an optional Lua interpreter fixture. No DCS Lua environment,
actual airbase, Windows, or full regression suite was exercised.
No MIZ or legacy source changed.

## Parking associations, reservations and candidate scheduling increment

parking_state.py projects the existing validated checkpoint fleet rows and
world.stands map into immutable serial/model/state/stand associations.
Only available or occupied legacy records may retain a stand, with unique
serials and stand IDs. The Rayak association review compares a saved stand
ID with a supplied observation; it never proves which aircraft occupies
a stand, or that a saved association is still valid. A separate reader
reports the existing ramp allocator's nominal candidates and selected
large/plane reserve IDs. This is a momentary allocator result, not a
persistent reservation lease or a second allocation system.

ParkingCache binds observations to a session and configured sites.
Duplicate validated frames do not refresh their age, and older or
conflicting validated sequences invalidate the usable entry. Missing or
invalid reports clear the usable entry. The cache expires at a maximum
20 host-monotonic seconds and also checks mission-time freshness. Clock
rollback permanently fences the cache instance. High-water tracking
covers successfully parsed frames only, not every invalid/incomplete
header; the initial caller-provided observation time is not authenticated
producer time. Reservation review is stateless across polls. These
diagnostics cannot authorise native allocation.

native/parking_schedule.lua attempts one Rayak observation per 15 model
seconds, with no catch-up burst, even on observation failure. It emits an
invalid marker for failed collection and stops on an observed clock
rollback or normal-frame emit exception. Reservation reporting is separately
rate-limited and uses only the existing reserve(b) result; it does not
rerun world searches. The fixed site identity is appropriate only for the
legacy Rayak ramp scope. No operational guard permission is supplied.

parking_candidate.prepare is an opt-in in-memory source assembly helper.
It requires unique anchors and rejects double application. It inserts the
modules in a scoped block, calls the observer at the existing report tick
only when safe, not busy, past pause synchronisation and pilots exist,
and reports the reserve results at the existing ramp allocation point.
No launcher invokes this helper, and no mission archive or legacy source
was modified. All three patch anchors were verified unique against main;
the full patched DCS source has not been compiled or executed.

Local direct tests: 40 new Python parking-state/assembly assertions and
23 Lua 5.4 sampler/reservation assertions passed. The Python parking reader
(20, including prior Lua-output cross-checks) and physical projection
regression (29) also passed. Five new source files match local tested
fingerprints. CMake registers new Python and optional Lua suites.
Synthetic fixtures only; no actual DCS airbase, full mission assembly
test, Windows or complete CTest run is claimed.

Next: qualify the full candidate runtime in a separate preparation path,
extend the existing lifecycle interfaces for aircraft and ground assets,
and continue independent authenticated guard and native-consumption
fencing. Full legacy checkpoint/host and release validation remain open.
No operational laptop protection or playable cutover is enabled.
Keep proven Lua and Python functions behind the integration boundary; no
second authoritative ledger. Commander is private authenticated LAN-only;
friends have no access. Bulk native tests follow offline validation.


## Diagnostic permission message format

STPERM1 is a fixed 112-byte candidate codec for challenge, permit,
restriction and terminal-fence messages. C++ and Python share the same
canonical encoding and HMAC-SHA256 reference vector. The receiver checks
the configured binding, direction and exact sequence, and permanently
fences on invalid input. Keys must be independently provisioned for a
single pair. This is not the production STAS transport, a key exchange,
an IPC channel or an active permission adapter.

Local direct tests passed 131 C++ and 132 Python assertions. The C++
Linux backend uses OpenSSL; Windows uses CNG, which remains uncompiled
and untested here. The CMake target reached linking but the local
execution window expired; a complete CTest run is not claimed. No
live protection, mission or campaign state changed.


## CPU acquisition evidence

SensorGate now supports an opt-in strict acquisition profile. It checks
the approved provider epoch and exact sensor identity, authenticated
request association, increasing acquisition sequence and local monotonic
acquisition interval within the challenge window. Cached readings and
observed clock rollback cannot produce a usable strict reading. A
repeated temperature value can be valid if acquired again. Existing
synthetic tests retain the legacy receipt mode; production must require
strict acquisition evidence. The metadata alone cannot establish that
a provider actually performed a fresh hardware read.

The existing read-only discovery script remains diagnostic only. No
Windows sensor provider has been qualified, no production profile is
approved, and no new Windows process-control adapter is enabled.
Nine direct Linux C++ suites passed, including 145 new strict acquisition
assertions and 2903 prior guard assertions. The new suite is registered
in CMake; no complete CTest or Windows run is claimed.


## Windows AC startup admission and offline qualification

The existing Windows launcher now calls rebuild/host_power.py before
opening the campaign profile and immediately before starting DCS. It
requires confirmed AC, rejects unknown battery state and critical
battery flags or charge at or below 10 percent. A confirmed AC-powered
desktop explicitly reporting no system battery is permitted. A failed
second check unwinds the existing host context, rather than suggesting
manual launch. This is a startup restriction only, not continuous
battery protection. It cannot stop a running DCS instance on unplug.
No mission archive, saved campaign format or native gameplay changed.

Run python next/tools/qualify_guard.py from a complete checkout with
Python, CMake, CTest and an appropriate C++ compiler already installed.
It configures a fresh temporary build, builds the specific guard and
permission fixtures, requires their registered test names, runs the
selected CTest suites and verifies the diagnostic probe fails closed.
Windows also includes the harmless owned-process fixture. The command
outputs JSON and does not start DCS or approve a CPU provider. The
non-Windows C++ permission fixtures require OpenSSL development files.
This is offline test evidence, not operational certification.

Local results: 24 power admission assertions, eight launcher ownership
assertions and 18 qualification orchestration assertions passed. The
launcher tests executed the actual modified entrypoint functions with
simulated Windows power and host adapters. The qualification
orchestrator used simulated tools. The complete Windows qualification
command and actual Win32 query remain untested. GitHub Actions run
49624709177 failed on both runners; the API exposed no steps and the
job logs returned 404, so the cause is unknown. Continuous operational
supervision and DCS shutdown integration remain disabled.


## Continuous AC supervision in the legacy launcher

The legacy launcher now starts an independent AC read thread and a
decision thread after launching DCS and before serving Commander. AC
verification is sampled at a one-second interval; a failed reading
or a reading older than three seconds permanently latches a host
power stop. New Commander mutation requests are refused, and bridge
publication checks power again immediately before sending. Already
accepted requests and native in-game actions are not cancelled by
this mechanism. The existing autosave remains available during the
bounded close wait; no new checkpoint is requested or claimed.

The best-effort Windows close adapter only accepts the launcher's
retained Popen child, checks that the child is still running, selects
one visible unowned top-level window with the matching process ID,
and rechecks its identity before posting WM_CLOSE. It never force
terminates a process. The normal close wait is 15 seconds. Ambiguous
windows, a rejected close or an unverified exit require manual DCS
closure. No process-name attachment or automatic restart occurs.
Window identity checks are not atomic with message posting. The
adapter and actual DCS close behaviour require Windows qualification.

Local direct tests passed 61 continuous AC, window-selection and HTTP
assertions, 24 startup checks, eight launcher ownership checks,
29 bridge checks and 18 qualification orchestration checks. The
modified launcher, handler and bridge methods were tested with mock
host adapters, not live DCS. Actual threads were used to simulate a
blocked power read. The qualification command includes the new
watchdog and bridge tests. The native Win32 functions, complete
Windows qualification, temperature provider, independent production
guard and native command-consumption fencing are still unverified
or incomplete. Do not claim operational full laptop protection.


## Exact checkpoint confirmation

The existing save command now creates an immutable ticket carrying the
current campaign session, campaign revision, request identity, prior
checkpoint sequence, campaign seconds and monotonic request time.
Campaign.line creates a matching receipt only after the complete
checkpoint passed checksum validation and Campaign.commit returned.
The existing commit remains the sole campaign writer and verifies the
saved file by reading it back. A different request, stale sequence,
regressed campaign clock or malformed end frame cannot confirm the
ticket. Receipt state is reset on campaign activation, new save request
or timeout as appropriate. Commander status exposes confirmed_checkpoint.

save_receipt.review is a nonblocking, read-only lookup for a future
shutdown coordinator. It rejects a deadline beyond ten seconds from
issuance, checks the current session/revision and exact receipt, and
reports busy rather than waiting for the campaign lock. It is not an
independent disk audit or a second persistence mechanism. The receipt
is in memory, not an additional saved ledger.

Local direct tests passed 27 new checkpoint receipt assertions and
140 existing AC, launcher, bridge and qualification assertions.
The actual request_save and line methods were exercised with synthetic
mission frames and a mocked commit adapter, including simulated commit
failure. A complete campaign store, native checkpoint and Windows
qualification were not run. Automatic extra saves on unplug remain
disabled because the temperature and resource safety predicates have
not been qualified. No power-stop deadline was extended, no native
mission changed, and no existing campaign save was rewritten.


## Candidate native stop fence

native_fence_candidate.py assembles a matched mission and hook pair in
memory. A stop-only marker is published exclusively in the caller's
owned profile by the candidate helper; no production launcher calls
that helper. The candidate hook latches on observed marker presence
or a thrown attribute-query error and ceases ordinary forwarding.
Deleting the marker does not clear the latch. When a known mission
session is available, the hook requests an exact session-bound
mission fence. The mission latches once, refuses new submit, reload
and map recovery requests, and skips the original main mission tick
before native mutations or checkpoint work. Pending commands are
not erased or reported as successful or rejected. The ordinary
checkpoint mechanism before a stop remains unchanged; the fenced
main tick does not attempt an additional save.

This is a stop-only signal, not an authenticated grant, heartbeat or
real-time lease. A missing marker or an attribute lookup returning
nil does not demonstrate permission to work. Delivery to mission Lua
may be unavailable while paused or on bridge failure. No verification
of complete native stop, slot gate, event callbacks, in-game menus,
separate schedulers, or ongoing native AI is claimed. Already
executed actions cannot be undone. No automatic marker reset is
provided, and no live host is configured to use the candidate pair.

The nondeploying inspection command is
python next/engine/candidate_runtime.py --native-fence
with optional --luac pointing to a trusted local Lua compiler.
It reports both source hashes without writing a mission or installing
a hook. The exact base anchors were found once in the release source,
ground construction module and existing hook; the complete generated
runtime still needs qualification.

Local direct tests: 23 Python assembly assertions, 19 Lua 5.4
fixture assertions, nine prior assembly, 40 parking state and 27
checkpoint receipt assertions passed. The three modified/new source
files match their tested versions. CMake registers the Python,
optional Lua and complete-checkout source checks. No full candidate
compile, Windows or DCS run was performed. The playable release,
production hook, launcher and saved campaign data are unchanged by
this candidate increment.


## Candidate callback and slot restrictions

The native-fence inspection path now also applies
native_workload_fence.py. It checks explicit source anchors and the
audited inventory of five event registrations and two timer
registrations; missing, duplicate or changed anchors reject assembly.
The mission latch gates restore, ground budget, enemy aircraft and
save requests, CTLD transport commands, construction markers,
territory drawing and the five audited event callbacks. Earlier
callbacks may run before the StasiDebug table exists without error.
A fenced map callback returns without rescheduling itself.

The companion hook observes the same stop marker when a player
requests a slot, without waiting for a simulation frame. After
observing stop it denies unit slots, preserves spectator access
subject to the existing slot handler, and keeps the stop latch
permanent for that hook instance. It does not eject existing pilots
or stop DCS's own AI and physics. This remains a stop-only candidate,
not a permission lease, and no live launcher publishes its marker.
A paused mission or unavailable bridge can still prevent delivery.
The full generated runtime has not been compiled or run in DCS.

Local direct tests passed 36 new Python assembly assertions and
18 Lua 5.4 callback/slot fixture assertions, plus 23 existing fence
assembly, 19 fence Lua, nine candidate assembly and 40 parking state
assertions (145 total). CMake registers the new fixture suites.
The release archive, installed hook, campaign saves and production
launcher remain unchanged.
