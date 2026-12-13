# How the campaign should play

[Plan index](README.md) · [Open decisions](decisions.md) · [Test catalogue](tests.md)

The following describes the intended game. Concrete timers, prices, example routes and presentation choices are proposals unless explicitly agreed.

## A normal evening

**Owner direction update (13 December):** [D08–D67](decisions.md) are authoritative. Stasi is a player-directed territorial sandbox, not a contract-based campaign.

**Joining.** The host picks the campaign once. The first player sees the current HQ, available modules, remaining aircraft by base, urgent deliveries, recent changes and a short list of available activities. The report tells a pilot who owns only one module where they can actually fly it. Hide unsupported pilot slots or explain why they are unavailable. Never infer module ownership from the old sample fleet.

**Choosing work.** A pilot may fly freely, scout, attack, ferry a purchased aircraft or move owned cargo. Players decide where and when to act; no generated missions or contracts. Nobody needs to wait for a commander to approve an already-owned aircraft or crate.

**Playing together.** A pilot checks out one airframe. Another can take a different one. A second crew member uses the same record. A commander can fly as well as manage purchases. A pilot joining late receives a current briefing and can take over an unassigned job without restarting the world. Allow a job to be abandoned without losing unrelated stock.

**Returning.** On a safe return, show the base, condition, available time and any inventory discrepancy. The pilot can reserve another aircraft only after the previous reservation resolves. Landing elsewhere changes where the airframe is found. The group can leave the aircraft there overnight or ferry it home.

**Closing.** The local host ends the mission and shuts the server down. The next session shows what was saved, any item awaiting reconciliation and whether the campaign is safe to resume. A person returning a week later sees the same outstanding debt, service status and remaining delivery progress.

## Solo and small-group design

| Situation | Required experience | Reject the design if |
|---|---|---|
| One host with only a free playable module | A compatible start, one useful short activity, a way to earn and a recoverable loss | The first task needs multicrew, a paid transport or a second person online |
| Two friends with different modules | Each sees compatible slots and their shared financial impact | One player can reserve the entire pool by changing seats |
| Crew plus pilot | One vehicle record and one outcome for the group | Crew joining debits another airframe or pays the reward twice |
| A transport-focused player | Meaningful recovery, redistribution and ferry work | A civilian trading route becomes the only source of money |
| Friends join mid-session | A short briefing, known map state and logistical status | Joining starts another campaign or duplicates the opening grant |
| Commander unavailable | Existing orders continue while occupied, pilots can use inventory and earn | A routine sortie needs an open browser |
| Host is between slots | A clear waiting or running indication | A brief move to spectators shuts down the campaign |

Keep the solo path viable without making every role identical. For example, a pilot can scout or support territorial expansion without cargo capacity. A player who lacks a transport module can still receive ordinary purchases at HQ. Do not make Combined Arms a prerequisite.

## Fixed opening scenario (no setup screen)

1. Use Syria and the previous Foundation 02 starting field, Rayak (provisional interpretation of D58); validate storage locations and scenario revision. Validate the site list, duplicate IDs, ownership and exactly one HQ. Keep the existing 201-site catalogue as import material and reconcile it against the installed terrain.
2. Use the approved fixed opening fleet and configured supplies and balance; check module compatibility without a campaign setup wizard or live difficulty slider.
3. Check the complete opening fleet against compatible parking, slot definitions, initial native stock and required content. An invalid preset explains the problem before creating a save. Never silently delete excess aircraft or park them in water. Approved arrivals without free parking may become stock-only after verified landing and safe despawn; physical availability and ownership are separate.
4. Preview the opening ledger and supplier availability. Confirm there is an affordable route to at least one compatible replacement even if all cash is spent. Validate the HQ delivery path and the opening budget against ammunition and approximately two medium-quality aircraft.
5. Create a fresh campaign ID and opening receipt once. Snapshot the effective settings. A later edit to the preset affects future campaigns only. An existing world always offers resume before new game.

Rayak is the provisionally selected playable HQ, as used in Foundation 02; $250,000 remains a diagnostic comparison value only. The approved playable opening fleet is four Su-25T, four A-10A, two Apache and one C-130. Exact opening cash and weapons remain undecided. The old Ramat David example and its aircraft list are separate sample settings. Neither list is a declaration of what the group owns.

## Shared fleet and base life

Each airframe has a stable serial. Show total, serviceable, occupied, reserved, unavailable and lost separately. Display the reason for unavailability and last confirmed base. Supplier vehicles are outside the player pool. Blue combat flying is human; disconnected aircraft may be handed to AI solely for recovery. Friendly AI aviation is restricted to logistics. No autonomous Blue combat or support fleet; purchased aircraft may fly in for delivery.

Display owned aircraft physically where compatible parking permits, reserving delivery stands. A stock-only aircraft selected via dynamic slots may replace an eligible unoccupied parked representation: reserve both serials and the stand, remove the empty representation without deleting ownership, check clearance, spawn the requested aircraft, then verify clearance again. If a swap fails, reconcile safely without creating or losing stock. If no compatible stand exists, block unsafe entry. Native pre-entry and collision checks require live verification. Do not move stock to another field silently. Destruction of the display must affect the same serial.

A stop on the runway, a touch-and-go and leaving the cockpit are separate facts. A proposed safe return needs a valid friendly base, ground confirmation, a stationary interval, an eligible parking location and a confirmed release. For an airborne disconnect, attempt a supported AI return; otherwise recover the surviving serial to HQ once. Confirmed destroyed aircraft are never recovered. After verified parking and release, aircraft damage need not persist; reconcile finite ammunition without free stock. Offer hot and cold starts against the same serial and prevent duplicate occupancy. Uncertain exits require reconciliation.

## A continuous war

Use the whole map. The campaign has local goals and lasting changes without a forced season reset. A newly acquired site might provide storage, a staging location or a shorter delivery route. A depleted region can remain quiet while activity shifts elsewhere. Players identify their own priorities from the evolving situation.

- **Early campaign.** One vulnerable HQ, poor equipment, limited starting weapons and funds for initial purchases; the opening fleet is agreed and the exact opening balance remains open. Give the host visibility into initial pacing.
- **Growing presence.** Additional friendly fields create ferry and supply decisions. More holdings also require transport capacity. Losing a staging site matters without erasing the entire campaign.
- **Established faction.** Players address shortages, defence, recovery and movement as they choose. A change in HQ affects future deliveries and planning. Existing assets remain physically where they were.
- **Near total control.** With few remaining contested sites, offer recovery, resupply, repairs and optional new activity from valid remaining sources. If an opponent is exhausted, present an explicit host choice about external replenishment. Never silently recolour a friendly base or regenerate a destroyed garrison.
- **Near collapse.** Preserve access to a recovery menu even with no playable slot. If HQ is lost but other airbases remain, automatically designate the nearest surviving airbase as HQ. Losing the last airbase ends the campaign in defeat; no emergency HQ or automatic reset.

Track time from return to first useful task, how often all compatible aircraft are unavailable, time spent waiting on deliveries and the fraction of sessions with meaningful progress. Discuss results by group size before tuning numbers.

## Local hosting and session time

The host launches multiplayer from the local checkout, plays with friends or alone and shuts down the server afterwards. Run the campaign only while the hosted mission is active and advancing. A manual DCS pause stops campaign time. Changing seat, entering spectators, using the browser or losing the last guest does not close a session. There is no need for an always-on service, a player-count pause controller or a dedicated server.

Autosave every 60 advancing simulation seconds using verified recoverable checkpoints. While the server is off, nothing advances. Save remaining durations in simulation seconds. Do not calculate elapsed campaign time from file dates, Windows time or the next login. A browser left open cannot keep the game alive. Resume from the newest verified state, identify pending actions and prevent stale sessions from writing. Make the last verified save visible before exit where possible. An unexpected exit uses the last valid checkpoint and journal even if no shutdown callback fired.

## Money, debt and recovery

One faction balance, integer game money and one spendable currency. Inventory and debt are separate records. Intentional spending and loan acceptance belong to the host through Commander only. Every controlled site, including the starting airbase, earns a common base rate in simulation time. Oil fields add income; factories can discount weapons; outposts pay the base rate. Pay every 600 advancing simulation seconds. Exact rates, oil bonus and factory discounts are pending. Factories do not manufacture equipment. Start with sourced real-world prices, then balance separately; the opening budget should cover ammunition and approximately two medium-quality aircraft. No generated contracts or kill rewards. No commercial cargo income. Display the reason, actor, time, transaction and resulting available balance for each change.

### Proposed emergency loan policy (only while at least one airbase remains)

1. Detect no usable airframe for the configured group. Explain separately whether aircraft are temporarily occupied, repairable, awaiting delivery, unreachable or destroyed. A busy cockpit alone must not qualify. Recheck eligibility when the offer is accepted.
2. Quote the cheapest compatible recoverable replacement, any unavoidable collection cost and the shortfall after unreserved cash. Show the proposed principal, repayment share, existing debt and the supplier location. One active rescue agreement per faction is the starting proposal.
3. The host accepts once. Link the draw and replacement order so the loan cannot be spent twice or diverted into unrelated purchases. Use the existing money ledger. Do not introduce rescue tokens. The replacement follows the normal physical aircraft delivery route, subject to supplier and base compatibility.
4. Repay from eligible future positive earnings. Cap each deduction at the remaining debt and show the gross reward, deduction, net credit and outstanding amount. Exclude refunds, transfers, repeated events and other loans. No interest or wall-clock costs by default.
5. If an order fails technically before fulfilment, reverse the linked unpaid draw and return the faction contribution exactly once. If the replacement is genuinely lost, retain the debt. Repeated collapse requires a bounded recovery path such as an approved refinance with a recorded reason. Recovery applies only while the faction still owns an airbase; last-airbase loss is terminal.

Example for testing only. A replacement costs 100,000. The faction has 30,000 available. Borrow 70,000 and purchase once. At a proposed 20% rate, a 10,000 reward reduces debt to 68,000 and credits 8,000. Replaying the reward changes nothing. If only 500 debt remains, the same reward credits 9,500 and clears the agreement. Decide rounding, exclusions and refinancing before enabling live loans.

## Ground crew and quick re-entry

The pilot chooses either of two ordinary paths. Stay seated and use the DCS ground crew menu to rearm or repair. Alternatively, park safely, release the seat and later take that aircraft again. No extra maintenance website, crew assignment, repair currency or campaign countdown. Ordinary service does not require the host to open Commander.

A seat change cannot manufacture a fully stocked aircraft. Capture a safe parked record at release. On the same serial, compare condition and inventory before and after re-entry. If native DCS restores a pristine default loadout, flag the mismatch and test a supported conservative alternative before shipping finite stock. A service request is not proof that service completed. Test cancellation, base stock exhaustion, loss of the field and leaving during service. Document any native limitation that prevents exact restoration.

## Commander and pilot information

Use a simple square-cornered tabbed interface adapted from the legacy Commander. The Map tab is a zoomable schematic of site locations with clickable site actions; no terrain basemap or individual-unit overlay is required. Only the host can approve a financial action, issue logistics orders or relocate HQ. Friends may have a read-only view of the shared situation. They cannot become commander by editing a browser request. A pilot can still use in-game menus for available resources, native servicing and CTLD.

| View | What the host needs | What friends can see |
|---|---|---|
| Overview | HQ, cash, reserved funds, debt, warnings, connection status | Shared readiness and briefing with a timestamp |
| Market and orders | Price, compatibility, destination, submit, cancel, reason for rejection | Permitted catalogue and shipment progress without action controls |
| Fleet | Serial, base, condition, seat status, pending handoffs | Friendly aircraft they can locate and use |
| Warehouse | On hand, committed, incoming, discrepancy and receipt history | Available stock at permitted locations |
| Ground and logistics | Eligible groups, orders, surviving members, route status | Friendly movement and assigned work |
| HQ | Move preview, stranded items, active change and confirmation | Current HQ and announced relocation |
| Situation | Current relevant campaign information; no reconnaissance gating | Same shared current information |
| Money | Current balance, income, loan terms and pending commitments | Agreed current summary |
| Map | Zoomable site locations, ownership, click for details and valid actions | Same site locations and read-only details |
| Status | Connection, save freshness, warnings | Shared status only |

Show the last confirmed state when a connection drops, mark it stale and disable writes. A pending order has its own status even if the host closes the tab. Never show a green receipt until the authoritative state includes it. Keep host controls local first. A remotely accessible viewer requires an explicit access design, limited response fields and server-enforced read-only permissions.

## Physical economy and equipment recovery

**Ordinary purchases.** Host chooses an item, quantity and quote. Validate availability, transport compatibility, receiving capacity and route eligibility. Group compatible consignments under individual line IDs. Show queue position and assigned supplier. Credit only the lines confirmed unloaded at the current HQ (external orders only). C-130, C-17 and IL-78 supplier aircraft are invisible and invincible but physically fly and land. Maximum three simultaneous external supplier flights per side. Departure or verified terminal state frees a supplier slot. Fuel is unlimited; weapons and equipment remain finite. A technical failure, cancelled order and genuine in-game loss have different outcomes.

**Purchased aircraft.** All aircraft and weapons are purchasable from the start with no purchase cooldown, using sourced real-world reference prices before later gameplay balancing. Purchased aircraft fly in and park at HQ; if no compatible stand exists, confirm landing and safely despawn into that airbase's stock. Credit the same serial once. Transfers of existing aircraft between owned bases remain player-operated. An aircraft bought with emergency credit follows the same delivery process.

**Owned cargo.** Use one manifest across CTLD and supported native cargo. Reserve the actual stock first. Confirm creation, loading, movement, unloading and unpacking separately. A destroyed carrier loses only its remaining load. Pilot actions using owned stock need no website. Document module-specific capabilities and make unsupported actions unavailable with a reason.

**Recovery.** Verified in-game recovery conditions can grant temporary access to a specific finite source. A raid changes inventory without automatically changing territorial ownership. Two crews cannot take the same item. Captured equipment is immediately usable at its captured location where compatible. Store unwanted equipment; no sale or export. No reward for an empty flight or simply opening a menu.

**Territory.** Use neutral, contested, controlled and temporarily inaccessible states. The capture condition is eligible friendly ground units present and no enemy units in the zone. Airbases, factories, SAM sites, outposts and oil fields are the approved site categories. Captured airbases and SAM sites retain surviving enemy equipment without duplication. A flyover, raid, display object or disconnected client does not capture a site. Changes affect storage access, jobs and relocation choices. Keep the same site identity across ownership changes. Opening ownership is sparse outside airbases; all airbases except Blue HQ start Red. Distribute the non-airbase Red holdings evenly geographically; exact density is a balance parameter.

**Ground forces.** A group is assembled from available physical inventory. Its members cannot be assigned to another group. The host manages ordering and logistics through Commander and sees acceptance, progress, interruptions and survivors. Friendly units stay loaded except ground groups far from both enemies and players. Keep occupied or controlled groups active. Deployed Blue groups remain stationary and must be controllable through Combined Arms; CTLD is readily available to pilots for deployment of owned stock. Strategic player-side expansion requires a host decision. The host selects origin, destination, cargo and ground or air transport via Commander. Air transfer uses a suitable available aircraft at origin; if none is available, fall back to a free truck delivery. Reserve inventory and transport before dispatch. Free trucks are temporary logistics service vehicles, always available as an option without owned stock or a purchase charge. Both internal air and road carriers are vulnerable, and cargo can be lost. All transfers are one-off. No recurring routes.

**Moving HQ.** Host can voluntarily move HQ to any eligible owned airbase. Preview destination capacity, eligible stock, remaining flights and pending orders. Only one HQ is active. Keep friendly staging fields usable. Aircraft move by player ferry. Other goods arrive through physical transfers. Define the cutover for new orders. An existing delivery keeps its declared destination unless explicitly diverted. Losing the destination interrupts the move with a recoverable state. It never copies the old HQ.

**Opposition and information.** Reintroduce one independently measured simulation component at a time. Restrict activity to actual available game inventory and agreed entity limits. Enemy aircraft and weapons are finite, and the enemy may purchase replacements; exact economy rules remain open. Track observed information separately from hidden world state. Support delayed or unknown reports. Blue players have full current world visibility without reconnaissance prerequisites, but Commander does not display enemy aircraft or weapon stock. Red retains fog of war, memory and reactive in-game behaviour. Enemy patrols are regional and limited; aggression scales linearly with Blue territorial progress, increasing reaction speed; no live difficulty adjustment. Red ground reinforcement is abstract but finite. Enemy parked aircraft and ground units use unit-dependent distance streaming, with dormant records preserved in state; full player visibility does not require unit-level Commander map markers. Reuse audited legacy streaming and fleet logic. Record game entity creation, completion and disposal for any optional native effects. Unsupported features stay disabled. Never award outcomes through placeholder effects.

World time, date, season and weather persist across saves; they progress only during advancing hosted simulation under D04. Native restoration support must be verified.

No historical statistics dashboard. Keep only internal records needed for correct transactions, save recovery and diagnostics. Start or resume automatically using the fixed scenario and verified save; do not silently reset a corrupt save.
