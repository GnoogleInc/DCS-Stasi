# Direction register

[Plan index](README.md) · 13 December 2026

A decision is accepted only when the project owner chooses it. A suggested starting point below is safe to discuss, not consent. Keep the original entry and append a dated successor when changing a rule.

## Accepted this revision

| ID | Owner decision | Consequence | Tests |
|---|---|---|---|
| D01 | Small-group co-op that works solo | One person can run the meaningful loop without bought add-ons beyond the scenario requirements | PLAY-01, PLAY-02, PLAY-03 |
| D02 | Superseded by D69: no loans | Exhausting the faction's cash is defeat | ECON-03, ECON-04 |
| D03 | Continuous war, no fixed ending | Design for both near-collapse and complete territorial dominance | WAR-04, WAR-05, LONG-04 |
| D04 | No progress between sessions. Clarified as local hosting with server shutdown | No empty-server automation. Test stop, restore and zero offline progression | TIME-01 to TIME-10 |
| D05 | Host alone commands, friends read only | Replaces earlier multi-commander proposal. Test two host tabs and a viewer. | WEB-01 to WEB-09 |
| D06 | Use DCS ground crew or park, release and re-enter | Preserve the ordinary pilot flow. No additional campaign repair lock. | CREW-01 to CREW-08 |
| D07 | Pull from Git in Missions, run the MIZ directly, give tests in chat | Keep ready-to-run releases alongside their sources. Preserve the previous control. | BUILD-01 to BUILD-06 |

Q01, Q02 and Q19 are resolved by D04. A session lasts until the host stops it. Changing seats or viewing Commander needs no presence vote.

## Accepted gameplay direction — owner questionnaire, 13 December 2026

These decisions supersede older proposals where they conflict. They describe the intended game, not features verified in Foundation 02/03.

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D08 | Start at one airbase with poor equipment, some weapons and enough money for initial purchases. | One starting HQ, limited fleet and stock. Exact aircraft, counts and balance are not approved yet; diagnostic defaults are not balance commitments. |
| D09 | Losing an aircraft is simply losing that aircraft. | Remove the destroyed serial from usable stock; no additional financial fine or artificial punishment. Do not confuse disconnect with destruction. |
| D10 | Progress as fast as players destroy enemy positions and capture them. | No artificial progression timetable, compulsory unlock pacing or forced session quotas. Capture mechanics still need agreement. |
| D11 | Earn money according to the number and type of captured locations. | Recurring territory income in simulation time, weighted by site type. Replace the legacy uniform per-site rate; rates, intervals and HQ eligibility are undecided. No automatic kill or contract rewards. |
| D12 | Antistasi-like enemy with memory, fog of war, QRFs responding to recent attacks, patrols and the ability to attack player bases. | Use existing game AI and knowledge systems as import candidates, not omniscient global state. Keep native integration isolated and performance bounded. |
| D13 | Players send aircraft to scout. | Reconnaissance supplies the shared player intelligence picture; observation mechanism, spotting detail and expiry are open. Do not expose the old omniscient enemy map export as normal Commander intelligence. |
| D14 | No generated missions; players decide what they need to do to progress. | Remove contract/job generator, objective offers and mission payouts from the playable scope; logistical order tracking and capture conditions remain. Supersedes Q18 and prior generated-job proposals. |
| D15 | Host controls ground logistics through Commander, principally ordering equipment; previous implementation direction was correct. | Reuse audited existing procurement, depots, suppliers, route management, and CTLD integration. Do not assume fine-grained tactical ground control is required. |

The owner left aircraft/equipment availability rules, logistics detail, total defeat handling and overall comparison to other games undecided. The former emergency loan principle D02 is superseded by D69; total-HQ-loss policy is resolved in D36. Retain D01–D07 except where explicitly superseded above. Q16 is superseded as to income source, with rates still open.

## Accepted territory and procurement direction — round 2, 13 December 2026

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D16 | Opening fleet: 4 Su-25T, 4 A-10A, 2 Apache, 1 C-130. | 11 total. Map Apache and C-130 to the legacy AH-64D_BLK_II and C-130J-30 types provisionally, subject to installed modules. New playable preset only; do not change pinned Foundation 02 defaults or serial bindings. |
| D17 | Capturable locations: airbases, factories, SAM sites, outposts, oil fields. | Use these five site categories in the playable scenario; audit existing Crossfire zones and map data before conversion. |
| D18 | Capture requires no enemy in the zone and friendly ground units in the zone. | Use actual qualifying in-game ground presence and verified enemy absence. No capture from an overflight. Exact eligibility, contest timing and neutral ownership details remain open. |
| D19 | Every owned site pays the same base rate, including the starting airbase; oil fields pay extra, factories can reduce weapon prices, outposts pay base rate. | Refine D11: base income plus type-specific benefits, not arbitrary separate rates for all categories. Rates, payment interval, discount size and stacking rules are undecided. |
| D20 | Captured airbases retain surviving enemy equipment. | Transfer surviving local stock/airframes without duplicating or restoring destroyed equipment. Verify transfer and ownership against native DCS. |
| D21 | Supplier C-130/C-17/IL-78 flights are invisible and invincible, physically land and deliver equipment. Purchased fighters fly in similarly and park, or safely despawn after landing if no stand is available and enter airbase stock. | Supersedes supplier collection as the default procurement path and Q28 as to delivered aircraft. Reuse audited supplier protection/arrival and fleet code. A stock-only aircraft is still owned but cannot occupy a nonexistent stand; exact spawn/access policy is open. Existing owned aircraft relocation remains a player task. No credit until confirmed safe arrival/handoff; no midair stock grants. |
| D22 | All aircraft and weapons are available to buy immediately, using real prices. | No unlock tree or territory gating. Exact pricing basis (real-world acquisition/munition cost versus a scaled game currency), source year and treatment of missing data remain open. Do not present old placeholder prices as real. |
| D23 | Fuel is unlimited. | No fuel purchasing, freight, scarcity or economic consumption simulation; aircraft still have normal native DCS onboard fuel. Weapon and equipment stocks remain finite. |
| D24 | Enemy aircraft and weapons are finite. | Track game inventory and actual consumption/loss. Enemy replacement rules and wider economic model remain undecided. |

Round 2 resolves Q28 for new deliveries and the market availability portion of round 1. It does not resolve the emergency recovery details, starting funds, exact opening weapons, price scale or reconnaissance rules. Do not enable any new native operations solely because a design choice is approved.

## Accepted economy, fleet and logistics direction — round 3, 13 December 2026

These decisions supersede conflicting earlier choices and proposals. They are gameplay requirements; DCS native feasibility is not yet established.

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D25 | Use actual real-world prices first, then decide gameplay balance. | Store sourced reference prices, currency, year and basis separately from any later game multiplier. No guessed prices presented as facts. No final economy balancing yet. |
| D26 | Opening cash should buy ammunition and approximately two medium-quality aircraft. | Set opening budget from the future priced catalogue and a representative ammunition basket. Exact aircraft, basket and dollar amount remain open. |
| D27 | Pay territory income every 10 minutes. | Settle every 600 advancing simulation seconds; preserve partial interval across saves, never advance offline. Supersedes legacy 300-second income. Base rate and oil bonus remain open. |
| D28 | When a player selects a stock-only aircraft via dynamic slots at a full airbase, unload an empty parked aircraft, check space, spawn the selected aircraft, check collisions again. | Replace only an eligible unoccupied parked representation, never its ownership record. Reserve the stand and both serials, validate clearance before and after spawn, and reconcile any failed swap without duplication or loss. Refuse unsafe entry when no compatible eligible stand exists. Exact pre-entry interception, collision detection and rollback depend on native DCS tests. |
| D29 | Show all owned aircraft physically wherever parking permits, leaving spaces for delivery aircraft. | Keep display and stock-only states, with reserved delivery capacity excluded from ordinary swaps. Number and types of reserved stands are undecided. |
| D30 | External equipment orders arrive only at main HQ. | Other owned bases receive stock via internal logistics or capture. No direct external purchase delivery to secondary bases. |
| D31 | Host uses Commander to select an origin, destination, cargo and ground or air transfer; automatic logistics executes it. Air selects an available aircraft at origin; if none is available, use a free truck delivery. | Reserve real eligible cargo and suitable unoccupied transport; do not assign an occupied or incompatible aircraft. Truck fallback is automatic and has no delivery fee (meaning of free truck availability/provisioning still needs clarification). Reuse audited depots, transfer and CTLD code. Internal logistics is distinct from protected supplier imports. |
| D32 | Captured SAM sites retain surviving equipment. | Preserve surviving game assets and transfer their ownership where native support permits; do not regenerate destroyed equipment. |
| D33 | Factories do not manufacture equipment; they reduce weapon prices only. | No passive equipment production from factories. |
| D34 | Enemy can buy replacement aircraft and weapons. | Finite enemy stock plus replenishment through its own purchase mechanism. Exact income, prices and deliveries remain to be decided. |
| D35 | Maximum three simultaneous supplier flights per side. | Independent Blue and Red caps, counting live/pending dispatched supplier flights until verified terminal state; queue excess. Scope is external suppliers, not player flights or general internal transfers. |
| D36 | Losing the last airbase means defeat. | End the playable campaign when no owned airbase remains after verified ownership changes. Do not spawn an emergency HQ or automatically reset. This supersedes prior guaranteed recovery from total HQ loss. D69 adds bankruptcy as an independent defeat condition. |

Open details: baseline income and discounts, actual opening budget and ammunition, exact delivery-stand reservation policy, stock-swap feasibility, HQ loss when other airbases remain, free-truck semantics, internal transport protection, and enemy replacement economy. No change to the pinned Foundation 02 build.

## Accepted opposition and world simulation — round 4, 13 December 2026

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D37 | Sparse enemy ownership, all airbases. | Interpret as Red owns every airbase except the single Blue starting HQ; non-airbase sites have sparse Red ownership, with the rest neutral. Exact distribution is not specified. |
| D38 | Enemy parked aircraft and ground units spawn according to range; reuse the previous version's approach. | Preserve finite dormant records and stream physical representations by unit-dependent distances. Audit legacy streaming and fleet code; separate active and dormant counts, retain losses, and prevent streaming from changing capture eligibility. Thresholds and native safety need testing. |
| D39 | Enemy patrols occur near the player region without being too intrusive. | Bounded regional game patrol activity, not constant map-wide air traffic. Frequency and active limits remain open. |
| D40 | Enemy reacts and acts faster as players capture more territory. | Scale in-game response delays with territorial progress; exact curve and limits are undecided. No implied free equipment or stat increases. |
| D41 | Enemy ground reinforcements are abstract. | Reinforcement changes finite virtual inventory rather than requiring physical convoys. Preserve the distinction between streamed groups and reinforcement accounting. |
| D42 | Players can see everything for simplicity. | Supersedes D13's requirement that reconnaissance unlock visibility: Blue gets full world information, including dormant records labelled as such. Red retains its separate fog of war and memory (D12). Do not require scout missions. Historic report retention remains undecided and is not needed for the current-state map. |
| D43 | Internal friendly aircraft and truck logistics are vulnerable. | Physical internal carriers and their remaining cargo can be lost; external supplier protection is unchanged. |
| D44 | Free delivery trucks are always available, not a stored asset. | Trucks for internal transfers are temporary service vehicles, not deducted from owned inventory and not purchased. Cargo remains finite. Bound concurrent jobs for performance; no automatic duplication or refund on combat loss. |
| D45 | If HQ is captured and other friendly airbases remain, move HQ. | Transfer HQ designation to an eligible surviving airbase; never teleport its old inventory. Selection policy and handling of inbound orders remain open. Last-airbase defeat D36 still applies. |
| D46 | Weather, time of day and seasons persist and advance between playing sessions. | In conjunction with D04, interpret as persisting the world clock/weather state across saves and advancing only while the hosted campaign runs, never simulating offline. Native weather/date restoration limits need verification. |

Round 4 resolves free-truck provisioning, internal carrier vulnerability, player visibility and the need to relocate HQ. Exact ownership density, streaming thresholds, patrol limits, HQ selection and world-clock/weather implementation are open. The current diagnostic mission and old archives remain unchanged.

## Accepted Commander and player experience — round 5, 13 December 2026

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D47 | Commander should be simple, with square corners, nothing fancy. | Flat utilitarian interface, no rounded cards or decorative visual treatments. Reuse the previous Commander layout and useful market/information panels rather than inventing a new dashboard. |
| D48 | Simple zoomable site-location map with clickable sites and options; no underlying map needed. | Schematic site map, ownership and site actions/details. A dedicated Map tab, not the default or entire interface. No requirement for terrain tiles, individual-unit markers or route animation. Full player visibility in D42 remains a game-information rule, not a requirement to display all entities on this map. |
| D49 | CTLD should be readily available to pilots. | Reuse existing CTLD integration; pilots can deploy owned cargo/units directly without Commander approval for each deployment. Financial purchases remain host-only. |
| D50 | Deployed Blue ground units remain stationary and accessible through Combined Arms. | Use supported controllable groups and preserve them across saves. No automatic patrols or movement orders for deployed player ground units unless a later decision changes this; keep internal logistics separate. Combined Arms is optional for other pilots. |
| D51 | Captured equipment is immediately usable. | Surviving captured equipment becomes usable locally upon verified ownership transfer; no compulsory shipment to HQ. Retain finite stock and native compatibility checks. |
| D52 | Host can voluntarily relocate HQ whenever desired. | Commander provides an HQ move action to a valid owned airbase; preserve physical stock locations and active orders, no teleportation. |
| D53 | Internal logistics transfers are one-off only. | Remove recurring routes, scheduled reorders and standing route automation from playable scope. One host order, one finite cargo transfer. |
| D54 | No selling unwanted aircraft, weapons or captured equipment. | Remove export/sale functionality from playable scope; keep equipment or use it. No commercial revenue. |
| D55 | No new campaign setup screen. | Fixed/configured starting scenario, automatically create a new campaign if no valid save exists only when genuinely new; fail safely on corrupt existing saves. No setup wizard. |
| D56 | Autosave every minute. | Save verified state every 60 advancing simulation seconds, with safe recovery from interrupted writes. Owner may supply other missions as implementation references. Storage format and backup retention remain open. |
| D57 | No historical statistics in Commander. | Show current balances, stock, orders, progress and warnings only; retain minimum internal transaction, identity and diagnostic records required for safe persistence and deduplication, not a player-facing statistics dashboard. |

The old recurring transfer, export, setup wizard and historical statistics proposals are superseded. No gameplay implementation or stable mission change is implied by this design update.

## Accepted final practical gameplay decisions — round 6, 13 December 2026

| ID | Owner decision | Implementation consequence |
|---|---|---|
| D58 | Use the previous version's starting airbase. | Interpret as Rayak, verified in Foundation 02's rebuild/rayak.lua and tools/foundation.py. Older master plan lists Ramat David; this interpretation is provisional until the owner corrects it. |
| D59 | Starting enemy territory distributed evenly across the map. | Preserve D37 (all airbases except player HQ, sparse non-airbase ownership); distribute initial non-airbase holdings geographically evenly. Exact density remains a balance parameter. |
| D60 | Hot starts available. | Support hot-start selection as well as cold starts, sharing the same finite fleet and preventing duplicate slot occupancy. Native dynamic-slot implementation must be tested. |
| D61 | On airborne disconnect, AI flies the aircraft back if possible; otherwise recover it to HQ. | Preserve the same serial, reconcile confirmed destruction first, attempt a supported AI handoff and return; if unavailable recover surviving airframe once at HQ. This is an explicit exception to human-only Blue combat aviation and ordinary manual relocation, not autonomous combat. Do not recover a confirmed destroyed airframe or duplicate an active one. |
| D62 | Parked and released aircraft do not retain damage. | After confirmed safe parking and release, the same surviving serial may be serviceable on re-entry; no campaign damage persistence or repair penalty. Finite weapons stock still applies, and destruction is permanent. |
| D63 | If HQ is captured, choose the nearest remaining friendly airbase. | Automatically relocate designation by distance from lost HQ, without moving stock magically. Deterministic tie-break and pending delivery handling require implementation. Last-airbase loss remains defeat. |
| D64 | Friendly units always loaded except ground units far from both enemies and players. | Blue aircraft and other non-ground friendly representations remain active subject to parking rules; Blue ground groups may sleep only when sufficiently distant from both players and hostile units. Preserve Combined Arms control, occupied groups, cargo and capture eligibility; do not unload active transfers. Thresholds need testing. |
| D65 | Linearly scale aggression as more sites are captured. | No live difficulty slider. Use a linear aggression parameter tied to Blue territorial count, bounded by configured endpoints; derive game response timing from that parameter. Exact endpoints remain balance parameters. |
| D66 | Do not display enemy aircraft or weapons inventories in Commander. | Full player map visibility does not expose enemy stock/account internals. |
| D67 | No purchase speed restrictions. | No purchase cooldown or progression gate. Cash, finite physical inventory/capacity, and three concurrent supplier flights per side still apply; queue excess orders. |

D61 supersedes the older Q03 disconnect holding proposal; it does not automatically resolve session shutdown while airborne (Q08). D62 resolves Q05 as to damage. D63 resolves the HQ destination rule. Do not change stable Foundation 02 for these documentation decisions. Remaining tuning parameters should be tested rather than treated as additional owner requirements.

## Opening fleet amendment — 13 December 2026

D68: Add four MiG-21s to the opening fleet (native DCS type `MiG-21Bis`, matching the previous version's catalogue). The playable opening fleet is now 15: four Su-25T, four A-10A, four MiG-21Bis, two Apache and one C-130J. Supersedes D16's total; previous release files and diagnostic defaults remain pinned.

## Questions before fleet work is sealed

| ID | Question | Suggested starting point | Why the choice matters |
|---|---|---|---|
| Q03 | How long should an airborne disconnect remain recoverable? | Hold the serial during a short reconnect window measured only while running. If unresolved, review the last confirmed state. | Avoids both a free return and an automatic penalty for a network fault. |
| Q04 | Can someone else take a parked aircraft immediately after release? | Yes after confirmed release. No personal ownership or silent hold. | Clarifies the difference between re-entry and a guaranteed private reservation. |
| Q05 | What if native DCS cannot preserve damage on slot change? | Prefer the same parked entity where supported. Otherwise explain the limitation and require a verified stock reconciliation. | The quick return rule must not create stock or resurrect a destroyed serial. |
| Q06 | Which modules should the first presets cover? | Keep the Su-25T control. Add one player-owned type at a time, with separate transport and multicrew profiles. | Avoids distributing a mission the group cannot join. |
| Q07 | What happens at a neutral or newly unavailable base? | Record the actual location and mark it inaccessible pending a game recovery event. | Stops teleportation and double availability. |
| Q08 | How should an interrupted flight resume if mid-air reconstruction is unreliable? | Persist last confirmed progress and hold ambiguous cases for host review. | Returning every flight to HQ would bypass risk. |

## Questions before economy and progression

| ID | Question | Suggested starting point | Why it matters |
|---|---|---|---|
| Q13 | Are routine field repairs free of cash charges? | Yes. Keep the native service flow and model only verified inventory changes. | Avoids an accidental new financial menu for pilots. |
| Q14 | What should a shipment lost because of a native pathing fault cost? | Hold for review, then refund documented technical failures once. | Genuine gameplay losses remain consequential. |
| Q15 | Should friends see exact balances and pending commitments? | Show shared readiness and available funds. Keep private audit data on the host. | Determines viewer payloads. |
| Q16 | How much territory income should exist? | Start with verified activities. Compare capped active-time income separately. | Prevents idle farming and runaway wealth. |
| Q17 | Should all controlled fields allow full service? | Use local stock and explicit field capabilities. | Creates a reason to move supplies. |
| Q18 | What should the first short solo activity be? | A time-bounded observation or ferry job with a clear success condition and an alternative for incompatible modules. | Sets an early pacing target. |

## Questions before wider deployment

| ID | Question | Suggested starting point | Why it matters |
|---|---|---|---|
| Q20 | How many simultaneous pilots should the first performance test represent? | Test 1, 2 and 4 separately and record the actual machine. | A performance target without a player count is ambiguous. |
| Q21 | What is the preferred regular session length? | Test useful progress in 30 minutes and stability for two hours. | Gives an early pacing and save target. |
| Q22 | Should friends view the campaign from another machine? | Begin with a local read-only view. Agree access scope before publishing any viewer service. | Viewer access cannot grant host actions or reveal private data. |
| Q23 | Should a full-map takeover allow external opposition to return? | Only through a visible, configured and finite external source. | Continuous play needs credible activity at both extremes. |
| Q24 | How should total HQ loss work? | Host selects one eligible fallback or a constrained supplier recovery path. | Recovery must also work without cash or a playable aircraft. |
| Q25 | How accurate should interrupted session restoration be? | Record exact durable ownership and remaining time. Document any visual approximation. | A light recovery method may be safer than trying to restore every transient object. |
| Q26 | Which long-term statistics should survive? | Faction milestones and receipts first. Personal histories only by agreement. | Limits data retention and keeps rewards cooperative. |
| Q27 | Should the host be allowed to correct disputed losses? | An explicit audited adjustment linked to evidence, never an invisible edit. | Allows support without invalidating the ledger. |
| Q28 | What if a base has fewer stands than owned aircraft? | Refuse an over-capacity opening preset and queue later arrivals safely. | Keeps the fleet physically credible. |

## Recording a future decision

Append the date, question ID, owner answer, rejected alternatives, affected state or save fields, changed test IDs, earliest release and any migration rule. Update linked design pages together. A choice made for a diagnostic build expires with that test unless adopted here.

## Host file access — 13 December 2026

**HOST-IO · Accepted for the project.** The host launcher may temporarily enable mission access to io and lfs when it materially simplifies a feature. Keep os restricted. Leave unrelated DCS settings intact. This permission applies beyond diagnostics. It does not require an installation change on every launch.

**Current baseline.** Foundation 04a continues to use rebuild/campaign04.py, the DCS log and rebuild/StasiDebugHook.lua. Those already support automatic saves without granting mission scripts file access. No save migration or change to existing releases.

**Before adopting direct access.** Compare src/Commander/LaunchCampaign.py and src/Tools/DirectBridge.lua with the current path. The [crash investigation](../investigation.md) records simultaneous changes to the 031x bridge, mission, warehouses, streaming and tracing. It does not isolate the bridge as the cause. Test the same mission with one variable changed. Check startup, slot entry, a delivery, SAVE, TIME, LONG and recovery after interruption.

**Launcher behaviour when used.** Explain that other missions loaded into the same process share the access. Limit use to trusted hosting sessions. Before launch, verify DCS and the updater are closed, preserve the exact original bytes in a verified backup and record the original and temporary digests. Refuse unknown configurations. After DCS exits, restore the original bytes only if the temporary file still matches. Verify restoration. On the next start recover interrupted edits before launching. Preserve unexpected external edits and surface the backup location instead of overwriting them. Test an already customised file, a failed write, launcher interruption and an intervening DCS update.

## Economy amendment — 14 December 2026

D69: No loans, debt, refinancing, bailouts or emergency grants. The faction loses the campaign when its confirmed cash balance reaches zero, even if aircraft and airbases remain. A temporary reservation or a rejected purchase is not a confirmed debit. Record a terminal defeat, preserve the save, stop further purchases and income, and require an explicit new campaign or loading an earlier save. D36 (last airbase lost) remains an independent defeat condition. Supersedes D02 and all proposed loan terms. The precise zero-balance rule is the implementation interpretation of the owner's instruction that running out of money is a loss.


## 14 December 2026 — subsequent discussion

See [economy, logistics and equipment](economy-logistics-equipment.md). Owner specifically requested native DCS warehouses, local F10 deployment with remote CTLD transport, broad ground prefabs and movable assets, early advanced fighter availability with cautious commitment, and native early Scud/later Iskander game events. The generic supply-only model was initially proposed and is now adopted by D73 below. New prices and income limits remain proposals. D33 factory discount-only and D23 unlimited fuel remain in force. Do not mistake a planning entry for an implemented feature.


## Ground equipment and rearming — 14 December 2026

- D70: Allow air defence vehicles/SAM prefabs and ground armour. Exclude ordinary ground transports from the purchasable deployment catalogue. Existing internal logistics carrier policy is separate; do not remove it without a specific decision.
- D71: Persist actual deployed unit positions, including Combined Arms movement. Save individual heading, identity, survival and observed condition at checkpoints; never reset to placement coordinates or resurrect destroyed units.
- D72: Air defence rearming costs time only: finite native ammunition, cooldown on exhaustion, free replenishment of surviving units. Save ammunition and remaining simulation-time cooldown; rehost/streaming cannot bypass it. Shared rule for both sides proposed as implementation interpretation; exact duration and native restoration feasibility pending. Aircraft ammunition remains finite and paid via native warehouses. No live implementation yet.

## Supply recovery and remaining gameplay decisions — 14 December 2026

- D73: Generic per-zone supplies fund ground construction; deployed equipment can convert back into supplies. Exact conversion rates and damage handling open. No double credit or recovery of destroyed equipment.
- D74: Capture transfers surviving supplies; stranded ground assets convert into supplies for the capturing side, symmetrically. Review ownership/capture boundaries, exclusions, conversion valuation and capacity overflow before implementation. Supersedes retention of captured ground assets where conflicting; aircraft remain separate.
- D75: Expand zone supply capacity through construction.
- D76: Preserve ground damage across loads if native support allows. No individual active repair; optional zone-wide repair for supplies, surviving assets only. Cost and feasibility open.
- D77: All ordinary ground combat ammunition uses the same free cooldown rule as D72; strategic missile systems such as Scud are separately charged per launch. Aircraft ammo remains paid/native.
- D78: CTLD can construct FARPs where supported and load generic supplies aboard eligible player aircraft.
- D79: Disconnect away from an airbase: reconcile the surviving aircraft and use AI with the identical model/identity to return to HQ. If safely landed at a friendly airbase, store it and make it spawnable there instead. Never duplicate or resurrect a confirmed loss; native handoff/failure behavior pending.
- D80: Prefabs are fixed; add new or better systems to a zone rather than upgrading an existing prefab.
- D81: Friendly fire retains normal consequences; no extra campaign fine specified.

These are gameplay decisions, not implementation claims. See the linked economy/logistics plan for technical uncertainties.

## Opening fleet amendment — 14 December 2026

D82: Add two native `Ka-50` Black Sharks to the 15-aircraft Rayak opening fleet. Fresh campaigns start with 17 aircraft; retain all existing types and quantities. Use the original Ka-50 module ID, not Ka-50_3, unless owner chooses otherwise. Existing saved aircraft are not granted additional aircraft automatically. The generated host mission and Commander preview share the configured opening preset; raw pinned control mission remains unchanged. Starting ammunition and general supply quantities for all locations are still a balance decision.

## Player opening stock — 14 December 2026

- D83: Opening player ammunition should support several early sorties and mistakes without excessive difficulty or immediate compulsory purchases. Reusable equipment pods, gun ammunition and countermeasures are unlimited at resupply, with ordinary native onboard capacity retained. Fuel remains unlimited per D23. Native warehouse handling of these categories must be verified; do not make all expendable weapons unlimited.
- D84: The four opening Su-25Ts need defensive air-to-air weapons and accessible ground-attack options. Vikhr is their only guided air-to-ground weapon in the starting allocation; all other guided air-to-ground weapons start at zero for that aircraft's allocation. This is a starting-stock rule, not a permanent market restriction. Exact quantities and shared stock with other aircraft remain subject to owner review.

- D85: Balance all opening player aircraft for five concurrent players, with generous finite low-tier ammunition and accessible basic guided options where applicable. Use a shared Rayak stockpile, not individual allowances. Exact staged quantities are developer balancing choices under this direction; see OpeningStockNext.json. Native activation remains pending validation. No advanced opening weapons or automatic refill of paid expendables.

- D86: Owner approves the five-player starting stock preset from D85 and adds two Mi-24P Hinds at Rayak. Opening fleet is now 19; previous aircraft quantities unchanged. Extend the staged starter ammunition profile to cover the Hind with basic ammunition and shared stocks, without making advanced weapons available initially. Existing saves are not changed. Native warehouse activation and live verification remain pending.

- D87: Include the approved full Blue/Red air-defence selection with the agreed game supply costs, fixed prefabs and individual persistent losses. Keep faction eligibility separate. This commit expands the catalogue, adds the Blue Linebacker native candidate, and exposes a read-only Red reference in Commander; it does not yet activate multi-unit batteries or enemy procurement.

- D88: Multi-unit DCS construction is one complete package purchase/placement, with component-level persistence and no charge for failed verified placement. Initial Blue battery candidates use the previously agreed prices. Native F10 fog-of-war hot switching is not verified; do not promise it works during a running mission.

- D89: Keep native F10 fog of war disabled during development/testing. Enable native fog of war for actual campaign play. Select before mission hosting; no unsupported mid-mission setter. Default development launcher uses All, explicit normal campaign launcher uses Fog of War. Do not change campaign save state or personal simulator preferences.

- D90 (implementation default, owner review pending): recover surviving individual game units at Rayak using a Blue F10 `recover <ID>` marker close to the stopped, unoccupied unit. Refund 50% of allocated original supply cost multiplied by recorded health, rounded down. Native removal must be verified; no refund for destruction or repeated recovery. Battery component shares sum to package price. If storage is full, hold excess recovered points in a separate unspendable reserve until space opens. No automatic capture conversion or remote recovery yet.

- D91: Owner requests map-based repair, superseding D76's prohibition of individual repair. Provisional cost is 50% of allocated original supply cost multiplied by missing health (rounded up). Only surviving, stopped, unoccupied constructed units at Rayak; group requests service damaged members individually. Native life setter capability/read-back required, not a promise of all subsystem repair. No respawn or ammunition refill as a repair shortcut.

- D92: Owner approves physical persistent native ammunition trucks in new SAM prefabs, shared suppliers for individual air defence and no unit recreation for routine rearming. Existing prefab prices preserved; existing saves remain unchanged. Replacement truck costs 80 supplies provisionally; individual construction can automatically buy one at this price if no existing tracked supplier is nearby and safe placement is found. No automatic respawn after losses. Red/depot rules are catalogue-only until their runtime is integrated. Native resupply compatibility and taxiway avoidance require DCS verification.

- D93: Owner narrows player-built operating locations to helicopter-only FARPs; no separate FOB/roadbase or fixed-wing support yet. Target 250 supply cost, 2000 local capacity, four pads, finite local ammo, free fuel. First integrated slice is a native FARP foundation at Rayak, paid and persisted in the existing ground record ledger. Native slot spawning remains disabled until per-location aircraft ownership and CTLD are implemented; no free aircraft or ammo, no local supply allocation yet. Standard four-pad FARP chosen for this helicopter-only test rather than invisible single-pad. FARP repair/recovery disabled until infrastructure lifecycle is verified. Native DCS verification pending.

- D94: First player supply transport slice is native DCS internal cargo with CTLD-style per-group F10 commands (not third-party CTLD). Claimed Mi-24P carries 25/50/100 points per sortie (5 kg each, provisional gameplay limits). Load debits Rayak once; unload credits a registered surviving FARP, capped at 2,000. Final receipts immutable; lost/disconnected/rehosted cargo stays deducted. Existing FARP saves gain empty local storage on migration. Remote builds, local spending, reverse transfers, physical crates and aircraft/ammunition relocation remain pending. Native mass API has no readback; DCS test required.

- D95: Expand player cargo to the five transport-capable fleet catalogue models (Mi-24P, UH-1H, Mi-8MT, CH-47Fbl1, C-130J-30), with provisional maximum loads 100/200/500/1000/2000 points. No automatic fleet grant. Field deposits are virtual saved stock, not physical destructible crates. A remote deploy farp marker consumes 250 from receipts within 150 m; excess up to 2,000 becomes local FARP stock. Separate internal field-funded recipe avoids double charging HQ; host validates funding and receipt transitions. Fixed-wing FARP slots remain disabled. Native cargo weight and FARP creation require testing.

- D96: Existing native construction recipes can be purchased from a registered living Blue FARP via explicit `deploy <recipe> farp <ID>` marker. Provisional simulator placement radius 1,000 m and 150 m pad exclusion; every component checked, no fallback to HQ stock. Persist origin as reserved numeric site 1000+FARP record ID; HQ ledger excludes local builds but still includes HQ servicing. Local stock is derived from receipts less construction, survives rehost, and disappears if the FARP is destroyed; deployed equipment retains its identity. Shared ammunition truck provisioning charges the same origin. FARP repair/recovery and ground servicing still limited to HQ; no local servicing yet. Native verification pending.

- D97: Native helicopter ground servicing candidate includes one communications vehicle, one tanker and one M818 ground crew vehicle in each FARP's existing 250-point construction cost. Add once after native registration, using persisted zero-cost service component IDs; no recovery/refund or automatic replacement after destruction. Renew native jet fuel to 100,000 litres and existing free-equipment categories at 60-second intervals when the relevant support is present. Paid ammunition and aircraft stock remain zero; no slot publishing or scripted aircraft repair. Native service capability and finite warehouse behavior require live verification. Existing FARP foundations receive a package once if valid placement exists. No direct local ground-unit repair in this step.

- D98: Add four native F-15C aircraft to the Rayak opening fleet (23 total). Existing saves remain unchanged; no additional ammunition grant. Shared opening AIM-9M stock remains 64. AIM-7 and AIM-120 remain zero at start. No change to FARP development.

- D99: Replace two of the four opening A-10As with two original native A-10Cs (`A-10C`, not `A-10C_2`). Opening fleet remains 23 at Rayak. Existing saves and ammunition quantities unchanged.

- D100: Fix Lua malformed-number startup failure in two supply transport cargo weight messages. Parenthesize weight expressions before concatenation. Add generated-source numeric concatenation guard and optional compile-only regression for complete generated mission. No campaign schema or balance changes.

- D101: First physical Red aircraft lifecycle. Paid fighter/strike reserves may fly native unarmed local test circuits from their assigned Red airbase, maximum two concurrent flights, one launch attempt per 120 seconds, 300-second turnaround after verified return. No free ammunition, combat tasking, reconnaissance or recapture yet. Native confirmed deaths persist as losses; uncertain outcomes are held and suspend further launches for the session. Active aircraft on rehost return to reserve unless lost or held in a committed checkpoint. No launches without players. Separate session-bound manifest; old checkpoints remain readable. Commander displays reserve/active/lost/held aircraft. Native verification pending.

- D102: Red ammunition procurement uses the shared priced weapon catalogue and the existing per-model compatibility reference. Purchase is immediate at the assigned Red airbase, at most four individual items per 120-second decision interval, targeting eight per supported fighter/strike airframe (48 per base/SKU cap). Opening and migrated stocks are empty; no grants. Same treasury and configured reserve floor as aircraft. Captured airbase stock is inaccessible; lost/held aircraft create no demand. Save stores cumulative purchased/issued quantities, validated purchase cost and last issue sequence per aircraft. An idempotent local sortie-issue API debits the entire issued load conservatively; no refunds or synthetic shot reports. It is intentionally not wired to native aircraft yet; unarmed flight testing remains unchanged. Commander displays purchased, issued, accessible and inaccessible stocks. Native payload authorisation and expenditure verification are the next step.

- D103: First native paid payload trial is limited to MiG-21Bis. DCS store/pylon definitions are referenced from pydcs dcs/planes.py and dcs/weapons_data.py. The mission requests a session-local grant via checkpoint; the host commits the full compatible load debit before publishing a grant. Requests are deduplicated, no unpaid fallback for the supported model, no refunds for unused/abandoned grants, no grant replay across sessions. Native ammo count is checked; mismatches quarantine the aircraft. Trial circuits retain weapons hold, not combat assignment. Other models remain unarmed until their native payload mappings are verified. No new restore fields. Pending native DCS validation and full compilation.

- D104: First armed native CAP is enabled for paid MiG-21Bis grants only. Use native DCS waypoint actions and time-limited controlled tasks, no scripted damage or hidden player census. Hold weapons at takeoff and on landing; the patrol waypoint enables the native air-only engagement task and a three-minute orbit. The previous concurrency, turnaround, timeout and persistent loss rules remain. `p` distinguishes an active CAP in the existing operations ledger; older `f` saves remain readable. Other models stay in reserve until verified native payload profiles are available instead of occupying the two combat slots with unarmed flights. Native task construction references DCS Controller API; live validation remains required.

- D105: Sandbox campaign, zero cash blocks only unaffordable purchases. Income, gameplay, debug and saves continue. Legacy bankrupt saves resume normally. Host-only Blue/Red cash adjustments are stored in verified checkpoints; no negative or reserved Blue balances. First verified v5 save required. Mission restore and defeat hook no longer terminate a campaign. Native validation pending.

- D106: Ambient neutral fixed-wing traffic uses IL-76MD, An-26B, An-30M; Yak-40, L-39C, C-101EB, MB-339APAN; Yak-52, Christen Eagle II, TF-51D, Falcon_Gyrocopter. No helicopters, C-17, C-130 or C-130J. Four slots per category (12 overall), one spawn attempt per 20–45 simulation seconds, randomized synthetic routes and discovered civilian-themed liveries (default if none found). Airborne spawn/endpoint cleanup only, sampled terrain clearance, no persistence, economic or military tasks. Require verified Neutral side and empty ammunition; skip unsupported or failed models, never substitute military coalition. New flights require a connected player. Native model/country and livery behavior must be verified in DCS.

- D107: Positive-only reconnaissance from airborne paid native CAP controller visual/optic detections, requiring current visibility and known range. Record coarse counts near catalogue sites, never global player census, exact unit coordinates or absence-as-clear. Air defence classification requires identified type. Sample every 30 simulation seconds; persist in ordinary checkpoint, retain last report per site, age out of candidate priorities after 30 campaign minutes. Older flight wire and saves remain readable. Commander shows counts, freshness and review candidates. Dedicated reconnaissance dispatch and QRF execution remain pending. Native detection API behavior requires DCS verification.

- D108: Paid unarmed Red reconnaissance aircraft RQ-1A Predator, MQ-9 Reaper, WingLoong-I; shared provisional prices 35000/55000/45000. Existing settings migrate; one reserve target at tier 1, two thereafter; separate two-UAV active cap. Native sensors feed existing positive-only intel. Manifest uses known opening HQ/observed site IDs. Utility replenishment at all native airbases including discovered FARPs/ships uses advertised reusable utility families; unknown containers remain finite. Renewable reserves approximate unlimited utility rather than global unlimited munitions. Native validation pending.

- D109: First game QRF dispatch reuses the paid fighter sortie pool and native air-only CAP task. Recent verified losses at currently Red sites publish bounded eligible reports in the existing manifest (15-minute expiry); next available paid fighter can be assigned a reactive patrol instead of its routine circuit. No free aircraft/ammunition, no ground attack or hidden player census. One simultaneous response per site, 10-minute site cooldown and no repeat of the same report in a mission session. Session-local served markers reset on rehost; persistent losses and aircraft operations remain. Commander shows eligible reports and active QRF count. Native DCS validation pending.

- D110: First defensive upgrade ledger. One paid single-tier equipment substitution per eligible intact Red site, $20,000 and 900-second purchase interval (provisional); respects reserve floor and at most one pending owned-site purchase. Preserve slot IDs and destroyed defenders. Apply only dormant intact garrisons beyond 50 km of players and Blue sites; restore already installed profiles before garrison loading. BTR-80 slots upgrade to BMP-2, Ural slots to BTR-80; other slots unchanged. SAM-only profiles are excluded until a range-aware tier is added. Pending nearby upgrades wait for physical delivery, not silently installed; helicopter delivery not implemented yet. No upgrades to income or site capacity. Persist purchased/installed status through verified checkpoints; captured purchases remain historical spend. Native validation pending.

- D111: Multiplayer startup chat announcements and late join status. READY requires mission restore, warehouse verification, enemy manifest acceptance and successful player slot stock publication. Advisory, not a forced slot lock. Native testing pending.

- D112: Physical upgrade kit deliveries use one existing paid unarmed Red Mi-8 airframe at a time. Native parking takeoff, field landing and return to assigned airbase; positive touchdown/stationary evidence at destination for 20 seconds credits an existing pending purchase. Live garrisons retain verified identities and change equipment at next natural dynamic load. Failed deliveries do not install upgrades; lost helicopters remain lost; pending kits may be retried with remaining stock. DCS runtime tests pending.

- D113: Ambient civilian routes cross the vicinity of a connected player rather than only random theatre positions; continue avoiding nearby spawn/despawn endpoints. Resolve neutral country from the mission/native coalition list. Session-scoped status counters in Commander Debug report verified spawns, rejected spawns, removed flights and active bands. Latest available historical log ended before completed restore, so live traffic unverified.

- D114: First paid native counterattack and field-site recapture loop. $10,000 team, at most one pending purchase and 900-second purchase spacing; uses existing Mi-8 delivery capacity, verifies stationary landing, spawns one finite four-unit game infantry group. Max four concurrent groups, one per site, no duplicate paid request on rehost. Recapture requires live Red team presence and no Blue ground presence for the existing hold period; ownership and spending persist, original garrison losses never reset. Only originally Red non-airbase sites; HQ and secondary airbases remain protected pending inventory-transfer implementation. Delivered teams are session-local, not restored after restart; spent requests remain spent. Provisional game balance, native validation pending.

- D115: Increase Red reserve defaults from 5/10/14/18/22 to 18/28/42/62/85 aircraft, buy interval 60 seconds instead of 300. Exact previous defaults migrate automatically, customised settings remain intact. Balanced role deficits, affordable alternatives and held-airframe replacement; concentrate new purchases into up to eight existing operational bases. Ammunition: 60-second service, up to 24 per base/SKU, 96 total per cycle, target 24 primary and 12 secondary compatible stores per aircraft, cap 192 per base/SKU. Service ammunition before new aircraft; shared prices, treasury floor and finite expenditure unchanged. Native simultaneous sortie limits unchanged. Historical saves remain valid. Provisional balancing.

- D116: Marker diagnostics: accept Blue coalition markers and public/group markers only with verified Blue author/group; reject unverified public and Red commands. Acknowledge queued builds, report malformed commands, unavailable recipes, readiness, queue, paused construction, radius and precise supply shortages. Preserve existing once-per-marker and paid native verification rules. Native test pending.

- D117: Consume verified Blue deployment/recovery command markers once on receipt, including rejection and help; never remove unverified or unrelated marks. Temporary Blue-only F10 range guide after deployment refusal: Rayak radius 2000 m, FARP outer 1000 m and inner exclusion 150 m, remote FARP nearby field-cache radius 150 m. Guides expire after 90 simulation seconds and a subsequent refusal replaces them. Native terrain, footprint, funding and identity checks remain authoritative. Regression tests pending live verification.

- D118: Native construction independently searches bounded candidate positions for each prefab member, largest footprint first; keep whole-package accounting, ordered stable IDs, native group semantics and placement verification. Default minimum centre spacing 70 m, search radius 300 m, heading 0; search up to eight rings and 24 candidates per ring. `plan <recipe> [farp <ID>]` opens up to four Blue editable draft pairs, 180-second expiry, explicit confirm/cancel, typed fallback; spacing 20–200 m, radius 0–500 m, heading 0–359. Regular `deploy` remains immediate. Fixed FARP foundation footprint unchanged. No live repositioning or partial purchase. Multiplayer edit and native placement testing pending.

- D119: Rayak starts surrounded: all sites within 50 km except Rayak are Red; eight formerly neutral outposts promoted (LIMA, STREAM, MAQNE, ROMEO, SEASIDE, H2, H3, J3). Generated immutable release mission Lua is patched before garrison creation. Checkpoint opening_policy=2, migrate old v5 saves after digest verification: formerly neutral sites become Red, prior Blue captures retained with grandfathered absent defender slots (no retroactive income or new observation). Farther neutral sites unchanged. F-104G Starfighter added to shared market as normal plane $65,000, not opening fleet, no ZELL support. Attached Main mission REAL.miz contains exact type F-104G, normal client parking, tip tanks, AIM-9J and Mk82 Snakeye CLSIDs plus separate ZELL client. Add finite mapped AIM-9J ($750) and Mk-82 Snakeye ($500) in freight edition 5 with zero initial stock, previous inventory key set accepted. Native module ownership/warehouse availability and dynamic slot/ferry require DCS testing.

- D120: Ambient civilian cap reduced to three (one cargo, one jet, one light); 60–120 second spawn attempts. Newly planned straight game routes must avoid all currently military-owned site centres plus site radius +20 km, active players by 25 km and Blue–Red map edges by 15 km; no safe route means skip, not force-spawn. Already airborne flights complete their original routes. Static clipped nearest-site boundary segments are shared by Commander and native Blue F10 map; solid orange for Blue–Red, dashed grey for neutral borders. Ownership changes update only changed segments, with bounded map work; boundaries are visual abstractions not additional capture areas. Geometry validated at generation, live simulator verification pending.

- D121: Active native aircraft (fixed-wing, helicopters, UAVs, deliveries, civilian traffic and player aircraft) are not distance-streamed. The distance-based loader applies to hostile ground garrisons only. Existing sortie limits, verified landing/completion cleanup, parking safety and virtual reserve inventories remain unchanged. Commander native map census enumerates all sides' aircraft first, before any ground groups or ships, to avoid ground-heavy snapshots hiding aircraft at the existing reporting cap. Native fog-of-war visibility rules remain unchanged.

- D122: Startup responsiveness: after explicit native restore acknowledgement, the hook can synchronise the enemy manifest immediately rather than waiting for the host log reader to delete the packet. Cache only the exact acknowledged restore packet; ordinary orders remain gated while the file exists. Report restore and manifest bridge results on change or at 10-second intervals. Reset hook state at mission load. Defer theatre-wide renewable warehouse service and native map census until verified initial slots are published; service headquarters immediately, pace global servicing one base per sync, preserve sweep cursor across refreshes. No relaxation of save validation, slot safety or readiness. Latest historical log spent 73 seconds in DCS native mission load and did not complete restore; current live timings unknown.

- D123: Player READY is local headquarters readiness: restored campaign, verified ammunition and successful safe native aircraft stock publication. Enemy manifest and distant airbase ownership no longer gate the notification. Log native readiness and display a 30-second mission message; hook logs each stage and directly sends chat to connected clients and host, plus join/slot-change reminders. Distant airbase sync is moved after friendly ground restoration and ramp allocation, still at most one native mutation per safe tick. Ready means available native slots, not every reserve airframe physically parked. Live multiplayer confirmation pending.

- D124: Increase the fictional Red outpost opening profile from three to twelve native units: two BTR-80, eight Infantry AK, one ZSU-23-4 Shilka, one Ural-375. Preserve first three slot identities and append the nine new slots. Apply to immutable release through territory06.patch_runtime, update Python loss-slot validation, opening policy 3 and source mirror. Existing Blue or fully cleared Red outposts grandfather new slots as absent; partial losses preserved. Existing 12-site streaming cap unchanged, other site profiles unchanged. New balance and native placement require live testing.

- D125: All hostile DCS game site templates increased (outpost 14, oil 14, factory 18, dedicated defence 16, airbase 24). Append-only original slot IDs; opening policy 4 migrates v1–3 and keeps captured and completely cleared sites cleared. Stable supply vehicles retained. Paid upgrades now improve armoured and defence game models with runtime descriptor fallback, keep ammunition trucks and permit dedicated defence-site upgrades. Distribute purchases across site categories, retain single-tier $20k/900-second economy and existing delivery checks. Same 12 simultaneously loaded sites; no added physical units at dormant sites. Upgrades change surviving slots at next native load, not a live swap. Balance and native model availability untested in DCS.

- D126: Fictional game commander regional layer derives coarse 100 km region activity from persistent verified losses and positive sensor reports, bounded and decaying over 30 campaign minutes. No new save data or player census. Reaction queue interleaves regions; stale recon targets expire; purchase allocation favours implemented native aircraft and modest regional reserve distribution. Paid upgrade purchases retain category diversity with regional game activity as a tiebreak. Do not buy new ammunition for unsupported sortie models (existing stock remains valid). Commander shows regional activity and home reserve counts. Existing native sortie caps, paid loadouts and physical delivery rules unchanged. Unsupported aircraft remain reserve-only; live testing pending.

- D127: Improve bounded DCS sortie scheduling: reassess every 30 rather than 120 seconds, release stalled pending requests after 180 seconds without grant or 300 seconds with grant, apply a 120-second retry cooldown, never refund issued stores or reuse a nonce. Do not duplicate concurrent recon destinations. Keep existing two combat and two reconnaissance aircraft caps and unknown native-spawn quarantine. Default progression retains unlocked operational models across later tiers; custom model choices unchanged. Regression coverage added; native integration untested.

- D128: Start Red decisions on first verified ready checkpoint; first operational fighter preferred and first ammunition buy permitted immediately. Keep ordinary purchase intervals afterward. Native sortie and delivery dispatch can begin while unpaused and host spectates, after readiness and manifest verification. Existing upgrade/counterattack cooldowns and caps unchanged. Expand renewable utility identifier families; preserve existing renewable shells, reject weapon-like containers, do not grant unknown ambiguous identifiers. Log renewable type count. Native coverage and timing require testing.

- D129: Add native DCS player recovery through build-time recovery26 patch, preserving the same occupied fleet record. Six-second crew absence grace. Try single-unit AI takeover of existing aircraft, or one unarmed same-model ferry replacement only when explicit leave event, recent healthy airborne sample, fuel and absent original group are verified. No replacement after native loss/ejection; uncertain outcomes held rather than duplicated. Release after verified stop at compatible HQ parking and verified removal. Native landing/task behavior untested. In-flight recoveries save as held across rehost, not free available stock; exact damage, livery, pylon loadout and resumed return positions are not preserved in this first implementation.

- D130: Verify utility source reconstruction, preserve basic roster state if optional recovery telemetry fails, persist recovery holds without display-fault exception, trigger first decision after at least one campaign second and wake dispatcher on new manifest rows or paid grants. No native test performed.

## Accepted enemy AI direction — 15 December 2026

These requirements supersede conflicting earlier patrol and reactive-only proposals. Implementation and tuning remain pending; see [the living AI design](enemy-ai-design.md).

- D131: Red has initiative; continuous patrol presence, planning ahead, mission assignments and compatible loadout selection based on finite game resources.
- D132: CAP and QRF can change assignment in flight, conditioned on native readiness, remaining fuel/stores and recovery feasibility. Aircraft may observe, engage, remain distant, disengage or return as appropriate in the game.
- D133: Integrate native S-200/SA-5 game installations as long-range deterrence; avoid ordinary local streaming making them ineffective. Exact integration and balance remain open.
- D134: Passive reconnaissance should persist where possible and use observation assignments rather than compulsory target overflight.
- D135: Add rotating enemy AWACS assignments, consider terrain obstruction and defer assignments when no suitable observation area exists. Native sensor results determine intelligence.
- D136: Shared mission-aware waypoint planning across aircraft roles, with validated aircraft and native task/loadout compatibility. Exact flight profile parameters, performance and native support remain open.

- D137: Red must assess whether a campaign objective is feasible before committing its finite forces. Gather evidence through native reconnaissance, plan ahead, identify unmet game prerequisites and consider affordable equipment purchases. If the objective is not yet feasible, defer it and maintain defensive regional patrols and observation. Reassess as conditions change; eventually permit verified Red capture of Blue-held airbases, including HQ, subject to existing ownership and defeat rules. Exact readiness scoring and balance are open. See the living design section 3a; no native implementation yet.

- D138: Enemy decision-making must be fast and rule-based. No LLM or machine learning, including model inference or training. Use bounded deterministic algorithms, explicit rules, cached data and measured latency. Utility scoring, hierarchical prerequisite graphs and state machines are proposed implementation methods; exact performance budgets remain to be tested.

- D139: Red chooses its own opening purchases from an empty aircraft fleet, identifies capability gaps and may gather native intelligence before expensive commitments. Red aircraft and ammunition procurement credits local owned inventory instantly upon validated payment, separate from physical readiness and sortie execution. No fixed opening aircraft purchase sequence or free fleet. Exact scheduling and transaction limits remain open; see scenario S01 in enemy-ai-scenarios.md.

- D140: Red may expand into other campaign locations when perceived opposition is low, rather than waiting indefinitely for player action. Base decisions on faction-private verified reports, finite resources and game eligibility, not direct knowledge of player inactivity. Scenario pseudocode must show how scores and decisions are calculated; provisional weights and native capture implementation remain open. See S02.

- D141: Red distinguishes recurring regional game activity and established frontlines from unexpected incidents, including an opening state without established history. Use persistent verified regional reports for development and timely response/observation review. Maintain uncertainty and finite resource gates. See S03; thresholds, response implementation and native verification remain open.

- D142: Allocate finite resources according to game location importance, current defensive capability, feasibility and consequences for other campaign systems. Record deferred adaptive regional development using native observations and shared ground/logistics mechanics. No equal allocation requirement, hidden player tracking or duplicate commitments. See S04; calculations and implementation remain provisional.

- D143: Aircraft use visible parking/taxi departure and recovery at loaded airbases with nearby players, otherwise native runway departure and safe post-landing recovery. Keep native flight physical and identities/receipts unique. Turnaround depends on verified aircraft condition and replenishment needs; exact service durations and native capability remain open. Proximity is simulation detail only. See S05.

- D144: Share verified native Red observations immediately across faction-private strategic systems; retain historical intelligence across campaign sessions. Individual aircraft retain native DCS detection and engagement; AWACS and other sensors do not grant omniscience. Freshness, source quality, retention limits and native integration remain provisional. See S06.

- D145: On a verified airbase incident, review all resident aircraft for emergency native defensive assignment or relocation; aircraft unable to depart remain subject to game outcomes. Airborne aircraft with a lost home base should recover at another nearby eligible friendly base. Preserve aircraft identity, native capacity and ownership/receipt rules. See S07; native execution and recovery support remain unverified.

- D146: Evaluate completed game operations by verified achievement and actual resource cost, distinguishing costly success, partial success, failure and unknown outcomes. Record supported loss attribution and review failures before reconsidering assignments; do not endlessly repeat unchanged failed proposals. Deterministic rules only. See S08; thresholds and native evidence support remain open.

- D147: Forecast recurring expenditure and verified expected income to plan future purchases; revise uncommitted plans as conditions change. Contingency reserves are spendable in justified exceptional circumstances. Actual available cash and binding commitments remain hard limits; no spending forecast income before receipt. See S09; forecasting weights, exception rules and live integration remain provisional.

- D148: Restore airborne AI aircraft in flight after campaign restart from the last verified checkpoint, preserving identity, remaining resources, condition and assignment. Persist planner and ledger state; no offline campaign time. Exact native restoration capability and unsupported-state handling require validation. See S10.

- D149: Amend D148: restore airborne aircraft with remaining stores using the existing loadout mechanism without another paid issue. Physical damage restoration may be omitted for surviving airborne aircraft; permanent losses and ground servicing persist. Exact store representation, fuel and native tasks require testing. See S10.

- D150: Optimise AI and simulator integration rather than artificially restricting strategic activity for performance. Work budgets limit computation, not arbitrary sortie counts. Retain finite resources, physical active flights, dynamic ground streaming and native validation. See S11.

- D151: Mission-first equipment selection: derive aircraft and store requirements from the proposed DCS assignment, verified information and supported native task profiles rather than predetermined fleet purchases. Use shared compatibility, readiness, stock and financial validation; exact profile support requires testing. See S12.

- D152: Plan multi-stage DCS game operations using explicit dependent assignments, verified information, resource requirements and native mission validity. Reconsider affected tasks when assumptions or outcomes change. Use bounded deterministic planning and verified completion gates; exact operation templates and native support remain open. See S13.

## External engine discussion (15 December 2026)

Owner requested evaluation of external C++ computation, coarse DCS map
representation and streaming. See [external engine proposal](external-campaign-engine.md).
Language, IPC, map resolution and implementation details are proposals,
not an approved rewrite or verified performance improvement.

- D153 (live integration): Design the integration layer to outlive the replaceable external campaign engine, permitting compatible engine updates/restarts in the same running DCS mission and campaign. Preserve native entities, players, authoritative ledger and outstanding requests; reconcile before accepting new proposals. Mission/hook changes require the applicable native reload/restart unless explicitly validated as live-reloadable. This explicit same-session continuation does not remove the fresh-campaign default for new playable launches. See [09 live integration](ai-implementation/09-live-integration.md). Transport and native continuity remain untested.


## Red AI air campaign amendment — 16 December 2026

- **D106:** Red AI aircraft availability is not capped by a finite campaign fleet allowance. This explicitly supersedes D24's finite enemy-aircraft rule. Red can procure and commit as many aircraft as its operations require; no fixed total fleet target, per-role target, or territorial unlock ceiling should stop procurement. Keep real campaign economy and actual losses meaningful unless separately changed. Runtime dispatch must still be paced and verified: native DCS concurrency, runway/parking occupancy, spawn registration, model compatibility, and host performance remain safety constraints, not gameplay stock limits.
- **D107:** Red aircraft should normally operate in multi-aircraft packages rather than one-aircraft responses. Initial implementation target: routine patrol/response packages of two aircraft and QRF/strike packages of two to four, scaling with the operation and available airfield capacity. A package shares an objective and coordinated route/formation; each aircraft retains its own identity, loadout, loss, and recovery record. Partial package losses must not erase surviving aircraft.
- **D108:** Red sorties should launch from the actual hostile airbase using native parking-area or runway takeoff wherever safely supported. Airborne spawning above the base is not the normal behaviour. The existing airborne default is a documented workaround: live 06a30 testing found ground addGroup accepted but no native group/unit appeared at several Red airfields, while airborne starts verified. Diagnose that native ground-start failure and prove parking/runway starts across representative bases before changing the default. An airborne fallback must be explicit, logged and exceptional.

These decisions change the gameplay direction; they do not claim the implementation is complete. Do not remove native spawn verification, uncertain-spawn quarantine, runway collision checks, or bounded per-tick work. The implementation task and acceptance criteria are tracked in [issue #2](https://github.com/GnoogleInc/DCS-Stasi/issues/2).