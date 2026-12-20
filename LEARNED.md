# Learned things

Short development notes. Read before changing a related system. Keep entries
small: problem, what worked or did not, rule for future changes, and evidence.
**Observed** means reported in DCS or an audit; **code/API** means verified in
source or documentation; **pending** means the proposed fix still needs a live run.

## Stasi next foundation

- **Helicopter purchases — reuse the existing aircraft order ledger and stock handoff.** Allow catalogued helicopters through Market and checkpoint validation, use a single native helicopter ferry from the existing offshore origin, sample transit terrain, and accept helicopter pad observations. Do not batch with fixed-wing aircraft or feed helicopter landings into runway approach learning/counts. Pending helicopter deliveries restart from offshore on rehost. The module passed 13 Lua 5.4 fixture assertions, and all eight new runtime anchors match the immutable template. Native flight, descent, landing, handoff, browser and full mission assembly still require verification.

- **Startup — preserve restore acknowledgement across file sharing failures.** Commander records the matching restore acknowledgement before attempting to unlink restore.txt and retries cleanup during the existing campaign poll. New sessions reset loaded state. Publish the required opening enemy manifest before the restore packet so a failed publication can be retried by a subsequent resume message. Seventeen host-method fixture assertions passed with temporary files and simulated sharing failures. The prior full-checkout workflow 49640749958 failed; native startup and full compilation are still unverified.

- **Startup — retry an unavailable Rayak warehouse handle before touching stock.** An initial nil/throw from getWarehouse now waits for the existing ten-second poll; writes/read-back failures still block. The Lua 5.4 fixture passed 16 assertions against the exact changed sync method. Added a complete-checkout check of ordinary fresh mission preparation and Lua 5.1 compilation; not yet executed against a complete checkout here. The previous workflow run 49639639031 failed with no step details available. No live startup or slot access has been verified by this increment.

- **Capture dispatch — separate vehicle creation and route assignment.** A successful M113 purchase now queues a movement request referencing that existing record on the next safe poll. Retry unavailable controllers for at most 20 mission seconds without purchasing another vehicle. Do not retry a task submission with an uncertain outcome automatically. Capture still requires native ground presence and a clear site. Lua 5.4 fixture passed 26 checks; actual spawn registration, movement and capture must still be verified in DCS.

- **Traffic geometry — broad phase and per-poll reuse.** Civilian route exclusion checks skip distant points and segments using conservative bounding boxes, retaining exact distance checks near the route. Inbound counting shares airfield geometry only inside one synchronous update; live aircraft observations remain separate and failed reads are retried. Lua 5.4 fixtures passed 2,039 assertions: 82,479 to 5,352 point distance calls, 10,545 to 697 segment distance calls, and 21 to one runway reads in the inbound fixture. Full generated mission and live DCS performance remain unverified.

- **FARP placement — share geometry within one synchronous construction attempt.** Reuse runway/parking lists and the airbase enumeration for the nine footprint samples, but retain per-point range filtering, terrain and live collision checks. Discard the context after the attempt; subsequent builds obtain fresh data. Reuse the centre height already sampled at the first footprint point. Lua 5.4 mock tests passed 51 assertions; a successful single-airbase placement uses one runway/parking query instead of nine and 45 height queries instead of 54. Live DCS performance remains unmeasured.

- **Ground polls — avoid census work without a capture candidate.** Query Blue ground presence first and shortlist sites with existing eligibility rules. Only then query Red ground units; any actual capture still requires a fresh uncontested census and the existing hold timer. Skip garrison group lookup during the existing ten-second spawn settling period, but observe retirements immediately. Local Lua 5.4 fixtures passed 2,959 assertions; Red census calls fell from 253 to 84 in simulated sequences, with equal capture outcomes and hold timers. Full generated runtime and DCS performance are unverified.

- **Aircraft observations — cache static model descriptions, not live native handles.** A successful descriptor and its computed footprint can be reused for the mission lifetime; retry missing models. Use the shared lookup once for ramp registration and the shared retirement check once per retirement attempt. Retiring displays still require both unit and group absence before removal. Lua 5.4 mock fixtures passed 1,024 assertions, including occupied, wrong-ID, moving and formation retirement rejection. The full generated mission and live performance remain unverified.

- **Ramp allocator — reuse pure geometric checks within a single choice.** The 10.6 m neighbour clearance cost does not depend on the candidate stand. Calculate neighbour separation from existing blocks once per selection instead of repeatedly. Keep fresh native occupancy and final clearance checks; skip the periodic ramp reservation when no available undisplayed aircraft needs a stand. Lua 5.4 fixtures reproduced the same selected stands, reservations and clearance-call order across 400 layouts; 489,040 to 16,000 separation calls on a dense synthetic ramp. Actual DCS performance is not yet measured.

- **Parking scheduling — observe existing reserve results, never recompute them for telemetry.** Legacy world.stands identifies an aircraft by fleet serial, not by a visible native object's identity. Preserve saved association separately from observed stand state. Rate-limit Rayak sampling, expire observations without refreshing on replays, and report the existing ramp reserve result without extra clearance searches. Candidate source assembly has unique anchor checks but is not a compiled/live mission or authenticated guard integration. Python and Lua fixtures passed.

- **Parking observations — native free is not allocatable.** Use existing getParking terminal and TO_AC filters, compare the full and free sets, and reject inconsistent or incomplete frames. Universal stands overlap plane/helicopter/large candidate classes. The existing allocator still must check footprint, scenery, native objects and arrival reserves; do not infer actual capacity from nominal free flags. A Lua mock producer and Python reader passed cross-language fixtures, including 512 stands. The candidate is not installed into the playable mission; native Lua and DCS verification remain open.

- **Physical observations — do not conflate parking displays, stock and persistent identity.** The legacy fleet heartbeat counts visible parked aircraft within available stock; it has no total stand count or session ID. Saved inventory and native census are separate observations. Join Blue ground objects only by explicit persistent ID, flag duplicate or contradictory matches, and never turn an absent native observation into a loss. Preserve limited/fog flags and reuse the existing multipart parser. Synthetic projections and real parser wire fixtures passed; actual host and native capacity remain unverified.

- **Host ownership and Syria reuse — lock before constructing the bridge.** DebugBridge clears its request spool during construction. The existing launcher now acquires the shared profile lock first, including the process check and all hook/autosave teardown. Local mock-host entrypoint tests passed; Windows and actual DCS remain unverified. Use the existing territory06 and frontline21 sources for immutable map indexes, not a duplicated catalogue. Frontier segments represent ownership geometry, not navigable routes or physical unit locations.

- **Offline log and profile ownership — retain handles and fail closed on evidence gaps.** Start a bounded log window before publishing; preserve incomplete record prefixes and verify file identity and trailing anchor. Rotation, truncation, observed rewrite or capacity failure invalidate the window, not the underlying command hold. A cooperative OS file lock survives across cooperating processes and is released on exit; never unlink its lock file. Existing legacy writers and hook consumption are not fenced until they honour the ownership contract. Linux filesystem/child and combined dispatcher fixtures passed; Windows and native proof remain unverified.

- **Offline ownership and receipts — distinguish configuration from native effect.** The existing Lua applyControl emits airfieldReport before its final acknowledgement. That report covers ATC, rapid handoff and runway preference, but omits alignment and does not carry the request ID. Matching contiguous evidence is corroboration only, not permission to settle. An opt-in in-process owner token fences legacy _send calls without proving cross-process exclusivity or hook consumption safety. Direct fixture tests passed; actual DCS, guard authentication and Windows remain open.

- **Offline native handoff — preserve the existing wire identity.** The original DebugBridge generates request IDs; the opt-in owned airfield path retains the outbox ID and checks permission just before publishing. Claim exactly the reviewed envelope, persist uncertainty before sending, and recheck epoch under the database lock. Neither a sent file nor an acknowledgement establishes the native effect. Never overwrite an existing request or staging file. Local mock-host and dispatcher fixtures passed; exclusive writer activation, native consumption fencing and real guard/receipt verification remain open.

- **Offline recovery — read the original command, do not reclaim it.** Page unresolved records at a pinned revision and check the current authority token; exact lookup can recover terminal evidence without redispatch. In the legacy host, economy_view and territory_view share the bridge lock, but Campaign.saved_seconds is assigned outside that lock. Capture the paired views, release the lock before worker I/O and recheck the cut. Content equality is diagnostic, not an ABA-safe revision or native permission. Targeted fixtures passed; full legacy host and native dispatch remain open.

- **Offline ordered outbox — claim before delivery, never resend uncertainty.** Commit the reservation, immutable request and sequence together; mark a claimed command uncertain before returning it. A new authority epoch fences old database writes, not an already-issued native send. Conflicting terminal evidence latches a durable hold. Six pre/post-commit process interruptions passed. Existing bridge applied/saved-delivery projections are hints until independent role-specific proof; no live dispatch or settlement is enabled.

- **Offline persistence — separate receipt identity from native proof.** Reserve and settle an isolated game balance in one SQLite transaction with immutable request identity and terminal receipt. Process exits before and after commit preserved atomic state; retry returned the original revision without duplicate debit. Reject unverified settlement and mismatched campaign/schema. A digest is not evidence of a native effect; production authority and conflict holds remain required. The checkpoint extractor verifies bounded original JSON and SHA-256 before calling the legacy validator; full legacy save validation and Windows durability are still untested.

- **Offline persistent worker — fence all review identities.** A new worker epoch alone is insufficient because independent sessions can reuse epoch and revision numbers. Include session identity, epoch and authoritative revision. Check candidate readiness before retiring the incumbent, and never apply a stale review. Persistent inherited-pipe fixtures and actual legacy pure-function parity passed on Linux; this does not establish live authority transfer, saved-campaign parity or Windows behaviour. Keep the diagnostic exchange off the safety loop and DCS callbacks.

- **Offline external worker — keep authority separate.** A replaceable C++ worker can calculate income, site benefits and prices using immutable inputs over child pipes. Validate exact operation, sequence, revision and checked integer ranges; reject the entire batch on errors or timeout. A new child reproduces results without owning cash, saves or native commands. This is a shadow transport, not authenticated live handoff. Local Linux arithmetic and child-process fixtures passed; actual host snapshot parity and Windows verification remain open.

- **Guard integration — sensor freshness and escalation.** A queried value is not necessarily newly acquired hardware telemetry. Match approved CPU and sensor identity, epoch and one-use challenge; do not accept ordinary host temperatures as trusted. WMI discovery is diagnostic only until freshness is proven. Re-evaluate urgent conditions even after a shutdown has latched: late critical heat must bypass a pending checkpoint. Low/unknown unplugged charge cannot justify a checkpoint wait. Portable integrated fixtures pass; Windows provider, authenticated IPC and real shutdown remain open.

- **Offline supervisor tests — deadlines and ownership.** Repeated stop signals must not extend checkpoint or close deadlines; a critical escalation may shorten them. An expired watchdog epoch cannot be revived by a delayed heartbeat. A permit expires from challenge issue, not reply arrival. Keep retained process handles; no PID/name-based termination and no forced close without explicit authorisation. Linux policy and supervisor fixtures passed; actual Windows ownership, authenticated IPC and DCS shutdown remain unverified.

- **Offline archive check — 06a30 source mirror.** Verify the preserved MIZ SHA-256 before extracting its Lua. Stored Lua CRC matched; only lines 724–728 differed. Restored mirror, re-fetched and compared exactly (0a7c50b0). Full release checker and prepared runtime regression pending. Do not change archive digest or weaken equality check.
- **Implementation — guard probe is not protection.** Windows power/memory/commit/disk acquisition has no verified CPU sensor or process shutdown yet. Treat missing readings as unknown, fail closed; a successful diagnostic command is not permission to start DCS. Never count rapid repeated readings as spaced preflight evidence.

## Placement coverage

- **Code/API — a search radius can miss overlapping footprints.** The
  sphere in foundation.lua:425 can exclude centres inside the horizontal
  and vertical overlap limits. ground_manager.lua:51–60 filters by base
  origin even if a strip extends into the area. Require coverage of the
  expanded geometry before reporting clear. [Arithmetic and pending native
  checks](docs/plan/mission-next/02b5-terrain-world-pseudocode.md).

## Prepared mission checks

- **Observed — the template has no neutral country.** DCS only exposes a
  country to `coalition.side.NEUTRAL` when the mission file assigns it, and
  every release left `coalition.neutrals.country` empty, so
  `civilian_traffic.lua` logged `no native neutral country available` and never
  ran. `neutral07.py` now writes `UN_PEACEKEEPERS` (id 82, the installed
  database's value) into the prepared `mission` only. Prefer a prepare-time
  patch over editing the release template. [06a31](docs/native06a31.md)
- **Offline source test — A/B and pending clocks.** A stubbed accept_world
  accepted a matching stamp for B when A was prepared and consumed a newer
  pending clock value. Check both archive slot and settings revision. A
  nested labels key was also patched as if it were direct. Use exact paths.
  [Settings fixtures](docs/plan/mission-next/02b8-mission-settings-pseudocode.md).
- **Offline assembly — removal paths.** Two of 13 explicit removal sites
  pass a method reference. Scanning only colon calls misses them. The
  pre-host intermediate compiled under Lua 5.4. Final MIZ and DCS pending.
  [Audit](docs/plan/mission-next/02-native-adapter-catalogue.md).
- **Code/API — deposit merge.** supply_transport.lua checks an offset then
  may change its coordinates to merge into a prior deposit. Recheck the
  actual destination and reserve incoming capacity before a mass change.
  [Cargo](docs/plan/mission-next/02b7-cargo-pseudocode.md).

## Player checkout and recovery

- **Code/API — reconnect can clear pending recovery.** The recovery26.py
  patch clears the recovery record on a matching roster return. Preserve
  any issued effect until verified. player_recovery.lua can also release
  a missing grounded unit from a near-base sample. Require verified parking
  or an independent survivor handoff. [Design and pending multiplayer
  checks](docs/plan/mission-next/02b6-player-pseudocode.md).

## Aircraft and native spawning

- **Observed — no Red ground departure produces a native unit.** In the live
  06a30 session every Red launch accepted `addGroup` at a free parking stand
  (0, 1, 2, 6, 20) or the cleared runway and then reported
  `native group/unit absent` for 40 s, at airfields 120, 129, 736 and 1279.
  The airborne start above the same home field verified every time. Red flights
  now start airborne, and the retry ladder offers parking then runway before
  holding the airframe. The native ground-start cause is still unverified;
  do not reorder the default back to parking without new live evidence.
  [06a31](docs/native06a31.md)

- **Observed — a clean sortie has no ammunition to read back.** DCS returns no
  ammunition table for an airframe carrying no weapons, so RQ-1A Predator,
  MQ-9 Reaper and Mi-8MT launches were held forever as
  `ammunition not ready`. Waive readback only when the sortie bought no stores
  (`expectedMissiles` and `expectedBombs` both nil). A paid loadout still
  requires an exact count. [06a31](docs/native06a31.md)

- **Code/API — addGroup is asynchronous.** Do not read controllers/ammo or
  assume the native unit exists in the creation tick. Poll by name and verify
  identity on later safe ticks. Red launch now waits 10 s, retries until 40 s.
  Live fix pending. [Details](docs/enemy-delayed-spawn.md)
- **Observed — held Red aircraft froze unrelated operations.** One global
  blocked latch stopped CAP, UAVs and deliveries while purchases continued.
  Isolate uncertain aircraft; reserve their role capacity only if native
  objects may still exist. Removing the latch allowed more launch attempts,
  not proof of successful spawning. [Details](docs/enemy-quarantine.md)
- **Observed — 20 held, zero losses, 24 missiles issued.** A paid grant is not
  a confirmed sortie. Count active only after native verification. Diagnose
  using dcs.log BEFORE/AFTER addGroup and verification errors, not just UI
  totals. Do not automatically refund or recreate uncertain aircraft.
- **Code/API — serialize native mutations.** One group addition/removal per
  safe poll; reserve parking before creation and verify by name/ID. Keep
  uncertain mutations isolated rather than duplicate native aircraft.
- **Code/API — landing is not delivery failure.** Do not classify a missing
  aircraft immediately after touchdown as a loss. Observe the landing/settling
  state and settle cargo once. Check actual runway and compatible parking.
  [Landing investigations](docs/native06a24.md)

## Warehouse and rearming

- **Observed — exact IDs matter.** Rayak audit contained 1,328 resource IDs.
  Do not treat a CLSID or external database weapon name as a confirmed
  warehouse item; check Warehouse.getResourceMap and native getItemCount.
- **Observed — triple Maverick shortage not established.** Audit showed
  96 AGM-65D and 1,000 LAU-88 racks. One missile loading does not prove triple
  loading works. Test one versus three on the same pylon and rearm on ground;
  capture dcs.log and before/after counts. Root cause still pending.
- **Observed — prefix matching missed utilities.** LITENING, ECM pods and
  gun mounts appeared at zero. Use native wsType plus category and exact
  exceptions; do not make loaded explosive stores renewable.
- **Code/API — separate finite stores and reusable hardware.** Market ammo
  remains finite; racks, gun ammunition and verified utility stock replenish.
  Never set unlimitedMunitions to true as a rearm workaround. Native
  read-back verifies writes. FARP paid ammunition is a separate feature gap.
  [Audit notes](docs/rayak-native-audit.md)
- **Code/API — audit completeness matters.** Assemble all indexed records
  from a single mission session; a null count is unreadable, not zero.
  Verify session before using an older WarehouseAudit.json.

## Campaign, bridge and performance

- **Observed — heartbeat is not readiness.** Old sessions published a
  heartbeat without a working direct snapshot. Require verified campaign
  handshake, inventory/slot restoration and Campaign READY before joining.
  [Crash investigation](docs/investigation.md)
- **Code/API — keep save and native identity distinct.** Use session IDs,
  validated checkpoint data, atomic writes and a prepared mission stamp.
  A complete save does not prove aircraft checkout, delivery or clean exit.
- **Observed — do not merge different crash signatures.** The historical
  DCS.exe, dx11backend.dll and lua.dll failures are distinct until evidence
  links them. Record logs and compare one subsystem at a time.
- **Code/API — dynamic garrisons.** Load hostile groups by proximity and
  threat range; preserve stable loss slots. Optional scenery must not block
  unit placement; avoid roads, water, steep slopes and airfield surfaces.
  Live scenery verification pending. [Details](docs/site-scenery.md)
- **Code/API — mission options differ from map text.** Unit labels are
  mission forced options and label format, not territory markers. No
  supported independent 6x multiplayer daylight function established.
  Native label result pending. [Details](docs/unit-labels.md)
- **Owner rule — fresh campaign per playable change.** Launching changed
  runtime or Commander sources stages a new empty slot; same build resumes.
  Keep previous checkpoints, never silently delete or migrate them into a
  new feature test. Explicitly load an older save only for a restore test.

## Landing, routing and aircraft groups

- **Code audit — failed geometry query is not outside the airfield.**
  `Fleet.aircraft.onField` can return false when native runway/parking
  queries are unsuccessful. Treat incomplete coverage as unknown in the
  new adapter; positive obstruction evidence and complete clear evidence
  have different requirements. No inferred native clearance. Native proof
  remains pending. [N02B.2](docs/plan/mission-next/02b2-aircraft-airfield-pseudocode.md)

- **Code audit — runway stop is not parking.** In foundation.lua:2758–2778,
  supplier stock-only handoff comments say outside the runway, but the
  predicate includes `runway stop` and can select an early dwell. Preserve
  this as a separate role-specific review, not general parking or clearance
  evidence. Native effect and intended exception remain pending verification.
  [N02B.2](docs/plan/mission-next/02b2-aircraft-airfield-pseudocode.md)

- **Upstream API review — clearance is not native authority.** MOOSE
  documents limited runway control; its scheduler cannot be assumed to
  bypass DCS runway occupancy checks. Radio silence is not a bypass.
  Native landing-style options and formation lineup are worth versioned
  tests; terrain roadnet/stand data is a read-only discovery lead. Keep
  desired, accepted and observed states distinct. No native occupancy
  override, exact runway or taxi assignment interface established.
  [N01B investigation](docs/plan/mission-next/01b-airfield-native-feasibility.md)

- **Observed — runway preference is not a clearance.** Aircraft routed
  toward 04 circled and landed on 22 at Rayak. Request 22 where appropriate;
  native ATC retains final authority. [06a6](docs/native06a6.md)
- **Observed — silent ATC did not solve landing behaviour.** The owner
  reported no observable effect. Radio silence is not a runway occupancy
  bypass. [06a17](docs/native06a17.md)
- **Code/API — learn actual touchdown direction.** Use runway geometry and
  rolling velocity or landing observations, not the requested waypoint.
  Expire learned direction after 900 s or wind change above 1.5 m/s; these
  are Stasi heuristics, not DCS ATC rules. [06a18](docs/native06a18.md)
- **Observed — do not remove the lead while the wingman is airborne.**
  The owner reported lost waypoints after one group member was removed.
  Retain the group until every surviving member is independently eligible
  for handoff; keep individual receipts. Live fix pending.
  [06a30](docs/native06a30.md)
- **Code/API — paired landing is a request.** Native landing option 36
  requests straight-in (0) or paired (1); it cannot guarantee simultaneous
  touchdown. Never merge already airborne groups by deleting and respawning
  them. [06a29](docs/native06a29.md)
- **Code/API — waypoint speed applies to the incoming leg.** Requesting
  approach speed at both slowdown and alignment points caused an early
  requested brake. Retain transit speed at the preceding point and request
  the cap at alignment. Native AI may still brake earlier.
  [06a21](docs/native06a21.md)
- **Code/API — direct controller speed changes are risky.** Earlier
  controller experiments were associated with crashes; Lua pcall cannot
  catch a native process crash. Prefer spawn route tasks; leave direct
  setSpeed and airborne rerouting off by default.
  [06a9](docs/native06a9.md), [06a18](docs/native06a18.md)

- **Observed — DCS.exe launch paths are Windows-specific.** The `D:\DCS World\bin\DCS.exe` path works via `Start-Process` but fails with `cmd /c`. PowerShell -Command works for starting DCS. The mission file path uses backslashes in PowerShell but forward slashes in cmd. Always use `Start-Process` with `-FilePath` for DCS launches. [06a33](docs/native06a33.md)
- **Code/API — short arrivals still require valid terrain.** Keep the
  final alignment on the runway centreline, sample the entire route and
  reject an unsafe route. Offset feeders can shorten the flight without
  requiring every earlier leg to align with the runway.
  [06a20](docs/native06a20.md)
- **Code/API — offshore spawn search is approximate.** Sample water and
  separation, reject inland lakes and share reservations across concurrent
  flights. Do not silently fall back to land when no valid position is
  found. [06a20](docs/native06a20.md), [06a28](docs/native06a28.md)
- **Code/API — parking shortage is not necessarily a departure failure.**
  For inbound deliveries, a missing compatible destination stand need not
  reject departure. Observe native landing and handoff; do not force an
  occupied runway clear. Live concurrency remains unverified.
  [06a28](docs/native06a28.md)

## Persistence, command handling and diagnosis

- **Observed — Windows sharing violations are transient.** DCS held
  request.txt open and host unlink raised error 32. Defer deletion, retain
  the acknowledged result, retry cleanup, and block new submissions until
  the spool is clear. Do not swallow unrelated permission errors.
  [Details](docs/request-sharing.md)
- **Code/API — queued is not completed.** A matching queued acknowledgement
  can free the single request spool; it must not grant the order's final
  inventory credit. Keep each order ID, debit and receipt independent.
  [06a22](docs/native06a22.md)
- **Code/API — uncertain receipt must not be replayed.** A partial native
  warehouse write may already have credited some items. Keep the order
  under review and inspect log/read-back rather than repeat the manifest.
  [05a](docs/native05a.md)
- **Code/API — no guaranteed shutdown save.** Checkpoints run every 60
  advancing simulation seconds. Pausing stops progress; request a save
  while unpaused and confirm its timestamp before exit. A crash may lose
  changes since the last verified checkpoint. [04a](docs/native04a.md)
- **Code/API — recover a verified generation, not a partial file.** Check
  chunk count, checksum, schema and saved-file digest before committing.
  Keep several generations and reject wholly damaged history; don't
  silently start over on corruption. [04a](docs/native04a.md)
- **Code/API — hot reload is narrow.** The arrival policy can reload at
  idle with bounded trusted source, schema/geometry checks and rollback.
  Do not rerun core mission Lua, duplicate timers/event handlers or assume
  other systems support live reload. [06a16](docs/native06a16.md)
- **Observed — removing one suspected subsystem did not prove a crash fix.**
  Legacy B still stopped at 135.100 s without purchases or repeated parking;
  E still failed with journalling disabled. Test spectator, slot entry and
  deliveries separately. The final log marker is a time boundary, not proof
  of the crashing instruction. [Investigation](docs/investigation.md)
- **Code/API — diagnostics must not change paid inventory.** Keep test
  identities separate; cancel only registered test groups, never player
  or paid aircraft. A parallel stress test is not an isolated comparison.
  [06a13](docs/native06a13.md), [06a17](docs/native06a17.md)

## Stock, ownership and content boundaries

- **Observed — inherited aircraft stock leaks into player slots.** The
  template had 100 F-14BU entries with no owned F-14BU. Clear all native
  aircraft warehouse keys, including unknown types, before restoring the
  verified fleet. Host the prepared mission, not the raw template.
  [06a27](docs/native06a27.md)
- **Code/API — native ammunition is the runtime authority.** Restore
  quantities once, then read actual usage. Reapplying the saved counts on
  every poll would undo consumption. Cumulative receipts are not stock.
  [05a](docs/native05a.md)
- **Code/API — streaming removal is not a casualty.** Require confirmed
  native identity and repeated missing/dead observations before recording
  a loss; preserve stable slot IDs. A failed placement is not a destroyed
  unit. Exact surviving damage/ammunition is not established as persistent.
  [06a25](docs/native06a25.md)
- **Code/API — ownership needs physical evidence.** In the Blue capture
  implementation, living grounded friendly ground units must hold the zone;
  aircraft do not count, and unresolved defenders block capture. Income
  starts prospectively after verified ownership, not retroactively.
  [06a26](docs/native06a26.md)
- **Code/API — CTLD and construction share one ledger.** Do not initialise
  legacy CTLD beside the rebuild and create two spendable supply pools.
  Current native cargo menus are not a full physical-crate/troop port.
  [Player menus](docs/player-radio-menus.md)
- **Code/API — free debug orders are still validated.** Only the
  authenticated host debug endpoint may set zero cost; keep ordinary Market
  prices server-controlled and retain manifest and receipt checks.
  [06a23](docs/native06a23.md)
- **Code/API — installed liveries are host-dependent.** Discover folder IDs
  and read descriptions as data, not executable Lua. Omit unknown skins and
  use native defaults; custom skins require matching client installations.
  [06a7](docs/native06a7.md)

- **Code/API — a restored save is not permission to spawn.** Commander
  previously called restore ready, and the mission emitted a separate
  READY while the hook only gave advice. Use one server-side admission
  gate, reject premature slot attempts, and force bypassed dynamic slots
  back to spectators. Confirm native stock and enemy/airfield sync first.
  Live enforcement pending. [Startup](docs/startup-gate.md)

- **Code/API — distinguish ownership, active records and native presence.**
  Procurement targets include active usable airframes. Reserve counts alone
  cannot be compared to that target. Recent native presence is separate
  from checkpoint sorties; pending creation and absent reports are not
  verified aircraft. Gate host mutations on admission, and restore captured
  warehouses before READY. See [consistency audit](docs/consistency-audit.md).

- **Observed — patch anchors can collide after composition.** The site
  scenery heading suffix also matched Red counterattack infantry, so the
  prepared mission refused to build. Use a full subsystem-specific statement,
  preserve strict uniqueness, and test the complete ordered runtime pipeline
  against the actual release MIZ, not just the foundation source.

- **Code/API — price policy is not a purchase price.** Apply the factory
  discount on the server, show the same per-unit quote in Commander, and
  retain the agreed discount on each receipt. Never reprice past orders
  after a factory changes hands.

- **Code/API — a native air role needs both a store profile and a task.**
  Only procure supported roles automatically; count stores per rack rather
  than pylons, debit before grant, verify ammunition category and quantity
  after registration. Strike/bomber tasks use positively observed virtual
  group IDs, never saved native IDs or scripted damage. Live tests pending.

- **Observed — locking every non-spectator slot can deadlock a listen
  server.** The owner reported mission loading only begins after entering
  a slot. Permit the existing Blue Observer role throughout loading and
  exclude it from premature-slot eviction; continue blocking aircraft
  and command roles. Wait for the native model clock before mission Lua
  bridge calls. A pre-start role is not a checked-out airframe.
  [Startup](docs/startup-gate.md)

- **Code/API — transported units use the existing construction ledger.**
  Pay supplies when loading; on verified unloading the same debit moves
  from the cargo receipt to the permanent ground records. A deployed
  receipt references exactly one unique package. Loaded cargo is lost on
  disconnect/rehost under existing rules. Queue native deployment rather
  than spawning directly from a radio callback. Live test pending.
  [Unit cargo](docs/unit-cargo.md)

- **Observed / code — startup work must not inherit the gameplay tick
  unnecessarily.** Waiting for 43 non-HQ airfields at one per 2-second
  gameplay poll adds about 86 simulation seconds. During pre-admission
  ownership work use a 0.25-second tick after a native operation, retain
  one operation per tick, and back off normally when no progress is possible.
  Restore captured warehouses immediately after ownership, not at the next
  periodic HQ refresh. Do not remove essential verification to speed startup.
  Live timing pending. [Startup](docs/startup-gate.md)

- **Observed — native airbase names are not Lua enum keys.** The Dec 15
  log showed 15 distinct ownership failures and no READY after three
  minutes. Resolve against native airdrome names and unique local geometry;
  record exact resolution and failure reasons. Unresolved hostile airfields
  retry later and cannot host native flights or capture until verified;
  friendly airfields still gate admission.
- **Observed — empty bridge result does not mean the call did not execute.**
  The restore log proved execution although the hook logged an empty reply.
  For startup use a mission log acknowledgement relayed by Commander, bound
  to both the campaign session and a new hook challenge per mission load.
  Do not unlock from a stale file or a heartbeat alone. Live verification
  pending.

- **Observed — numeral concatenation blocks mission preparation.** The
  CTLD cargo label used `r.amount*5..` and failed the generated Lua syntax
  guard. Write `(r.amount * 5) ..` instead. Check every runtime fragment and
  the composed release script before committing playable changes; retain
  the syntax guard rather than bypass it.

- **Code/API — native labels group objects into broad categories.** A
  client-side Labels.lua can show literal AIR/GND/NAV and range-dependent
  symbols, but does not provide a per-model classifier for SAM/AAA/tanks.
  Mission-embedded labels override Saved Games presets. Preserve maximum
  ranges; no mission runtime or external export overlay is needed.
  [Details](docs/unit-labels.md)

- **Code/API — both Red aircraft spawn builders omitted required native
  unit fields.** Include altitude type, numeric Red callsign and string
  parking identifier. The Blue ramp builder already supplied a callsign.
  Preserve the initial addGroup error separately from subsequent lookup
  failures, and log session-bound verification/hold details for Commander.
  The dashboard showed three held aircraft but the corresponding live log
  was not supplied; this is a code defect, not a confirmed explanation of
  those exact holds. Live verification pending.

- **Code/API — native Red departure and landing recovery.** Prefer
  parking/taxi, then clear runway, then an airborne native start above
  the verified home airfield. A confirmed aircraft stationary before
  takeoff for 180 seconds may be retired and retried with the next mode
  only after native disappearance is verified. Never retry an uncertain
  addGroup outcome. Normal native landing/taxi remains preferred;
  recover stationary aircraft at home after touchdown and confirm
  disappearance before returning ownership. Paid stores are not refunded
  or duplicated during a departure retry. Native testing pending.
  [Details](docs/enemy-departure.md)

- **Observed / code — absent native starts need a bounded fallback.**
  Commander reported a MiG-21 held for native group/unit absent. The
  previous departure fallback covered parking selection and stationary
  verified aircraft only. After a successful addGroup result, repeated
  complete absence with no observed birth or loss can advance one
  departure mode; partial identity, a native exception, or final airborne
  failure remains held. Keep pending birth/loss events separate from
  normal active-flight events. Exact DCS cause remains unverified.

- **Code/API — aircraft creation belongs in one native boundary.**
  All seven aircraft creation paths now go through Fleet.aircraft.spawn;
  do not add a new direct aircraft addGroup call. Shared identity checks,
  registration windows, departure planner and airfield geometry reuse
  existing Blue ramp and supplier logic. Civilian and replacement
  recovery verification is deferred instead of inspecting a fresh group
  immediately. Role-specific receipts and mission routes stay separate.
  Legacy reference: src/mission/campaign/fleet.lua (stand allocation,
  callsigns); delayed readback retained from the rebuild. Live pending.
  [Architecture](docs/aircraft-manager.md)

- **Code/API — consolidate mechanics, not faction policy.** All ground
  creation paths use Fleet.ground.spawn; terrain/field geometry, capture
  timing and ownership transfer use shared helpers. Preserve distinct
  paid receipt and streaming rules. Red counterattack verification now
  waits for registration; Blue construction still uses its synchronous
  receipt contract and needs a separate transactional migration.
  HQ and secondary warehouses share item read/restore; factions share
  income and treasury arithmetic. Legacy references: campaign/streaming.lua,
  opposition.lua and treasury.lua. Live verification pending.

- **Code/API — use unit controllers for native sensor detections.** DCS
  documents getDetectedTargets on unit controllers, with all sensor modes
  when called without filters. The old Red group-controller optical-only
  scan could miss detections. Both sides now use a common sensor adapter.
  Blue receives bounded, live contact counts and targeted-launch/hit
  event counts; the latter never grant an attacker location. Red saved
  site reports retain their existing position/visibility gate. No
  guarantee of individual human cockpit RWR export, persistent Blue
  history, or native F10 fog behavior. Live verification pending.

- **Observed / code — verified presence does not mean sustained flight.**
  User observed a MiG-21 take off and land soon afterwards; a Predator
  was held for ammunition not ready. Native CAP now has a ten-minute
  timed orbit with a separate en-route task. Clean unarmed recon may
  register with nil ammo readback, explicitly logged; paid combat still
  requires exact ammo counts. Actual takeoff/landing, early return and
  current phase/fuel are logged separately from the saved sortie ledger.
  Exact early-return cause and nil ammo native semantics remain unverified.

- **Offline prototype — ledger status is not native readiness.** The
  AI lab projects existing records without mutating them, treats unknown
  ownership and missing observations explicitly, and ranks non-executable
  review objectives. Four local fixture tests passed; 3,000 evaluations
  (201 synthetic sites, 100 aircraft) median 0.276 ms, p95 0.432 ms.
  No live integration or DCS latency measured. See tools/ai_lab/README.md.

- **Code/API (upstream documentation) — external DCS RPC is established.**
  DCS-gRPC documents typed RPCs, event streams, bounded request throughput
  and optional authentication. MOOSE/MIST centralize events and scheduling.
  Evaluate transport with harmless read-only fixtures; keep Eval disabled,
  preserve Stasi receipts and identity guarantees. No local validation yet.
  [Reference review](docs/plan/ai-implementation/10-external-references.md)

## How to add a lesson

Add one short bullet under the relevant section when a test exposes a
failure, confirms a fix or establishes a DCS constraint. Mark evidence and
link the detailed log/commit/doc if available. Update pending entries once
the owner verifies them live; do not promote assumptions to observed facts.


- **Code/API — native detection and last-known position (06a34).** Unit-controller `getDetectedTargets` lists sensor contacts; `isTargetDetected` supplies detection, identification, range and last-known position. Visibility is not a prerequisite for radar detection. Do not use a detected object's true position or unidentified type to populate campaign intelligence. Ground/ship controllers in loaded units contribute positive classified site reports; virtual sites cannot detect. Commander Intelligence exposes both sampled native observations and checkpoint reports separately. Native ground/controller behavior still needs DCS testing; see docs/native06a34.md.

- **Code/API — reactive game decisions (06a35).** The original two native combat slots also constrained reactions to separate regions. Bounded extra response slots now count active/native pending launches and outstanding grants together, while keeping the existing two-pending-loadout protocol. Native positive air reports can enter the session QRF list without waiting for a host checkpoint. Overlapping positive reports are fused for a short bounded window rather than letting one scanner erase another's observations. Ground reports remain site-local; air reports refer to the defensive game area. These improvements require live DCS testing.

- **Code/API — independent evidence and manifest policy (06a36).** A newer partial sensor report is not a negative observation of every other contact category. Positive air/ground/air-defence evidence now has independent clocks; old single-report saves seed that memory conservatively. Regional posture is based on report continuity, not hidden player intent. The host manifest restores recently identified defence memory and sends the configured advanced fighter commitment to the existing bounded scheduler. Retain the existing two-pending-loadout and four-combat-aircraft limits. Live DCS confirmation remains necessary.

- Coordinated objectives: keep the paid request, transport ticket, reconnaissance observation and objective ownership distinct. A returned support sortie is not evidence of success; a failed delivery is inconclusive and a capture requires native ownership evidence. Do not keep repeatedly buying an unresolved deployed team.

- Zone variation: seed layout and roster by the stable site ID instead of session RNG; preserve defender slot counts so loss receipts remain valid. Optional unit variants need native descriptor validation and a known fallback. Decorative props are not defenders; check their footprints, map scenery, terrain, runway and parking clearance before native creation. Never bypass these checks to force a placement.

- DCS flight route requests: speed is m/s and BARO is MSL. Lock speed rather than ETA on ordinary flying waypoints when a planned speed matters. Preserve native takeoff, landing, orbit and goal tasks; a plan is not proof that the DCS controller followed it. Check descriptor speed bounds and terrain samples before dispatch, and keep planned route values distinct from actual telemetry.

- An identified unlocated DCS contact must not fabricate a hostile coordinate. For game response eligibility, use a nearby Red reporting unit's own location or a hit victim's own location, keeping session-local alerts distinct from located saved evidence. Count both pending and registered aircraft before permitting a second paid response; a cooldown and wave receipt prevent unlimited retries.

- **Code/API — visible drone location (06a41).** DCS documents `lastTime` and `lastPos` as meaningful only when a detected contact is no longer visible. While native visibility and range are both confirmed, sample the object's game position and use the current scan clock; otherwise use only a valid controller-reported historical position. A bearing-only contact must remain unlocated. Commander now shows the range flag. Mocked drone-to-campaign tests pass; actual DCS sensor flags and reaction still need live verification.

- **Code/API — airfield footprint and neutral map ownership (06a42).** Native runway centers, runway lengths/widths/headings and all valid parking terminals can define a campaign rectangle with a gameplay margin, instead of relying on a radius around an airbase reference point. Share its polygon with capture and Commander; retain catalogue fallback if native data is incomplete. Update existing F10 mark colours in place on transfer and retry missing/stale marks. Native DCS map symbols are separate. Mock geometry, wire and UI checks passed; verify on Syria live.

- **Code/API — game contact memory and objective selection (06a43).** Keep native sensor coordinate samples separate from site counts; a report outside a site may justify a game recon review, but must not fabricate site occupation. Native object IDs are session-local, never restored as target identities. Limit contact history to 128 recent observations and 30 campaign minutes; save observations through the existing checkpoint checksum and restore bounded review coordinates through the manifest. Shared combat, recon and delivery objective ordering retains native readiness and paid-grant checks; diagnostics report candidate status rather than asserting a launch. Offline fixture tests pass; live DCS remains unverified.

- 06a44: ground movement uses the same finite paid operation ledger and native
  ground group route; arrival is not capture. Keep route/identity verification
  and uncompromised hold separate from checkpoint payment. Mobile teams are
  session-local until adopted; don't replay spent operations on rehost.

- 06a45: distinguish a host payment request from a native registering patrol;
  older airframe IDs do not determine which paid job should launch first.
  Role-specific reserve counts are useful separately from total home inventory.

- 06a46: verified native game progress is not the same as aircraft recovery
  or objective victory. Record both independently; legacy data is unknown,
  not a failed assessment. Start operation retry timing at the observed
  resolution checkpoint and never refresh it on duplicate receipts.

- 06a47: an identified native game air-defence report can interrupt an aircraft
  assignment without requiring an invented contact position. Keep the
  requested return distinct from actual controller acceptance and recovered
  aircraft. The game objective cooldown is not a SAM range or safe route.

- 06a48: game avoidance needs a diversion-first decision rather than a
  blanket withdrawal. Preserve native objective tasks and distinguish a
  temporary map exclusion from an actual weapon envelope. A rejected native
  task is not acceptance. Unknown locations cannot obstruct a geometric route.

- 06a49: unlimited mission warehouses must not be read back as finite
  ammunition counts or used to gate player slots. Keep airframe warehouse
  verification independent. Bill increases in each player's observed game
  ammo counts (not firing), persist the faction liability, and reserve
  existing market commitments before debiting the treasury.

- 06a50: game route revalidation should compare the accepted waypoint path
  against changed abstract exclusion geometry, preserve explicit mission
  permissions, and avoid task replacement on repeated identical reports.
  Existing paid AI ammunition is consumed before buying a new load; the
  request/grant handshake remains the duplicate-charge guard.

- 06a51: Commander is the only player equipment placement and movement
  interface. Keep exact individual coordinates and persistent native group
  identity, and reject invalid or overlapping positions instead of moving
  units. Airfield layout geometry is separate from ownership boundaries.
- Project rule: increment the release and start a fresh save on every update.
  Do not migrate prior releases; old files remain on disk.

### Foundation 06a52 — Red native ground-start investigation
- Template preparation zeros native aircraft warehouses. Before a Red ground
  launch, authorize the selected campaign-owned airframe in its native Red
  warehouse and verify the count. Earlier missing native ground aircraft
  might be related; only a live DCS session can confirm that.
- Keep native registration serialized at an airfield and preserve the paid
  request until the registration result. Retry a conclusively absent parking
  launch on the runway; do not silently replace it with an airborne unit.
- Use numeric parking identifiers consistent with the existing Blue parking
  format; do not assume a successful addGroup call proves a unit exists.

### Foundation 06a53 — Site grouping
- DCS does not provide a verified non-destructive native append operation through the current integration. Preserve existing live groups and consolidate surviving construction records only during normal restoration.
- Check simulator catalogue preset completeness separately for each native group, not by summing incompatible separate groups. Do not represent a complete catalogue preset as verified native operation.

### Foundation 06a54 — Moving individually placed equipment
- Keep actual live coordinates separate from a planned relocation in the checkpoint. On verified native restoration, commit the planned position and clear it; destruction/recovery cancels it.
- Allow overlaps for explicit individual construction/relocation, while keeping terrain and airfield geometry checks. A native spawn can still fail.
- Native ground movement controls the whole group. A one-unit drive is limited to an ordinary singleton rather than unexpectedly moving the rest of a group.

### Foundation 06a55 — Neutral-site game charters
- Use the same treasury order journal to reserve charter costs, and charge once on verified native dispatch. A successful transport arrival is separate from a paid dispatch or verified capture.
- Both game charter modes create persistent infantry only after native arrival, then retire the temporary carrier. Normal site capture checks remain unchanged.
- The simulator-derived airfield map currently contains runway geometry and parking terminals, not taxiway or elevation geometry.

- Live capture charter route edits use the existing native group's Mission task
  from its current position and retain the final Land task. Publish revision,
  estimated waypoint progress and live position together; refuse stale edits.
  Game terrain samples are not verified obstacle clearance. Await live testing.

- Player game fire-support units use dedicated single-unit groups to avoid
  replacing unrelated units' native tasks. Commander reports assigned game
  points, not verified firing results; native ammunition and task execution
  remain DCS-controlled. Live validation still required.

- **06a60 opening fleet:** opening aircraft IDs are ledger identities, not purchase timestamps. They may be present at campaign second zero; use an explicit opening flag and zero cost. A paid ground replacement should get a distinct slot rather than clearing a historical loss token, otherwise rehost can resurrect previously destroyed units.

- **06a61 native game garrisons:** multi-component DCS defence recipes must be in the same native site group, and the host and runtime must share the exact slot order for loss/replacement accounting. Keep checkpoint entitlement separate from live native presence in Commander. Expanded streaming distances need bounded group counts and a route for a nearby site to obtain capacity.

- **06a62 ground progression:** keep equal slot counts for old/new DCS recipe packages and modernise complete packages at one deterministic campaign-time threshold. Paid appended replacement slots inherit their source's cohort, not a separate technology roll. Update only unloaded native groups; show a target rather than falsely claiming live models have changed.

- **06a63 dispatch:** reconcile mutable game jobs before scoring a paid queue.
  Native capacity and active assignment coverage are different counts; returned
  aircraft still occupy native capacity until recovery. Prevent concurrent
  duplicate jobs across transport modes and deduplicate overlapping survey IDs.

- **06a64 varied sites:** derive the per-site opening roster once for host
  loss/replacement counts and generated native Lua. Sensor persistence applies
  to the whole native group and has a potentially substantial simulation cost;
  native DCS detection and interception remain simulator-controlled.

- **06a65 concurrent jobs:** removing mission-side simultaneous workload caps
  also requires removing the host's two-request decoder limit. Keep one native
  registration per airfield and retain unique airframe/objective ownership.
  AWACS is a separate paid inventory role; its native contact results must
  not be inferred from the existence of the AWACS task.

### 06a66 — native formations
A DCS group has one controller. Apply group task changes once and keep the
individual purchased identities separate. Do not remove a group until every
surviving member is independently verified on the ground. Native testing is
still required for this new paired departure path.

### 06a67 — virtual supply points
Supply points do not need DCS warehouse ammunition entries or cargo aircraft.
An immediate mission receipt followed by the existing checkpoint credits the
HQ ledger and republishes the construction budget, without a freight flight.

### 06a68 — dynamic streaming and loadout denial
A vehicle being radar-equipped is not sufficient reason to activate its
whole site at arbitrary distance. Choose game streaming tiers by live roster
slots, keeping dedicated sensors separate from the outer and local groups.
Use current mission observations for multiplayer spectator enforcement;
the host's confirmed weapon counter prevents charging the same approved
loadout when the next budget arrives.

### 06a69 — live map editing
Polling should update the game data without replacing active controls or
the SVG holding a pointer capture. Keep marker refresh separate from the
editor and defer a full redraw until editing is finished. Use delegated
marker events so newly refreshed units remain selectable.

- Aircraft progression: pass active campaign seconds into procurement, manifest and paid loadout authorization; otherwise each subsystem sees the opening policy. Sparse game presets must reuse existing store identifiers, and the host must debit precisely the granted basket. Full preset does not imply filling every native pylon.

- Dedicated hosting: select an isolated `-w` Saved Games profile before constructing Reader, DebugBridge and autosave. The prepared MIZ path must be written to that profile's `serverSettings.lua` before DCS starts. Game and Commander credentials are separate and LAN-only access remains opt-in for the original client launcher. No MissionScripting.lua change is needed by the current hook-based bridge.

- Site air-defence expansion: a new individual Commander purchase must join the native site group, not simply share a supply-site ID. When recreating an unchanged group, verify native membership and ammo/health first, preflight new coordinates before destruction, keep record IDs, and verify replacement/rollback. Never claim a separate group satisfies a native group checklist. When existing equipment has been used or damaged, preserve it and consolidate the added batch at rehost instead of giving free live repair or ammunition.

- Player weapon returns: tie refunds to confirmed fleet release, not roster disappearance or a single multicrew exit. Store the paid unit prices per store type, remove consumed counts, capture final native ammunition before retirement, and acknowledge charge/refund cumulative totals together at checkpoints. Lost or unverified replacement stores are not refundable; cancellation of unpaid debt is not a new cash credit.

### Dynamic loading
Do not tie garrison streaming to successful player aircraft ownership/reconciliation or unrelated parking operations. Cosmetic layouts must not veto defenders; failed individual placements should not abort the whole group. Preserve uncreated slot identities and distinguish native observed units from saved roster counts. Verify in live DCS.

- Deploy zone markers: F10 Blue markers define geometry only; use the authenticated Commander order to spend supplies. Validate numbered polygon corners and revision in the mission before any placement, then use the same native airbase boundary as the map. Keep quantity additions separate from existing units and preserve native group recovery/merge rules. Zone drawings are session-local.

- Zone group identity is independent of sequential purchase batches: save site and zone number on every zone unit and reconstruct surviving members together. Never use base-wide SAM merging for zone members; verify and safely replace just the selected native group. If existing damage/ammo/movement prevents safe replacement, reject without spending supplies or creating an unrelated group.

- DCS group rebuilds: native destroy/addGroup/lookup may settle on different scheduler ticks. For deploy zones, retain existing records and skip missing-unit loss observations until verified replacement or rollback; do not charge new purchases before verified membership. Avoid immediate reuse of map markup IDs after removal. Build marker polygon from the outer hull so the order of new corners cannot cause crossed edges.
