# DCS-Stasi Syria · campaign development plan

Next mission design programme: [staged architecture and design gates](mission-next/README.md).

13 December 2026 · Planning revision 1 · Current playable test **Foundation 02** · Live slot result pending

Build a continuous cooperative war across Syria. A small group shares one finite fleet, one treasury and one movable headquarters. A single pilot can continue the same campaign alone. The world remembers what the group did and waits for someone to return.

## Where to start

| Reader | First stop | What to do with it |
|---|---|---|
| Host testing tonight | [Live run cards](live.md) | Use only the card matching the installed build. No additional install for 02. |
| Planning the next update | [Delivery sequence](roadmap.md) | Pick the next isolated change and its exit tests. |
| Deciding how the game should feel | [Campaign design](campaign.md) and [direction questions](decisions.md) | Check agreed rules before choosing defaults. |
| Implementing or reviewing code | [State and integration contracts](engineering.md) | Decide which component can commit a change and how it recovers. |
| Looking for a bug | [Test catalogue](tests.md) and [investigation](../investigation.md) | Choose a test ID and compare against a specific control. |
| Preparing a release | [Release procedure](release.md) and [run form](run-template.md) | Record evidence, limitations and rollback instructions. |

## Decisions that shape the whole project

1. Small-group co-op comes first. A single player can host, fly and use Commander without a second account or simultaneous action from another player.
2. There is no fixed victory ending; losing the last airbase is defeat. Changes in territory, supply and readiness create the next set of problems. Neither side should run out of meaningful decisions permanently.
3. The host runs multiplayer locally and shuts the server down between sessions. A restart must never turn a night away into hours of simulated war.
4. Running out of cash or losing the last owned airbase is defeat. No emergency loans, bailouts or routine free respawns.
5. Only the host commands. Friends have read-only views. Pilots use native ground crew for repair and rearm, or park, release and re-enter the aircraft.
6. Keep the [original campaign requirements](../DCS_Antistasi_Master_Development_Plan.txt) unless a later decision supersedes them. These choices supersede earlier open alternatives. Host updates now arrive by Git pull into the Missions folder. A ZIP is optional for distribution.

The original brief describes an older foundation. Its implementation notes are historical. [Architecture](../architecture.md), [run records](../../records/runs.csv) and the [release hashes](../../releases/SHA256SUMS) describe the current work. A planned feature or a named test has no pass status on its own.

## Current planning addendum — 14 December 2026

See [economy, logistics and equipment](economy-logistics-equipment.md) for the latest owner requirements, proposed shared supply model, catalogue and pending work. It supersedes conflicting older planning suggestions only where owner approval is recorded. The original build status below is historical; see release notes for actual implementation.

## Current AI design — 15 December 2026

See [Enemy AI and shared flight planning](enemy-ai-design.md) and decisions D131–D136 for the latest AI direction, including initiative, patrol rotation, dynamic tasking, AWACS, SA-5 and mission-aware waypoint planning. These are requirements and proposals, not implemented feature claims.

## Latest owner direction

See [D08–D67](decisions.md). Begin poorly equipped at one airbase; losing an aircraft removes that aircraft without an extra penalty. Expansion is entirely player-paced, with recurring base income for every captured site plus type-specific benefits. No generated missions. Blue has full visibility; Red retains memory and fog of war. Commander-led logistics is central. Opening fleet: 4 Su-25T, 4 A-10A, 2 Apache, 1 C-130. All five site types earn base income, oil fields pay extra and factories can discount weapons. Fuel is unlimited; enemy aircraft and weapons are finite. All equipment is purchasable immediately. Protected cargo suppliers and arriving purchased aircraft must physically land. Use sourced real-world prices before gameplay balancing; start with enough funds for ammunition and about two medium-quality aircraft. Income pays every ten simulation minutes. Show parked aircraft where capacity permits and reserve delivery stands; stock-only dynamic slots require a safe representation swap. HQ-only external procurement, three supplier flights per side, automatic internal air/ground transfers with truck fallback, finite but replenishable enemy stock, retained SAM equipment and defeat on last-airbase loss are agreed. Internal trucks are always available as temporary free carriers, and internal logistics is vulnerable. Enemy ownership is sparse outside airbases, enemy ground reinforcement is abstract, and enemy parked aircraft and ground units stream by unit-dependent distance. Regional patrols are limited; Red reactions accelerate with Blue territory. HQ moves if other airbases remain. World time and weather persist without offline progression. Commander is a simple square-cornered tabbed interface, with a zoomable clickable schematic site map. CTLD deployment is readily available; deployed ground units stay stationary and are controllable through Combined Arms. Captured equipment is immediately usable. Voluntary HQ moves are allowed. Internal transfers are one-off; no sales, setup wizard or historical statistics. Autosave every 60 advancing simulation seconds. Rayak is the provisional opening HQ (Foundation 02 reference); sparse non-airbase enemy holdings are geographically even. Hot starts are available. On airborne disconnect, attempt AI return or recover the surviving aircraft to HQ; confirmed losses remain permanent. Damage need not persist after safe parking and release. HQ loss relocates to the nearest friendly airbase. Friendly ground groups may sleep only far from both enemies and players. Aggression scales linearly with captured territory; no difficulty slider, enemy inventory display or purchase cooldown. Exact rates, price data, parking feasibility, ownership density, save storage and AI/streaming parameters remain open.

## What exists today

| Build | Purpose | What the evidence supports |
|---|---|---|
| 0.28b | Historical reference | One normal mission end at 143.551 model seconds. No purchase in that checkpoint. |
| 0.31x and diagnostic variants | Archived behaviour and comparison | Multiple crash signatures. Never use this as the stability control for a new feature. |
| 01 | Small Lua runtime on inherited map | The host reported about four minutes without a crash. Inherited objects remained. |
| 01a | Clean Syria observer control | Host reported no crash after the cleanup update. Exact build, duration and normal exit have not been independently verified. |
| 02 | One fixed Blue Su-25T client at Rayak | Offline checks for the packaged slot, roster transitions and timer passed. No observed multiplayer result yet. |

02 counts one session in an in-memory ledger. It has no reliable airborne loss accounting, durable save, physical fleet display, restore flow or connected Commander. It returns a missing owner after two valid samples. **Do not take this behaviour forward as a loss policy.** The 11 records in the ledger do not mean eleven slots are playable.

## Definition of the first playable campaign

A host starts a fresh campaign with modules the group owns. A pilot borrows an aircraft, returns it to a different friendly field and finds it there after a restart. Another player uses the same aircraft without duplication. The host authorises an order, watches physical delivery and checks the receipt against stock. A solo pilot can earn money without purchasing anything first. Everyone leaves and the war stops. On rejoining, the remaining delivery time, funds and location are intact. Loss of the last aircraft has a tested route back to play while an airbase remains; loss of the last airbase is terminal defeat.

This is the first end-to-end target. Full-map opposition, transport recovery, ground command and relocation then expand it. A clickable interface on its own satisfies none of these outcomes.

## Next three things to learn

- Can the real 02 seat cycle run past both historical failure windows with ordinary slot changes and a focus change?
- Can the mission distinguish a parked exit, a temporary roster gap and a real loss without keeping a stale DCS object?
- Can a single inert display be present without changing slot behaviour or duplicating a player aircraft?

Record a negative answer as a useful result. Keep an exact control available while investigating it.
