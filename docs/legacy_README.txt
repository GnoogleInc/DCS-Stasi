0.31x BUGFIX BUILD | See Bugfix_Report.txt for changes and test limits.

ANTISTASI 0.31x — Shared runtime and economy integration
Host Antistasi_Syria_031x.miz using Start Commander.cmd. Automatic tests remain disabled. Use a fresh disposable session for crash diagnosis. See Integration_Report.txt and Integration_Test_Results.txt. No live DCS verification. Earlier instructions below are historical.

ANTISTASI 0.31w — RECOVERY AND CRASH ISOLATION
Host Antistasi_Syria_031x.miz via Start Commander.cmd. Fresh disposable campaign, no automatic tests, no purchases for initial 10 simulation minutes. Distance activation remains enabled but retirement is OFF to preserve ammunition and AI state. Manual full-ground activation available via F10 Other. See Recovery_Safety_Report.txt and Recovery_Test_Results.txt. Separate isolation pack available. No live stability claim.

ANTISTASI 0.31v — TARGETED AUDIT AND BUGFIX
Host Antistasi_Syria_031x.miz using Start Commander.cmd. Keep automatic diagnostics off. See Audit_Report.txt for fixes, limitations and test instructions. Pending orders survive pause/disconnection; old-session requests are archived, not replayed. Fresh campaign recommended for crash isolation.

ANTISTASI 0.31u — REMOVE LEGACY REARM AND SCOUT OUTPOSTS
Run Start Commander.cmd and manually host Antistasi_Syria_031x.miz. Fresh campaign recommended. Removed the two outpost labels, nearby zero-radius author circle, 22 static groups (14 rearm and 8 scout), and five associated warehouse records. Normal campaign zones, player HQ, deployable FARPs, aircraft, ground streaming and manual diagnostics are unchanged; automatic flight tests remain off. Old native saves may still contain these objects. No live DCS validation.

ANTISTASI 0.31t — NORMAL CAMPAIGN / AUTOMATIC FLIGHT TESTS OFF
Run Start Commander.cmd, manually host Antistasi_Syria_031x.miz. Prefer a fresh disposable campaign (no restored supplier flights) and keep graphics/pagefile settings identical. Leave the F10 diagnostics menu unused and do not purchase anything for the first 10 simulation minutes. Automatic preflight, baseline and eight-flight suite are disabled. No diagnostic event handler or recurring diagnostic timer is registered until a manual flight test is requested. F10 manual tests remain available and pause ordinary dispatch while active. The supplier certification gate is bypassed, since the automatic suite no longer runs; actual delivery logic, single supplier limit and protection remain unchanged. Diagnostic aircraft certification is not established by this build. Ordinary flight logs, crash tracing, process monitoring, first journal delay and streaming are retained. Historical README sections below describe earlier versions; this section overrides any reference to automatic tests or certification requirements. This is based on 0.31s, not a one-variable comparison to the old 0.31k crash builds. No live DCS verification.

ANTISTASI 0.31s — DISTANCE-BASED RED GROUND STREAMING (experimental)
Run Start Commander.cmd and manually host Antistasi_Syria_031x.miz. Use a fresh disposable campaign to compare with 0.31r. All aircraft on both coalitions and all BLUE assets are exempt from distance streaming; existing purchasing, delivery and fleet availability still determine when an aircraft exists. No aircraft templates are forced active. Mobile convoys, artillery/mortars, EWR sites and infrastructure are also exempt. Only known regular RED ground garrison groups are registered as dormant descriptions. Mixed groups remain intact and use the largest applicable activation radius; groups containing an exempt or unknown type stay live. SAM supply trucks receive the associated site's conservative range floor.
Activation uses horizontal distance from any occupied player slot, any active BLUE unit (including AI), and current BLUE HQ. Default game-policy activation estimates: infantry/trucks 30km, tanks/APC/IFV/AAA 33km, MANPADS 35km, point-defence SAM 45km, short-range battery 70km, medium-range battery 110km, long-range battery 205km. These are tunable estimates (including 25km buffer), not measured DCS engagement/detection limits. For mixed or site-specific groups the longest applicable range wins. A failed anchor scan requests conservative activation. Check every 2 simulation seconds, up to 6 group activations and 2 retirements per check. Unload only unchanged stationary RED ground groups after 180 seconds outside the activation radius plus 15km. Shot/hit/death/occupied events, damage, displacement or an identity mismatch prevent unloading. Native ammo/engagement state is not fully validated, so this is not a guarantee of perfect combat equivalence. A blocked spawn is deferred and retried; no unsafe replacement. Scripted CAS/SEAD/JTAC, missile and CTLD targeting requests pin zones awake; CAS/SEAD wait up to 180 seconds, other target selection may need a retry. A targeted or damaged group may stay live indefinitely. Long-range player weapons may reach targets before streaming loads them; this requires live validation. Red Combined Arms cannot select an unspawned unit. Native saves store dormant group definitions and counts; already-live groups restored from a native checkpoint remain live. Compact crash recovery uses survivor counts and regenerates garrisons as before; precise dormant positions are not kept in that fallback. Dormant groups do not appear as live contacts in DCS or Commander map. Diagnostic [AS-STREAM] messages report group counts, dormant unit counts, wake queue and anchors every minute in dcs.log; bridge JSON includes groundStreaming summary. No UI changes. All 14 offline suites passed enabled checks; browser skipped. No live DCS test, confirmed crash fix or measured performance gain. The old 0.31r archive remains the comparison/control.

ANTISTASI 0.31r — POLLING AND SNAPSHOT OPTIMISATION
Run Start Commander.cmd, then manually host Antistasi_Syria_031x.miz.
Frontline distances cached by exact x/z coordinates (maximum 512 entries, reset on replacement of the segment table or capacity). Geometry remains live and prior ownership-change detector remains active. No changes to AI decision thresholds or timing. Empty AWACS/tanker checks skipped; communications tower check reuses the native lookup within the same callback. Supplier queue scanning/sorting skipped while its single flight slot is occupied. Another delayed attack convoy destruction now resolves name and ID rather than holding native group userdata.
Commander host caches the two most recently decoded frame bodies by exact byte equality, avoiding repeated JSON parsing; still reads both files, checks freshness, complete footer, session, server, schema and heartbeat. Nested decoded data is treated as read-only in host code; returned top-level dictionary is separate. No on-wire format or poll interval change. Retains full crash tracing, automatic supplier tests, save compatibility and pagefile test configuration. All 13 offline suites passed enabled checks; procurement browser test skipped. No live DCS test or measured FPS/RAM benefit. See Cleanup_Plan.txt.

0.31q — NATIVE OBJECT AND PLACEMENT SAFETY
Start Commander.cmd, then manually host Antistasi_Syria_031x.miz.
Parked proxies now retain names and numeric unit/group IDs rather than native handles. Re-resolve and verify IDs before inspection and cleanup; do not destroy a replacement group or player-occupied aircraft. Three inherited delayed capture/convoy callbacks now reacquire matching groups and controllers instead of holding old handles. Active player and other native references are not all converted.
Static clearance searches now use a terrain-height vec3 sphere, with numeric surface checks and non-mutating vec2 coordinates. Depot/tower initial placement and rebuild reject occupied, invalid or runway-adjacent locations (runway margin for depots); failed initial placement enters normal rebuild logic for retry at a later minute tick. This can temporarily leave a site without supplies or communications; the existing stock cap may reduce local supplies while no depot exists. Legacy garrison placement fallback is intentionally retained. No precomputed terrain locations are claimed: native terrain and occupancy must be verified live.
All 12 offline test scripts passed their enabled checks, including TestNativeSafety.py. Procurement browser test deliberately skipped. Mock Lua tests do not establish DCS engine stability or timing. No save/bridge protocol change. Same 300-second baseline, delayed first journal, and automatic flight diagnostics.

ANTISTASI 0.31q — WAREHOUSE STARTUP SLICING AND RESTORE DELTAS
Run Start Commander.cmd and manually host Antistasi_Syria_031x.miz. Keep existing pagefile/graphics settings. Use a disposable fresh mission for comparison. During initial RED stock distribution, the staged startup coroutine now yields after 64 item operations (0.05 simulation seconds between resumes), re-resolving the warehouse by name rather than keeping the handle across yields. Initial counts and distribution rules are unchanged; the same item operations still occur, and startup takes longer. Non-coroutine fallback remains synchronous. Native restore skips numerically identical balances from a current warehouse inventory snapshot, falls back to original writes on missing/failed reads, and preserves the existing absent RED aircraft clearing rule. ClearWarehouse skips known zero quantities. Nearest-zone search filters side before distance calculations. New trace summary labels warehouse distribution and native warehouse restore. Detailed tracing, first checkpoint delay and automatic flight tests remain enabled. No native DCS run or measured FPS/RAM improvement. See Cleanup_Plan.txt.

ANTISTASI 0.31o — DEVELOPMENT-TIME PREPROCESSING, PHASE 2 (first pass)
Run Start Commander.cmd and manually host Antistasi_Syria_031x.miz.
No build tool is required by the host. Static registry embedded: 201 zone names, 73 late-activated templates, 165 aircraft role entries, 1,307 stock candidate rows across 25 stock types. 31 distinct default template names validated offline; none missing. Runtime checks use direct paths with full scan fallback. Land height still queried live. Stock quantities, live era filters, distribution, purchases, budget and save restoration unchanged in intent; sorted candidates change assignment of random draws, not quantity rules. Native warehouse mutation count is not reduced by this pass. Rebuild static data whenever mission templates, zone definitions or stock definitions change. See Cleanup_Plan.txt and Tools/StaticDataManifest.json. Original classifier and stock generator are retained as developer reference; old stock generator also retained as runtime fallback for unknown categories. Offline checks pass; native DCS crash not yet resolved or tested.

ANTISTASI 0.31n — LEAN RUNTIME, PHASE 1
Run Start Commander.cmd and manually host Antistasi_Syria_031x.miz.
Removed EWRS scripted reports, Jupiter admin commands and unused legacy MOTD. See Cleanup_Plan.txt for scope, diagnostic comparison and next phases. Keep crash tracing and automatic supplier tests enabled. First recovery journal at 240 seconds, then every five minutes. Based on 0.31m; live DCS validation required.

ANTISTASI 0.31m — PARKED AIRCRAFT IDENTITY
Run Start Commander.cmd and host Antistasi_Syria_031x.miz.
Parked fleet proxies receive valid generic NATO callsigns and tail numbers derived from fleet record IDs. Callsigns cycle after 72; tail numbers cycle after 999. These are display identifiers, not ownership keys. This addresses a suspected missing-callsign cause of -1 labels; DCS label rendering requires live confirmation. No global label or fleet logic changes.

ANTISTASI 0.31l — LIVE PLAYER FLEET LIST
Run Start Commander.cmd and host Antistasi_Syria_031x.miz.
When the mission is running and fleet initialization is complete, spectators
and unassigned BLUE players receive private DCS chat messages showing the
actual available parked aircraft, grouped by airfield and exact type, with
quantities. Open the native multiplayer chat on the aircraft selection screen.
Checks run every four simulation seconds; changed lists refresh after at least
eight seconds, unchanged lists after 45 seconds. Occupied slots and RED players
receive no reminders. Returning to spectators resumes the list. Previous chat
messages remain in history; the mission cannot pin or remove native chat.
Only fleet records marked parked AND available are included. The aircraft
selection menu itself is not modified, and the normal checkout still decides
whether a particular airframe can be claimed. No additional hook is required.
Network calls are wrapped in existing crash trace BEGIN/END/ERROR markers.
A missing network API disables the feature; the existing F10 Shared fleet
command remains available. This adds new network calls, so finish the 0.31k
crash investigation separately before using 0.31l to compare crashes.
Offline tests mock the multiplayer network API; actual DCS chat display and
slot transitions require multiplayer verification.

ANTISTASI 0.31k — DETAILED CRASH TRACE
Run Start Commander.cmd, then manually host Antistasi_Syria_031x.miz.
Keeps 0.31j procurement, all parallel diagnostics and normal campaign behavior.
The wire protocol and Saved Games/AntistasiCommander031i folder remain unchanged.
The trace is deliberately verbose and may slow simulation. Use this build for diagnosis.
CrashTrace.log is reset per mission Lua state. Each record is closed immediately:
sequence | simulation seconds | nesting depth | BEGIN/END/ERROR/MARK | operation | detail.
Line identifiers crossfire:N and mist:N refer to original 0.31j mission source lines.
Before/after records cover scheduled callbacks, MIST scheduled work, event handlers,
minute-tick zone operations, selected native APIs, save operations, bridge and tests.
ProcessTrace.jsonl samples DCS process memory and system commit about once per second,
with UTC timestamps, PID and actual Windows exit code if the process handle is acquired.
Send the entire Diagnostics/Sessions/<latest>/DCS-exit directory after an exit.
The live trace is also at Saved Games/DCS/AntistasiCommander031i/CrashTrace.log.
A last BEGIN without END/ERROR is a lead, not proof of cause; engine threads can
crash asynchronously. If tracing itself changes timing, compare against 0.31j.

COMMANDER 0.31j — AIRCRAFT-SPECIFIC PROCUREMENT (0.31i MISSION UNCHANGED)
Run Start Commander.cmd and host the included Antistasi_Syria_031x.miz.
Market > Procurement catalogue > Aircraft weapons: choose aircraft, weapon
family, exact variant and quantity. Fleet aircraft are listed first, with
counts. Add/Fill retains the existing shared mixed freight manifest.
CTLD supplies and the unfiltered warehouse catalogue remain separate views.
The aircraft filter is a procurement aid, not a loadout builder or restriction
on shared HQ stock. No in-game definition export or new hook is used.
Compatibility is a partial reference derived from pydcs simulator pylon
store definitions and matched against the provided DCS warehouse snapshot.
Only exact live warehouse IDs can appear in the filtered menu. Unmapped items
remain in the unfiltered catalogue; absence is not proof of incompatibility.
Source and exact data are in Commander/WeaponCompatibility.json. AIM-120B and
C appear only when the matching simulator entries exist; unsupported variants
are not invented. Pricing, transport, order validation, bridge, diagnostics
and all mission code are unchanged. This update is not a native crash fix.

ANTISTASI SYRIA 0.31i — AUTOMATIC DIAGNOSTICS
Use a disposable fresh campaign. All tests start automatically once the
campaign and live Commander heartbeat are ready. Preflight and a quiet
300 simulation-second stability baseline run first. Then all eight flight
checks overlap: spawn, controller, landing and roundtrip for each of C-130
and IL-76MD. Launches are separated by four simulation seconds and use
separate spawn positions. Each flight has a 30 simulation-minute overall
timeout and its own cleanup verification. Landing and roundtrip checks
require a real parking stand and 20 seconds stationary, exactly like
supplier deliveries. Four flights may compete for HQ's runway and stands;
congestion may cause a diagnostic failure rather than a broken aircraft.
Supplier dispatch is held until every test finishes and cleans up. A
cleanup failure holds dispatch for safety. F10 > Other > Antistasi
diagnostics retains status, cancel and individual manual tests.
TestSuite.log records each START, RESULT and summary and is copied at exit.
After cancelling, manual roundtrip tests can certify individual models.

GROUND HANDLING
- Supplier lands using DCS LandingReFuAr with a two-minute waypoint dwell,
  taxis to a stand and transfers cargo after 20 seconds stopped there.
- If parking is not confirmed within 10 simulation minutes after landing,
  supplier is retired; imports are marked lost, with no credit or automatic
  refund. Existing export failure/release rules remain in place.
- If departure stalls for 10 simulation minutes after cargo transfer,
  supplier is retired. Credited imports remain delivered; no duplicate
  delivery is created. Loaded exports still require successful exit for
  payment. The general inbound and outbound timeouts remain in force.
- DCS AI handles taxiing and takeoff. Despawning is a fallback, not proof
  of successful parking or departure. Test certification requires actual
  confirmed parking, takeoff, exit and cleanup.

Tests use the supplier spawn route builder but do not charge the campaign
or credit its inventory. Ordinary supplier dispatch is paused during a test.
The round-trip test uses a short approach near the HQ, rather than the full
normal inbound route, so passing it does not establish that every route is safe.
0.31i holds ordinary supplier flights until a successful round-trip test
for that aircraft type and HQ in the current session. Queued orders remain
reserved, not delivered, until certified. Only one ordinary supplier may
be active at once. The controller and observation delay is 60 simulation
seconds. Both supplier models and all diagnostic flights request SetImmortal and
SetInvisible in the initial waypoint actions at spawn. Normal flights and
landing/round-trip tests re-submit these after the existing 60-second
settling delay. Normal flights retry Lua command failures up to three times.
The radar reporting script also excludes ANTI_SUPPLY_ unit names. These
commands request AI invisibility and damage immunity, not visual invisibility
to human players. Their actual effects require live DCS verification.
This is a diagnostic containment build, not a proven native crash fix.
On detected DCS exit the launcher captures available logs, dumps and state
files under Diagnostics/Sessions/<session>/DCS-exit and leaves its CMD
window open after sanitisation restoration.
Actual flight completion depends on AI, airfield, terrain and DCS behaviour.

If DCS crashes, retain the DCS Logs/dcs.log and any crash report, plus
Saved Games/DCS/AntistasiCommander031i/FlightTests.log, TestSuite.log and the package's
Diagnostics/Commander_Status.txt. Last BEFORE marker without AFTER helps
identify a failing simulator call. Redact the private Commander URL/token
from logs before sharing. The definition exporter has been removed; the
normal equipment and aircraft catalogues remain.

Recovery: native campaign saves and original log-based journal retained.
Tools/Recover.html can read recovery journals; not tested with prior saves.

VERIFICATION
Tools/TestStandalone.py passed in Linux with Lua 5.4: sanitisation
normalisation, mission Lua parse, real file I/O with void write/close
returns, heartbeat, live projection and order acknowledgement. The DCS
APIs are mocked in that integration test. Website JavaScript syntax check
passed. Tools/TestParallelFlights.py also passed with mocked DCS APIs:
8 overlapping tests, unique spawn positions, all 10 results, parking and
departure timeout handling, no test cargo and retained delivered cargo. Actual Windows watchdog, DCS engine, aircraft tests and landings
have NOT been verified in this environment. This reconstructed build is
not a byte-identical continuation of 0.31e; features added after 0.30f that
are not recreated here may be missing (e.g. direct recovery checkpoint files).
