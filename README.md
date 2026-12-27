# DCS-Stasi

Private development repository for DCS Antistasi on Caucasus and Syria. No build here is certified stable in live multiplayer.

[Lessons learned](LEARNED.md) · [Crash investigation](docs/investigation.md) · [Rebuild plan](docs/architecture.md) · [Run history](records/runs.csv) · [Original design](docs/DCS_Antistasi_Master_Development_Plan.txt)

## Campaign development plan

Start with the [master roadmap](docs/plan/README.md), [agreed direction and open questions](docs/plan/decisions.md), [live test cards](docs/plan/live.md) or [regression catalogue](docs/plan/tests.md). The host runs local multiplayer and shuts down between sessions. Current builds are diagnostics. Zero cash leaves the campaign running. The host can adjust either balance from Debug. Viewer access is planned.

## Current development priority

Gameplay first; defer further performance work until the ordinary campaign can
be played end to end. The current generated mission is the playable development
build, not a separate testing mode. Verify startup and slot access, purchases and
delivery, weapon rearm, ground deployment and capture, income and enemy response,
and save/rehost in that order. Fix failures in these systems before expanding
the engine or optimising further. No native DCS verification is claimed for
offline fixtures.

## Current test · Foundation 06a104

Start a fresh campaign on either map. Earlier saves stay separate.
In Debug → Aircraft stock, add two F-16C Block 50 aircraft while a delivery is pending. The mission credits the fleet immediately and requests a checkpoint. DCS warehouse updates still wait for player and slot checks. An applied acknowledgement confirms the campaign credit. Do not resend a queued request or overwrite request.txt.

### Foundation 06a103

Start a fresh campaign on Caucasus or Syria. Older saves remain separate.
Order one F-16C Viper Block 50 and check that the ferry disappears at HQ and available inventory increases by one. If DCS misses touchdown, the tracker also recognises an airborne delivery found on the HQ runway or at a parking stand. It remembers the landing while busy and retries removal before crediting the aircraft. Check Orders and the mission log for the handoff.

### Foundation 06a102

Start a fresh campaign using the updated host. Keep the host running and open Commander → Enemy. Timed saves do not replay the opener.

- The bomber checks departure availability before requesting a paid loadout. The opening orders and aircraft registration share time with garrison streaming.
- The launcher waits for a verified Red group and its controller. Only an explicit refusal triggers another attempt, up to three attempts total. Accepted orders stay single.
- Commander displays the release count and first shot time for each opening order. An unconfirmed order can still receive a late DCS shot event. No damage or weapon release is scripted.
- QRF dispatch ignores stale reports after the last tracked aircraft moves to a new site.
- Offline tests cover both maps with simulated DCS groups, aircraft, controllers and events. Live DCS verification is pending. If a release does not appear, check the Enemy panel and the Red opening entries in dcs.log.

### Foundation 06a101

Start a fresh campaign from the updated host. Previous releases keep their own saves.

- Blue begins with $500,000, two A-10C II Tank Killers and two A-10As. The original A-10C remains purchasable. Red still starts with $250,000. Income rates are unchanged.
- Weapon purchases count only newly loaded stores. A shortfall triggers a six-second recheck. The server checks current stores and available funds before moving a pilot to spectators. An exact balance is sufficient. Ambiguous pilot names skip enforcement.
- The receipt displays available funds after commitments. Both maps passed offline mission and hook simulations. Live multiplayer verification remains pending.

### Foundation 06a100

Stop the previous host, update Stasi and start a fresh campaign. Older saves remain on disk. Use the new mission prepared by the host.

- Both coalitions receive $5,000 per productive site and $10,000 per oil site every ten campaign minutes. Every site pays in full. On a new Caucasus campaign Blue starts at $5,000 and Red at $320,000 per payment.
- Nearby alerts share one QRF group. Four response aircraft can be committed across the map, including reservations and returning flights. Two patrol groups can cover separate areas. Reports expire for dispatch after five minutes. Old alerts, reported defences and nearby losses can recall flights.
- A fresh start gives Red one scenario launcher and requests one paid cruise missile bomber mission against the published starting HQ. Commander shows the opening orders in Enemy. Only a matching DCS missile shot event changes the status to fired. Timed saves skip the opening orders on rehost.
- The Caucasus arrival reload test uses Batumi runway choices 31 and 13. The prepared missions and simulated controllers passed offline checks. Verify actual aircraft departures and weapon releases in DCS.

### Foundation 06a99

Caucasus startup now checks Batumi against the airport ID used by its Blue warehouse (22). Syria retains Rayak (32). Stage 3 reports whether the mission is waiting for the Blue HQ, ammunition preparation or the weapons budget. The host retries a missing budget file on a current-session budget report.

Stop the old host and update Stasi. Start a fresh campaign and host the newly prepared 06a99 mission. Older saves remain on disk. The generated Lua startup check passed with simulated airfields and warehouse readback on both maps. Live DCS verification is pending.

### Foundation 06a98

Start **Stasi.exe** and choose **Switch to Caucasus** on the idle dashboard, or run **Start Stasi Caucasus.cmd** with the app closed. The Windows launcher remembers the selected map. Switching restarts the app before loading a new site catalogue. Choose a new campaign or a save for that theatre, then host locally or on the dedicated server. Use the mission prepared by the host.

- Caucasus starts at Batumi with 21 airfields and 48 fictional sites. Two nearby neutral sites give the first capture teams a choice. The campaign includes the strategic map, airfield stock, territorial front lines, ground construction and the existing Red commander. Airfield reference points and IDs come from pydcs 1.0.0. No pydcs installation is needed to play.
- Deliveries start over the Black Sea with space to join the approach. Batumi defaults to 13 with 31 and automatic selection available. DCS decides the actual landing direction.
- Syria keeps Rayak and its existing campaign layout. Each theatre has separate saves and generated mission names. This release starts fresh and keeps earlier saves on disk.
- The Windows shell now uses C++20. The campaign library handles capture and restoration records, defender losses, weapons receipts, repair bills and rescue bonuses. The Python host and DCS Lua scripts remain required.

Offline verification includes both generated missions, mocked landings and browser controls. Live testing is still needed on Windows, especially Batumi dynamic slots, actual scenery clearance, deliveries, airbase transfers and save/rehost on a second machine. To rebuild Caucasus from the matching Syria template run `python tools/package_caucasus.py`. Run `python tests/theatre06a98.py` for both theatre checks.

### Foundation 06a97

Start a fresh campaign. Previous saves remain on disk. Use the app update control and restart before hosting.

- The Windows x64 library now binds and listens for desktop and Commander connections. The desktop stays on loopback. Optional LAN Commander uses a single private IPv4 address and still requires the temporary password.
- C++ checks the client address, Host, command origin, permitted POST routes and request size. Python accepts connections, parses HTTP, compares credentials, reads complete messages and dispatches campaign actions. Desktop and Commander reject ambiguous headers and incomplete requests.
- C++ checks the saved fleet format and counts available aircraft for Commander. The host checks every model against the catalogue, including unavailable aircraft.

Run `python tests/http06a97.py` to exercise both implementations. Offline tests simulate LAN peers. Verify Windows startup, Commander access from a second PC and campaign save/reload in DCS.

### Foundation 06a96

Start a fresh campaign. Earlier saves remain on disk. The app checks the packaged x64 library at startup, so the campaign picker can use C++ before hosting. The local and dedicated host logs identify the active implementation.

- Hosting uses Windows process enumeration, launches DCS and tracks the child process in C++. The host waits for 30 seconds of confirmed absence before closing. The dedicated server configuration and its backup use verified temporary writes.
- Saves use C++ log filtering, chunk assembly, checksum verification, bounded reads and flushed, verified writes. The host still checks SHA-256, validates the campaign schema, atomically replaces the destination and reopens the saved checkpoint before confirming a save.
- Commander uses C++ for heartbeat and aircraft stock parsing, capture journeys, terrain rows, deployment geometry, runway and parking layouts. Python still serves HTTP, manages access and coordinates campaign actions. The browser draws the interface and Lua runs the mission in DCS.

The launcher can fall back to Python. Set `STASI_PYTHON_ONLY=1` to test this path. Run `python tests/host06a96.py` to compare both implementations. The Windows process calls are simulated in this test. Verify local hosting, dedicated startup, saving and shutdown in live DCS.

### Foundation 06a95

Start a fresh campaign. Existing saves remain on disk. Both hosting modes use the Windows x64 campaign library for territory income, factory discounts, Red expansion scoring, aircraft base allocation and operation history. Strategic planning and dispatch use the same scoring function. The launcher logs **Campaign economy: in-process C++** when the library passes its checks. Python remains the fallback. The standalone worker stays out of the release.

Run `python tests/native06a95.py --bench` from the checkout for decision comparisons and local timings. Python still hosts Commander, validates saves and coordinates DCS. Lua continues to execute mission actions.

### Foundation 06a94

Safe Web blocked a previous ZIP download and identified StasiWorker.exe. The detection is unresolved. Leave any flagged files quarantined. This version removes that executable from the checkout and release packaging. Local and dedicated hosts perform income and site policy calculations directly in Python. They no longer search for, build or launch the standalone economy worker. The separate campaign DLL is unchanged. Start a fresh campaign. Previous saves stay on disk.

### Foundation 06a93

Start a fresh campaign. Red ground units inside Red-owned sites now share free Ural-375 ammunition trucks within the same 200 m planning radius as Blue. The mission checks actual ground positions, including existing trucks and newly arrived units. Support is added in small batches when the mission can safely spawn units. Blocked terrain is logged and retried. DCS controls actual rearming.

Extra service groups cannot hold or capture territory. They retire when defenders unload or ownership changes. A verified truck loss delays replacement in that area for five simulation minutes while the site stays deployed. These extra trucks and their timers are rebuilt on deployment or reload. Paid garrison casualties and aircraft ammunition remain separate.

### Foundation 06a92

Start a fresh campaign. Deploying or expanding a friendly ground zone checks every live member against M818 trucks in that zone. The planner uses the catalogue's 200 m coverage radius and adds free trucks in the same group. Free trucks use construction slots but do not count towards the 24 requested items. Unsafe or incomplete layouts are rejected before replacing the group. Markers alone spawn nothing. Static FARP foundations keep their separate service package.

Coverage is checked at deployment time. Combat losses and subsequent movement can leave gaps. Order a free replacement or expand the zone to recalculate coverage. Actual rearming is handled by DCS.

### Foundation 06a91

Start a fresh campaign. Previous saves are retained. Purchased fixed-wing aircraft arrive separately and are removed on confirmed touchdown at the receiving base. The fleet credits each aircraft once its removal is confirmed. Cargo and helicopter deliveries retain their existing procedures. The weapons balance appears for five seconds on slot entry and after a new charge.

From the Host dashboard, use **Save & shut down DCS** while the mission is ready and unpaused. Stasi waits for the save confirmation before requesting DCS exit. Once idle, choose **Exit Stasi** to close the app.

For the first installation, close Stasi and run `git pull --ff-only origin main` from your main checkout. Future updates use **Check for updates** and **Pull & restart** while idle. This requires Git for Windows, a clean main branch and existing GitHub access to the private repository. ZIP downloads cannot update in place.

### Foundation 06a90

Red starts at full readiness. Its opening inventory includes advanced fighter pairs, Su-25Ts, Tu-160s, an A-50, UAVs and transports. Modern garrisons are available immediately. The first paid ground operation is eligible on the first advancing checkpoint, then another every five campaign minutes subject to funds and suitable objectives. Rayak remains Blue HQ and can be attacked. There is no scripted first strike or guaranteed launch.

The host weighs reports, past failures and support distances when choosing objectives and spending funds. The mission shares fresh reports, current priorities and operation needs across patrols, escorts, reconnaissance, suppression, strike and delivery decisions. A route can change when a reported exclusion blocks it. A nearby survey point can replace a blocked site centre. Only actual sensor contacts supply targets.

Use **Map → Red AI** with fog of war off to inspect priority reasons, forecasts, operation stages and flight waypoints. A queued assignment still needs a paid loadout when applicable, an available aircraft and a valid departure. This build starts a fresh campaign. Earlier saves stay on disk.

### Foundation 06a89

Open **Stasi.exe** from the full checkout with 64-bit Python on Windows. Local and dedicated hosting both use the included Windows x64 campaign DLL. Check the host log for **C++ campaign library enabled**. The app still needs Python for hosting, saves and the DCS connection. DCS runs its own Lua mission. This release starts a fresh campaign and leaves existing saves on disk.

The C++ library indexes DCS reports, decodes unit and route data, shades the terrain map, finds nearby sites, scores reconnaissance targets and forecasts repeated campaign events. Commander still enforces admission and fog of war. Save files and command receipts stay under the existing host's control.

The host checks bundled binaries against the source and binary digests in `rebuild/native/campaign.json`. If the library is missing or out of date, the launcher can build a local copy with a C++20 compiler. Python handles the work when the native code is unavailable. Set `STASI_PYTHON_ONLY=1` to disable the new library for comparisons.

Developers can regenerate both Windows binaries with `python tools/package_campaign.py` using ziglang 0.13.0. Run `python tests/native06a89.py` for parity checks. Set `STASI_BENCH=1` to time the synthetic workloads.

### Foundation 06a88

The desktop dashboard and Commander share a fixed sidebar. In the browser, the sidebar stays in place as you switch sections. Open **Map → Stock & orders** to buy at HQ, check orders, review supplies or inspect the warehouse. Close the panel to return to the map. This release starts a fresh campaign and leaves previous saves on disk.

### Foundation 06a87

[Desktop dashboard, save selection and local or dedicated hosting](docs/native06a87.md)

Open **Stasi.exe** in the full checkout. Choose a campaign, then host locally or start the dedicated server. The strategic map and Commander controls stay inside the app. Dedicated mode can also open a browser and share Commander on your trusted LAN. This release uses a fresh save folder.

### Foundation 06a86

[Windows app, laptop hosting, map orders and Red AI overlay](docs/native06a86.md)

On the Windows laptop, open **Stasi.exe** from the full project folder. Keep LAN players enabled and select **Share Commander on my trusted LAN** to use the map from another PC. The dedicated host still requires Python 3.9+ and DCS World Server with Syria. This release starts a new campaign and preserves older save folders.

### Foundation 06a85

[Terrain-aware flight routes, diversions and alternate recovery](docs/native06a85.md)

Run `Start Stasi.cmd` and host the Syria mission shown in Commander. This build starts a fresh campaign and preserves earlier save folders.

### Foundation 06a84

[Red escorts, radar suppression and ground team recovery](docs/native06a84.md)

Run `Start Stasi.cmd` and host the Syria mission shown in Commander. This build starts a fresh campaign and retains earlier save folders.

### Foundation 06a83

[Persistent Red commander, shared objectives and campaign memory](docs/native06a83.md)

Run `Start Stasi.cmd` and host the Syria mission shown in Commander. This version starts a new campaign. Earlier save folders are preserved. With fog of war off, the Enemy page shows what Red is trying to do and why.

### Foundation 06a82

[Rescue, automatic FARP resupply, damage and Red recovery](docs/native06a82.md)

Run `Start Stasi.cmd` and host the generated Syria mission shown in Commander. This build starts a fresh campaign. Previous saves remain in their release folders.

### Foundation 06a81

[Campaign economy, production, capture and optional objectives](docs/native06a81.md)

Run `Start Stasi.cmd` after updating. Use the generated Syria mission shown in Commander. This release starts a fresh campaign and keeps earlier saves in their original release folders.

### Foundation 06a80

Commander keeps recent ground command results for each mission. Edits to different zones take turns syncing. A failed replacement marker leaves the previous layout in place. A single empty ammunition report no longer resets paid weapon counts.

For live testing, edit two zones while another Commander tab is open. Confirm both outlines appear in DCS, then expand an existing group and verify its equipment after rehosting. Check the treasury before loading, rearming and releasing an aircraft. This release starts a fresh campaign and retains previous saves.

### Previous tests

[Uninterrupted Commander zone placement and direct corner dragging](docs/native06a79.md).
[Persistent deploy-zone native groups](docs/native06a76.md).
[F10 deploy zones and quantity-based construction](docs/native06a75.md).
[Native site streaming fixes](docs/native06a74.md).
[Unused player weapon refunds on aircraft return](docs/native06a73.md).
[Live site air-defence expansion](docs/native06a72.md).
[Dedicated laptop host and LAN Commander](docs/native06a71.md).
[Timed aircraft replacement and loadout sizes](docs/native06a70.md).
[Stable Commander map placement](docs/native06a69.md).
[Varied Red site game difficulty and persistent sensor groups](docs/native06a64.md).
[Red game dispatch and patrol scheduling](docs/native06a63.md).
[Timed Red ground equipment progression](docs/native06a62.md).
[Native layered Red garrisons](docs/native06a61.md).
[Full-strength opening and paid replacements](docs/native06a60.md).
[Location-first Commander map inspector](docs/native06a59.md).
[Ballistic missile game catalogue revision](docs/native06a58.md).
[Player-owned game fire support](docs/native06a57.md).
[Live helicopter game charter route editing](docs/native06a56.md).
[Neutral-site game capture charters and airfield detail](docs/native06a55.md).
[Commander equipment dragging and saved layout relocation](docs/native06a54.md).
[Site air defence groups and Commander game preset checks](docs/native06a53.md).
[Ground-first Red game departures and paid aircraft loadouts](docs/native06a52.md).
[Map-first command and individually placed equipment](docs/native06a51.md).
[AI aircraft weapon billing and game route revisions](docs/native06a50.md).
[Unlimited ammunition and player loadout billing](docs/native06a49.md).
[Diversion-first native game aircraft routing](docs/native06a48.md).
[Native game air-defence interruption and return](docs/native06a47.md).
[Verified game operation milestones and outcome-based retries](docs/native06a46.md).
[Paid aircraft queue and regional game allocation](docs/native06a45.md).
[Paid mobile ground operations and campaign posture](docs/native06a44.md).

[Persistent game contacts and shared objective selection](docs/native06a43.md).

[Native airbase footprints and neutral zone colours](docs/native06a42.md).

[Current visible ranged drone contacts and intelligence diagnostics](docs/native06a41.md).

[Local sector alerts and larger paid game fighter responses](docs/native06a40.md).

[Role- and urgency-aware native game flight waypoints](docs/native06a39.md).

[Varied site garrisons and scenery](docs/native06a38.md).

[Coordinated campaign operations and outcome-aware retries](docs/native06a37.md).

[Persistent intelligence, sustained regional pressure and fighter commitment](docs/native06a36.md).

[AI response, recon fusion and exceptional reserve spending](docs/native06a35.md).

Commander → Intelligence now exposes live native Red sensor reports separately from saved campaign observations. Identified surface and patrol contacts with controller-confirmed locations can contribute to campaign reports. Current visible and ranged contacts use a sampled game position; concealed contacts use the reported historical position. Radar-only reports no longer require visual contact. See [sensor API notes and test procedure](docs/native06a34.md).

[Neutral country, unarmed Red sorties and prompt Red departures](docs/native06a31.md) · [Commander Windows request-file lock fix](docs/request-sharing.md)

Close DCS and its updater, then run `Start Stasi.cmd`. Host the file shown under **Next host** in Commander, inside `Saved Games/DCS/Missions/Stasi`. The launcher prepares the mission from the template selected by [the current release](rebuild/release.py) automatically. 06a31 assigns one neutral country to the prepared mission so ambient civilian traffic runs, accepts a clean Red sortie that carries no weapons instead of holding the airframe, and following earlier native registration failures, 06a52 returns Red aircraft to ground-first departures with temporary native stock authorization. 06a imports the 201 Crossfire sites, adds Commander and F10 maps, and persists opening ownership. Finite Red ground garrisons activate near players; verified Blue ground presence can capture cleared or neutral sites. Changed playable source automatically stages a fresh campaign at the next launcher start; restarting the same build resumes normally. Each new release starts a fresh campaign. Older release saves are not loaded or migrated. Unpause and wait for campaign readiness and a current heartbeat before joining. Use the newly displayed path after changing campaigns or rehosting. In Commander → Campaign → Time of day, select Night (22:00) or set a custom time; save the current mission, then rehost the prepared file. The Campaign tab lists all retained individual checkpoints, for the current release, and allows confirmed deletion of individual saves. The latest active and staged checkpoints are protected; automatic retention remains five per campaign. The clock setting is stored separately per local campaign and is not included in exported checkpoints. Playtime, economy and weather are unchanged.

Aircraft purchasing (Market and Debug): searchable aircraft dropdown, quantity 1–8 (limited by available cash in Market), unit/total price and one confirmation. The browser submits each individual airframe in sequence after the exact previous order is acknowledged. Keep Commander open until the batch is acknowledged; inspect Orders if it stops or the connection is lost. No mission update required for this interface change.

[Blue territory capture 06a26](docs/native06a26.md) · [Finite enemy site garrisons 06a25](docs/native06a25.md) · [Paired transport landing tests 06a24](docs/native06a24.md) · [Runway 22 default and free debug Market 06a23](docs/native06a23.md) · [Grouped purchased ferries 06a22](docs/native06a22.md) · [Late braking and 8 NM alignment 06a21](docs/native06a21.md) · [Curved arrival feeders and nearest offshore slots 06a20](docs/native06a20.md) · [Offset approach feeders and late slowdown 06a19](docs/native06a19.md) · [Live runway manifest and automatic approach selection 06a18](docs/native06a18.md) · [Cancel and clear landing diagnostics 06a17](docs/native06a17.md) · [Live arrival module reload 06a16](docs/native06a16.md) · [Live diagnostic runway selection 06a15](docs/native06a15.md) · [ATC and runway-clearance experiments 06a14](docs/native06a14.md) · [Commander parallel landing diagnostics 06a13](docs/native06a13.md) · [Straight-in and landing diagnostics 06a12](docs/native06a12.md) · [Separate slowdown and alignment waypoints 06a11](docs/native06a11.md) · [Observed runway selection 06a10](docs/native06a10.md) · [Experimental direct speed 06a9](docs/native06a9.md) · [Full-speed inbound waypoints 06a8](docs/native06a8.md) · [Civilian arrival liveries and flight identifiers 06a7](docs/native06a7.md) · [Runway preference and concurrent deliveries 06a6](docs/native06a6.md) · [Supplier flight names 06a5](docs/native06a5.md) · [Supplier speed and catalogue 06a4](docs/native06a4.md) · [Terrain-planned arrivals 06a3](docs/native06a3.md) · [Fast supplier arrivals 06a2](docs/native06a2.md) · [Maintenance release 06a1](docs/native06a1.md) · [Territory catalogue](docs/native06a.md) · [Treasury and bankruptcy](docs/native05h.md) · [Aircraft deliveries](docs/native05g.md) · [Hardening](docs/native05f.md) · [System map](docs/system-map.md) · [Three suppliers](docs/native05e.md) · [Guaranteed cargo](docs/native05d.md) · [Parking fallback](docs/native05c.md) · [Rayak parking fix](docs/native05b.md) · [Compact arrivals and stock](docs/native05a.md) · [World restoration and hosting](docs/native04c.md) · [Campaign controls](docs/native04b.md) · [Delivery route and Market](docs/native03h.md) · [Supplier tracking](docs/native03g.md) · [Host bridge](docs/native03f.md)

## Earlier control · Foundation 02

Pull after ending the previous mission. Host releases/DCS_Stasi_Foundation_02.miz directly in multiplayer without Commander. Unpause and join the Blue Rayak Su-25T. Stay parked. Expect 10/11 available. Return to spectators for ten unpaused seconds, then rejoin. Expect 11/11 followed by 10/11. Try Alt+Tab after five minutes. Return to spectators and end normally at ten minutes. Keep dcs.log before restarting. See [02 changes and test details](records/02.txt).

## Previous control · Foundation 01a

Finish any active run before pulling. Open releases/DCS_Stasi_Foundation_01a.miz directly from the checkout in DCS. No launcher or Commander required. The previous 01 remains available for comparison.

Stay in spectators, unpause and check the version in the opening message. Check the offshore location on F10. Run for ten unpaused minutes at normal speed. On the first run keep DCS in focus. For the second and third runs switch out for 20 seconds around minute 3, then return and unpause if necessary. End each mission normally and wait for the menu. Keep the log for each run before starting another. Record any missing startup message, map clutter, pause or abrupt exit. See [01a changes](records/01a.txt).

## Choose a build

| File | Purpose | Current limits |
|---|---|---|
| [Foundation 02](releases/DCS_Stasi_Foundation_02.miz) | Single Rayak client session | In-memory checkout and return only |
| [Foundation 01a](releases/DCS_Stasi_Foundation_01a.miz) | Clean observer control | No placed groups, dynamic slots, purchases or Commander. |
| [Foundation 01](releases/DCS_Stasi_Foundation_01.miz) | New observer baseline. Host the MIZ directly on Syria. Unpause and use F10 Other for foundation status. | No Commander, MIST, airframe spawning, slot enforcement, AI campaign, persistence or purchases. The displayed fleet is an in-memory ledger. |
| [031x source build](releases/DCS_031x_Source_Build.zip) | Full legacy campaign, launcher and Commander with the offline bugfix changes. | Known crash family. Original 031x behaviour is separate from diagnostic branches. No claim that this build fixes the crashes. |
| [0.28b Auto](archive/DCS_Antistasi_Syria_028b_Auto.zip) | Last observed normal mission end. Keep for comparison. | Only 143.551 s observed. Historical hook installer and protocol. No proven purchase or restore in this session. |
| [G/H](archive/DCS_031x_135s_Test.zip) | Frozen 135-second comparison kit with its own Commander. | Unverified, initial ramp placement only, automatic recovery off. |

For the full legacy build, extract to a writable Windows folder. Close DCS and its updater. Run Start Commander.cmd with Python 3.9+ installed. The launcher defaults to D:\DCS World. It temporarily enables mission file access. Host only trusted missions, keep the launcher open, then close DCS fully and check restoration. Host Antistasi_Syria_031x.miz manually. Use disposable sessions and preserve existing saves. Never combine launchers, hooks or save formats from different builds.

## Source and checks

The archive is evidence. Edit src for full campaign maintenance or rebuild for the new implementation. The 38 legacy Lua files concatenate in src/mission/order.txt order and share local scope. The independent foundation uses only the map package and opening fleet and balance settings. No raw user diagnostics are committed.

From the repository root run

```sh
python tools/build.py --parity --test
python tools/session.py
python -B tests/session.py
python -B tests/foundation.py
python -B tests/evidence.py
python tools/compare.py
python tools/check_release.py
```

Packaging requires Python 3.9+ with the standard library. Full offline tests target Linux with liblua5.4.so.0 and Node.js. A working Chromium installation enables an additional browser test. Neither the offline Lua runtime nor simulated DOM covers DCS native calls. Outputs go under dist. Copy to releases only after checking the build. Parity checks all extracted mission members against the imported bugfix, so omit --parity for intentional source changes and review baseline changes separately. Keep tests/parity.json immutable for historical comparisons.

Use the [run procedure](records/README.md) before changing subsystems. The 0.31x bugfix package is unrelated to the diagnostic letter sequence unless explicitly listed. Historical notes under docs/legacy_* describe earlier revisions.

Crossfire and MIST retain their original credits and notices in the supplied packages and source. Keep this repository private pending review of redistribution permissions for bundled material.

