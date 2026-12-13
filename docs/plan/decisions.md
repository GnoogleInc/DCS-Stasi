# Direction register

[Plan index](README.md) · 13 December 2026

A decision is accepted only when the project owner chooses it. A suggested starting point below is safe to discuss, not consent. Keep the original entry and append a dated successor when changing a rule.

## Accepted this revision

| ID | Owner decision | Consequence | Tests |
|---|---|---|---|
| D01 | Small-group co-op that works solo | One person can run the meaningful loop without bought add-ons beyond the scenario requirements | PLAY-01, PLAY-02, PLAY-03 |
| D02 | Emergency loan with repayment | A last-aircraft loss must be recoverable without an unlimited free supply | LOAN-01 to LOAN-10 |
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

The owner left aircraft/equipment availability rules, logistics detail, total defeat handling and overall comparison to other games undecided. Previously agreed emergency loan principle (D02) remains on record, but do not treat its terms or the total-HQ-loss policy as resolved. Retain D01–D07 except where explicitly superseded above. Q16 is superseded as to income source, with rates still open.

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
| Q09 | Who qualifies for a rescue loan if an incompatible aircraft survives? | Use the configured group and physically accessible stock. Exclude merely busy slots. | A solo host must be able to recover. |
| Q10 | How large is a loan? | Fund the smallest compatible replacement shortfall only. | Prevents taking a loan for unrelated expansion. |
| Q11 | How quickly should debt be repaid? | Test 20% of eligible positive earnings, no interest, integer rounding with carry. | Compare affordable recovery against debt that never clears. |
| Q12 | What happens after losing a second financed aircraft? | Require an explicit host refinance and combine balances into a single agreement. | Avoids a dead campaign and unrecorded free replacements. |
| Q13 | Are routine field repairs free of cash charges? | Yes. Keep the native service flow and model only verified inventory changes. | Avoids an accidental new financial menu for pilots. |
| Q14 | What should a shipment lost because of a native pathing fault cost? | Hold for review, then refund documented technical failures once. | Genuine gameplay losses remain consequential. |
| Q15 | Should friends see exact balances and loan details? | Show shared readiness and available funds. Keep private audit data on the host. | Determines viewer payloads. |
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
