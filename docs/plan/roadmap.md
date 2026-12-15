# Delivery sequence and release gates

[Plan index](README.md) · [Cases by ID](tests.md) · [Live run cards](live.md)

This is an implementation order, not a calendar. Suffixes and phases after 02 are working names. The next step is chosen from measured results. The parallel design work below never requires putting multiple untested mechanisms into a live build.

Owner gameplay decisions [D08–D67](decisions.md) supersede generated-job proposals. Reuse suitable existing modules, including the legacy territory-income accumulator, but preserve the stable live controls.

## External engine proposal — pre-integration work

See [consolidated technical proposal](external-campaign-engine.md). Begin
with read-only validated checkpoint fixtures, then benchmark a standalone
C++ candidate and terrain cache separately. No migration of live authority
before native validation; the existing release gates remain mandatory.

## Track A · earn a reliable multiplayer baseline

| Candidate | Change and files likely to move | Proof needed before relying on it | If it fails |
|---|---|---|---|
| 01a control | Preserve the cleaned observer MIZ, hash and startup mapping | BASE, BUILD and CRASH on matching DCS settings | Compare with a minimal editor mission on the same installation |
| 02 current | One cold Blue client and a short-lived roster read in rebuild/session.lua | SLOT, especially 11 → 10 → 11 → 10 → 11, with and without switching focus | Separate slot definition from roster code in a control copy |
| 02a if needed | Same playable slot with observer adapter only | Compare the exact seat cycle against 02 | If both fail, inspect native placement and mission settings first |
| 02b | Record primitive session observations, including missing and conflicting data. No new display entities. | Reproduce a missing sample, rapid rejoin and second pilot takeover | Return to 02 while retaining a minimal diagnostic trace |
| 02c | Separate confirmed parking, airborne disconnect recovery and confirmed loss | LIFE and CREW on the original seat. Confirm a disappearance cannot grant a new aircraft. | Reconcile unresolved aircraft; test AI return or one-time HQ recovery without duplicating a serial |
| 03a | One inert display on a separate compatible stand. No timer-based replacement. | RAMP with no player and then with the original player slot | Remove only the display and repeat |
| 03b | Bind one display to one serial and perform a verified handoff | Demonstrate one representation through checkout, failed entry, return and destruction | Keep the inert control. Never hide a duplicate with the UI. |
| 03c | Add hot-start support with shared serial ownership, a second compatible slot, then another module in separate builds | Exercise contention, multicrew where supported, stand capacity and late joining | Exclude only the unproven module or stand |
| 03d · stock-only dynamic slot swap | Reserve a stand and two serials; unload an empty representation, check clearance, spawn selected airframe and check again. Keep reserved delivery stands free. | Test incompatible stands, occupied aircraft, simultaneous entry, collision rejection and rollback. | Retain stock safely and block unsafe entry. |
| 03e optional experiment | Compare a native parked group only if the inert approach cannot meet a required behaviour | Same site, timing, pilot activity and roster as the static control | Retain the safer proven option. No reason to ship both mechanisms. |

Technical uncertainty to resolve early: can a mission-only approach prevent unsupported slot entry before the player appears? Compare fixed client templates, a limited set of active slots and a narrowly scoped host integration only if essential. If pre-entry control is unavailable, label the gap. Never debit stock merely because the role screen offered a slot. Keep a direct-run diagnostic MIZ even if later campaign features need a companion.

## Track B · turn a session into a campaign

| Phase | Smallest useful increment | Acceptance and dependencies |
|---|---|---|
| 04a · state format | Pure Lua state export and import with generated fixtures. Include stable IDs, accepted requests, active time and pending transitions. | SAVE, TIME. Round trip without DCS. Reject a newer schema safely. |
| 04b · host storage | Compare supported ways to persist to a local campaign folder. Prove one small write and read with independent validation. | Failure to write is visible. No blanket install edits. Packaged observer and session tests remain independent. |
| 04c · recovery | Autosave every 60 advancing simulation seconds; rotating verified snapshots, durable receipts, interrupted writes and replay. | Stop and restart DCS, then repeat with a damaged disposable latest file. Previous snapshot plus journal restores valid ownership. |
| 04d · physical resume | Rebuild one parked serial at its actual base. Then add a different base and an interrupted ferry. | No duplication across repeated loads. Persist world time, date, season and weather; no offline repair, income, delivery or world advancement. Explicit fallback for ambiguous states. |
| 04e · setup | Fixed scenario, module and field validation, one HQ and automatic fresh campaign creation only if no existing save; no setup screen. | PLAY and SETUP. Existing saves remain isolated. An invalid opening preset fails before any write. |

Build persistence before financial actions. A read-only mock dashboard can be designed earlier using fixtures. It cannot certify a live order.

## Track C · one complete playable loop

| Phase | Change | Demonstration |
|---|---|---|
| 05a · projection | Host reads a revisioned snapshot, age, current session and stale status. | Hide private administrative data; provide current player information and a simple square-cornered tabbed interface with a zoomable clickable site map; no terrain basemap or statistics dashboard. Never feed this player projection into Red decision-making. Close and reopen the page. |
| 05b · host actions | Authorised local host, individual receipts, server-side validation and permissions. | Two tabs submit against the last available funds. Exactly one commitment survives a restart. |
| 05c · viewers | Friends can read the approved view. Separate viewer access from the local authority. | Deny all changes from a viewer including direct requests. Do not require public hosting. |
| 05d · stock | Link one real base and one supported inventory item to native service. Add more items only after reconciliation. | CREW and STOCK show actual consumption and a physical receipt, with no free ammunition replenishment on re-entry; parked aircraft damage need not persist. |
| 05e · imports | One protected invisible cargo supplier, verified physical landing at HQ, unload and departure. Add other approved cargo types and enforce three external supplier flights per side. | ORDER and SHIP, including a restart before and after each handoff. |
| 05g · aircraft deliveries | One purchased aircraft flies to receiving base; verify arrival and park or safely despawn into stock when full. Then test manual relocation of owned aircraft. | No double credit, no airframe in two places; stock-only aircraft remain owned. |
| 05h · earnings | Common recurring income per controlled site (including HQ) every 600 simulation seconds, oil bonus and factory weapon discount (no production); no generated jobs or kill rewards. | Verify different site types, capture and loss during a payout period, pause and restart. No duplicated or offline income. |
| 05h · bankruptcy | Confirmed cash balance reaches zero: terminal defeat. No loans, grants or automatic rescue. | ECON: exact-zero debit, rejected orders, save/rehost, no further income or spending after defeat. |

**First playable milestone.** Run PLAY-01 through PLAY-05, TIME, SAVE and LONG-01 on the same candidate. A solo host and a small group must both be able to leave and return to a meaningful campaign. Publish any limits on which aircraft and airports are supported.

## Track D · make the world larger without increasing work every frame

| Phase | Separate increments | Exit evidence |
|---|---|---|
| 06a · site catalogue | Inventory all sites, stable keys, terrain checks, HQ and storage links. Classify airbases, factories, SAM sites, outposts and oil fields. Introduce one region, then all regions as data. | MAP. A full catalogue does not create a unit per record. |
| 06b · cargo | One owned crate, one physical carrier, readily available CTLD integration, native cargo interoperability and loss. | CARGO. The same item cannot be visible in both systems as available. |
| 06c · recovery | Verified access to finite captured equipment, local immediate use, optional transport; no sale/export. | RAID. A second crew cannot claim goods already in transit. |
| 06d · group ownership | Deploy from owned stock, retain stationary groups controllable through Combined Arms, maintain member IDs and survivors. | GROUND. Restart through interrupted movement. |
| 06e · control | One contestable site: friendly ground presence and no enemies; verify surviving airbase and SAM equipment transfer and immediate use. | MAP. A flight through a zone alone has no ownership effect; no stock duplication. |
| 06f · redistribution | Host selects cargo, endpoints and ground/air mode; automatic suitable aircraft selection and always-available temporary free trucks; internal carriers vulnerable. One-off transfers only; test interruption. | MOVE. No unsourced stock or passive transport revenue. |
| 06g · HQ | Host-initiated voluntary relocation; preview and execute a move with pending deliveries, separate aircraft ferries and a partial failure. | HQ. One active HQ across all intermediate revisions; move HQ to the nearest owned field if any remain, and verified last-airbase loss ends the campaign. |
| 06h · world activity | Reintroduce audited opposition components individually. Add bounded in-game AI activity, finite supply, Red-only fog of war and memory, regional patrols, abstract ground reinforcement and linearly increasing aggression and faster reactions with Blue progress. Stream enemy ground units and parked aircraft by type-dependent distance. Blue map has full visibility, excluding enemy inventory data. Friendly ground streaming only far from both players and enemies. No player mission generator. | WAR. No prohibited friendly AI roles, Red knowledge leaks or limitless local replacements. |
| 06i · endurance | Repeated evenings, updates, shutdowns, restores, content changes, load and balance reviews. | LONG and PERF on matched inputs. Keep first-playable scenarios passing. |

## Track E · initiative-driven enemy AI

Follow the staged implementation and acceptance criteria in [Enemy AI and shared flight planning](enemy-ai-design.md). Establish reliable native flight lifecycle before dynamic assignments, forecast-driven loadout allocation, continuous rotation, reconnaissance/AWACS, long-range game installations and mission-specific profiles. Preserve existing release gates. Owner decisions D131–D136 supersede conflicting earlier reactive patrol proposals; numeric targets remain provisional.

## How to choose work after a failure

1. If a clean control also fails, keep the suspect feature off and reproduce on the same environment. Record version, hooks and timing before changing anything.
2. If only the new candidate fails, build one narrower control. Preserve the failure evidence before restarting. Revert that slice for users while investigating.
3. If the code works but the feature is awkward, capture the exact user action that failed and propose one observable experience change. Avoid changing balance during a stability comparison.
4. If a required native capability is missing, write down what was tried, the least intrusive fallback, the compromise and the specific decision needed from the host.
5. A phase can continue in isolated fixtures while live proof is pending. Never represent a mock outcome as a supported multiplayer feature.

## Explicitly deferred

Always-on hosting, offline war simulation, a second theatre, shared command rights, commercial trading, automatic player-side combat aviation, independent maintenance screens, personal progression locks and public hosting are outside this plan. Revisit only on a new owner decision. Do not design a general-purpose framework before a second working example needs it.
