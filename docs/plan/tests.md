# Regression catalogue

[Plan index](README.md) · [Run procedure](live.md) · [Result form](run-template.md)

219 planned checks. This is a specification, not a list of passes or automated scripts. Cases apply only when the named feature exists. For the current release use the Foundation 02 card. Keep historical results in records and attach test IDs to future evidence.

| Mode | Environment |
|---|---|
| O | Offline fixture, code inspection or package comparison |
| H | DCS hosted locally, one person |
| M | Host plus at least one additional participant unless a distinct viewer profile is specified |
| R | Recovery or evidence review using copies only. Never damage a real save. |

Start each independent scenario from a known clean fixture unless the case explicitly continues a sequence. Record the version, inputs, model time, actual result and evidence. Use PASS, FAIL, BLOCKED, INCONCLUSIVE or NOT RUN. Never count a skipped or unavailable feature as passing. Numeric examples for unconfirmed policy test the proposed rule only.

[BUILD](#build) · [BASE](#base) · [CRASH](#crash) · [SLOT](#slot) · [LIFE](#life) · [CREW](#crew) · [RAMP](#ramp) · [SETUP](#setup) · [TIME](#time) · [SAVE](#save) · [WEB](#web) · [STOCK](#stock) · [ORDER](#order) · [SHIP](#ship) · [LOAN](#loan) · [MAP](#map) · [CARGO](#cargo) · [RAID](#raid) · [GROUND](#ground) · [MOVE](#move) · [HQ](#hq) · [WAR](#war) · [PLAY](#play) · [PERF](#perf) · [LONG](#long)

## BUILD

Packaging and pull updates

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| BUILD-01 | O | Build 01a and 02 twice in identical clean environments | Repeat hashes match each other and the published manifest |
| BUILD-02 | O | Read every archive member and inspect the startup action, editor rule and resource map | No CRC errors, missing scripts, stale keys or duplicate startup |
| BUILD-03 | O | Compare 02 against 01a by unpacked filename and content | Only mission, dictionary and foundation.lua change |
| BUILD-04 | H | Pull with DCS closed and host the new MIZ directly from the checkout | Version banner and chosen filename agree, previous build remains selectable |
| BUILD-05 | H | Use a checkout path with spaces and a non-default Windows profile | No hard-coded user folder or extra unpack step |
| BUILD-06 | R | Update a checkout containing a disposable private campaign, then select the prior MIZ | Local data survives and an incompatible save is left untouched |
| BUILD-07 | O | Alter the pinned template shape in a disposable fixture | Build fails with an explicit mismatch instead of deleting unrelated content |
| BUILD-08 | O | Compare the full legacy build against its imported parity file when touching shared packaging | Every expected legacy member is accounted for or the intentional change is documented |

## BASE

Observer control

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| BASE-01 | H | Host 01a, unpause and wait for the opening status | Correct version, Rayak, 11/11 and opening balance appear |
| BASE-02 | H | Inspect the former offshore cargo location and map overview | No inherited cargo, deck crew, vehicle groups or old zones |
| BASE-03 | H | Stay in spectators for ten unpaused minutes with no window switch | Heartbeats continue beyond 126, 135 and 255 model seconds |
| BASE-04 | H | Repeat the same run with a 20 second focus change at minute three | Return is responsive and unpaused time is measured separately |
| BASE-05 | H | End normally, return to the menu and reload the same mission | One new runtime and no duplicate callbacks from the previous one |
| BASE-06 | O | Inspect all airport records and every coalition category in 01a | 224 airport records, no dynamic spawning or cargo and zero placed groups |

## CRASH

Failure isolation

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| CRASH-01 | H | Compare observer and occupied sessions with identical profile and camera settings | Outcome identifies the exact build and role for each run |
| CRASH-02 | H | Run with no Alt+Tab, then switch focus before and after the suspect window in separate runs | Capture both transition times and the process outcome without assuming causation |
| CRASH-03 | H | Repeat the successful session at normal speed with no external Commander | No dependency on a hidden companion or earlier process |
| CRASH-04 | R | Read a historical log containing an ended mission and a later crash | Two outcomes retained, first end confirmed by mission-end plus idle |
| CRASH-05 | R | Inspect a silent exit with no crash archive | Record last model time and available process evidence, leave unknown cause open |
| CRASH-06 | R | Feed the evidence reader missing, duplicate, corrupt and truncated checkpoint fragments | Reject ambiguous or incomplete data and never infer a clean exit from a checksum |
| CRASH-07 | H | Compare one-change diagnostic builds around 135 and 255 seconds with identical player actions | Last completed operation and missing completion recorded separately |
| CRASH-08 | H | Compare minimal and verbose traces on the same candidate | Measure overhead and preserve failures that disappear under tracing |

## SLOT

Fixed client sessions

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| SLOT-01 | H | Host 02 and enter the Blue Rayak Su-25T from spectators | One usable client, 10/11 available and revision 1 |
| SLOT-02 | H | Remain parked for five minutes and query fleet status repeatedly | Same serial and revision, no recurring checkout |
| SLOT-03 | H | Return to spectators for ten unpaused seconds | Single return, 11/11 and revision 2 in the host log |
| SLOT-04 | H | Rejoin and release once more | 10/11 at revision 3 and 11/11 at revision 4 |
| SLOT-05 | H | Use a very fast seat exit and re-entry | Either one continuous session or one clean pair, no leaked reservation |
| SLOT-06 | M | Have two pilots select the only available seat at the same time | One occupant and one debit, other pilot gets no duplicate serial |
| SLOT-07 | M | First pilot leaves and another takes the seat | Old reservation clears once, current holder survives a delayed old exit |
| SLOT-08 | O | Inject a missing roster, a single empty sample and two matching units | Do not return a valid aircraft on any ambiguous read |
| SLOT-09 | M | Join after the host has already occupied the slot | Late client sees current count and cannot trigger initial grants |
| SLOT-10 | M | Use two similar display names and a reconnect with a reused unit ID | Session generations remain distinct and no private identity enters shared logs |
| SLOT-11 | M | Add and remove a second crew member on a supported later profile | One airframe reservation throughout, pilot change follows documented policy |
| SLOT-12 | H | Cancel a role selection before spawning | No checkout or dangling reservation |

## LIFE

Airframe identity and outcomes

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| LIFE-01 | O | Replay a checkout request, then change its serial under the same request ID | First result is stable and altered replay is rejected |
| LIFE-02 | O | Return from the wrong pilot and retry a stale revision | Reject both without changing balance or fleet |
| LIFE-03 | H | Observe a takeoff followed by a brief runway contact | No parked availability or base reassignment |
| LIFE-04 | H | Park at a different eligible field and release | Same serial appears only at the new field |
| LIFE-05 | H | End a flight at an ineligible field | Last known location retained, no automatic transfer to HQ |
| LIFE-06 | M | Disconnect while airborne and reconnect during the agreed window | One held serial, no replacement or second active instance |
| LIFE-07 | R | Restart with an unresolved missing pilot | Airframe remains held or resolved from evidence, never freely regenerated |
| LIFE-08 | H | Observe a confirmed loss followed by a late leave event | One terminal loss and no returned serial |
| LIFE-09 | H | Remove a parked representation through a confirmed in-game loss | Underlying serial is unavailable after refresh and restart |
| LIFE-10 | O | Feed a loss and a return in reversed order for the same generation | Terminal confirmed loss wins without affecting another generation |
| LIFE-11 | H | Try to select a type with zero serviceable aircraft | Entry is prevented or capability gap blocks release |

## CREW

Ground crew and parked re-entry

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| CREW-01 | H | Stay in the aircraft and use native ground crew service | Service works without a website, host approval or second repair timer |
| CREW-02 | H | Complete native rearm and inspect the local inventory change | One verified stock change and no duplicate campaign debit |
| CREW-03 | H | Cancel a service request before completion | Only confirmed native changes are recorded |
| CREW-04 | H | Park, release, select the same available serial and enter again | No new serial, free stock, forced external maintenance or cash charge |
| CREW-05 | M | Release an aircraft and let a friend take it | Original pilot sees current availability and cannot reclaim it while occupied |
| CREW-06 | R | Close the session during servicing and restore | Last confirmed condition retained, uncertain service clearly marked |
| CREW-07 | H | Request service with insufficient local inventory | Unavailable items are explained and counts remain nonnegative |
| CREW-08 | H | Change site eligibility during an outstanding service | No receipt for an unconfirmed service, discrepancy remains visible |

## RAMP

Physical fleet display

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| RAMP-01 | H | Compare 02 with a single inert object on an independent stand | One extra object, original seat remains usable |
| RAMP-02 | H | Observe the new display for ten minutes without selecting a slot | Object count stays fixed, no repeated native creation |
| RAMP-03 | H | Take over a serial with a parked display | Display clears before playable representation becomes usable |
| RAMP-04 | H | Cancel entry after the display was removed | One confirmed display restored or one pending reconciliation |
| RAMP-05 | H | Block a chosen stand and try another eligible location | No overlap, water placement or silent move to another base |
| RAMP-06 | O | Exceed compatible stand capacity for a fresh campaign | Validation identifies the shortage before creating the world |
| RAMP-07 | M | Two clients request the same stand on one revision | Single claim, rejected request has no physical effect |
| RAMP-08 | H | Mix supported large, small and rotary aircraft at a validated site | Correct compatible placement and usable adjacent slots |
| RAMP-09 | R | Reload with a parked object already matched to a serial | No second object and no stale handle reuse |
| RAMP-10 | H | If needed compare static and uncontrolled displays as separate builds | Record frame time, path warnings, counts, slot outcomes and crashes independently |
| RAMP-11 | H | Cycle checkout and return ten times | No duplicate IDs, cumulative stand blockage or growth in idle callbacks |

## SETUP

Campaign creation

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| SETUP-01 | O | Provide negative quantities, fractional counts, invalid model and duplicate site keys | Field-specific failures before any save is published |
| SETUP-02 | H | Select a solo preset with only the supported free client on Syria | One reachable activity and compatible replacement route |
| SETUP-03 | H | Select a mixed-module preset missing a declared dependency | Preview identifies unsupported entries before starting |
| SETUP-04 | O | Create a world with no HQ or two active HQs | Configuration is rejected |
| SETUP-05 | R | Edit the starting preset after a save exists | Resume preserves saved fleet and balance |
| SETUP-06 | R | Interrupt new campaign creation and retry the same operation | One campaign identity and one opening grant |
| SETUP-07 | H | Use a missing supplier field or unsupported departure point | Clear preflight warning and no unrecoverable start |

## TIME

Local sessions and offline time

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| TIME-01 | H | Run five model minutes and pause DCS for two wall minutes | Timers advance only by active model time |
| TIME-02 | H | Move between spectators and a slot while hosting | No automatic shutdown, reset or presence-driven pause |
| TIME-03 | M | Last guest leaves while host continues | Local mission continues under host control |
| TIME-04 | R | Close normally, leave the server off and resume later | No passive income, interest or completed jobs while off |
| TIME-05 | R | Restore a delivery with 90 model seconds remaining after a day away | Same remaining duration subject only to documented checkpoint precision |
| TIME-06 | R | Restart a mission with the model clock reset to zero | New time origin, no negative durations or catch-up burst |
| TIME-07 | O | Simulate wall-clock jumps, time-zone and daylight-saving changes | Identical campaign result for identical model-time inputs |
| TIME-08 | R | Leave the browser open after server shutdown | Stale status, no simulation or accepted mutations |
| TIME-09 | R | Stop and start three separate evenings with pending work | Accumulated active duration equals the sessions only |
| TIME-10 | R | Close without the final callback in a disposable run | Last verified revision and journal recover without offline progression |

## SAVE

Persistence, recovery and migration

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| SAVE-01 | O | Round-trip all primitive record types and check invariants | Equivalent canonical state with no native handles |
| SAVE-02 | R | Write a new snapshot with one incomplete final chunk | Previous valid generation is still selectable |
| SAVE-03 | R | Corrupt the newest snapshot in a disposable copy | Fallback and replay explained, damaged copy preserved |
| SAVE-04 | R | Mark both generations invalid | No silent fresh campaign and backup preview offered |
| SAVE-05 | R | Append a partial journal entry after a complete receipt | Committed prefix replayed once, incomplete tail reported |
| SAVE-06 | R | Submit an already applied request after restoring | Original outcome returned with no extra effect |
| SAVE-07 | R | Stop after durable intent but before physical confirmation | Pending item reconciles or remains explicitly held |
| SAVE-08 | R | Stop after physical effect but before acknowledgement | Check existing outcome before any repeat |
| SAVE-09 | R | Use a read-only test directory or simulated write failure | Visible failure blocks risky new operations, old save remains valid |
| SAVE-10 | R | Open an unsupported newer schema with an older build | Reject read-write access without touching source data |
| SAVE-11 | R | Migrate a copied prior version twice | One migration receipt, conserved assets and untouched original |
| SAVE-12 | R | Restore a backup to a new profile path | No dependency on the original absolute path or stale credentials |
| SAVE-13 | R | Copy a receipt from a different campaign or stale session | Reject cross-campaign data and record reason |
| SAVE-14 | R | Reload during a pending reservation, shipment, loan and site transition | Each subsystem reconciles before normal writes resume |
| SAVE-15 | R | Confirm a save, then close and resume from the host menu | Revision, HQ, treasury, debt and serials agree with the saved report |

## WEB

Host authority and viewer experience

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| WEB-01 | H | Open the host dashboard with the matching session | Revision, age, selected campaign and connection state are accurate |
| WEB-02 | M | Open a friend view on a second device or isolated viewer profile | Approved fields visible, no host actions or private records |
| WEB-03 | O | Submit every mutation as a viewer directly to the service | All rejected server-side, no state change |
| WEB-04 | O | Submit a forged role, price, negative amount and unknown item | Authority and prices come from validated local data |
| WEB-05 | H | Submit the same purchase from two tabs with funds for one | One commitment, one intelligible conflict |
| WEB-06 | H | Close the host tab after submit and reopen it | Same pending receipt or final result visible |
| WEB-07 | H | Disconnect the bridge while a page is open | Clearly stale information, no new write accepted |
| WEB-08 | R | Submit from a tab belonging to a previous campaign epoch | Reject and request a fresh view |
| WEB-09 | O | Inspect raw viewer responses for hidden sites, host metadata, local paths and secrets | Sensitive information absent from the response |
| WEB-10 | H | Check keyboard navigation, small window and long names across all views | Controls readable, destructive actions clear, errors actionable |
| WEB-11 | O | Submit over-limit, malformed or unsupported commands | Bounded rejection with no script execution or file access |
| WEB-12 | M | Keep an ordinary pilot flying with no active web page | Owned stock and accepted work remain usable |

## STOCK

Native inventory

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| STOCK-01 | H | Record initial stock and compare to configured quantities | Confirmed units and scopes for each item |
| STOCK-02 | H | Issue the final available item then retry | Zero remaining, no negative or automatic refill |
| STOCK-03 | M | Request the same last item through two supported interfaces | At most one confirmed issue |
| STOCK-04 | H | Complete native fuel service at an eligible field | Actual consumption reconciled, unlimited defaults explicitly excluded from finite-stock release |
| STOCK-05 | R | Restore after consumption at two different fields | Local balances conserved separately |
| STOCK-06 | O | Simulate a discrepancy between native count and recorded count | Conflicting issue blocked with a visible reason |
| STOCK-07 | H | Receive stock at one field while another has a shortage | Only intended field changes |
| STOCK-08 | O | Map an unknown item or incompatible module to an inventory line | Quarantine the discrepancy, never substitute a different item |

## ORDER

Purchasing and finance

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| ORDER-01 | O | Buy at exact available balance | One accepted debit, no negative balance |
| ORDER-02 | O | Try one unit over available funds including reserved funds | Clear rejection and no partial mutation |
| ORDER-03 | O | Submit duplicate IDs with same and different payloads | Same receipt for identical retry, conflict for changed input |
| ORDER-04 | H | Change the quote revision before submitting | Stale quote requires reconfirmation |
| ORDER-05 | H | Cancel before dispatch then repeat cancellation | Reservation or payment released once |
| ORDER-06 | H | Request cancellation after committed departure | Documented in-flight rule applies with no double refund |
| ORDER-07 | R | Close after accepting the purchase but before browser acknowledgement | Single durable order visible on resume |
| ORDER-08 | O | Reconcile journal against opening cash, posted credits, debits and reservations | Balance and available funds exactly match independent calculation |
| ORDER-09 | O | Check ordinary pilot menus including CTLD | No purchase, sale, borrowing or other monetary mutation |

## SHIP

Physical supply and aircraft collection

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| SHIP-01 | H | Order one item with a clear receiving stand | One physical supplier, no available stock before confirmed unload |
| SHIP-02 | H | Wait through arrival, unloading and departure | One line receipt and released supplier capacity after departure |
| SHIP-03 | H | Observe a carrier passing near the destination without unloading | No delivery based on proximity or elapsed time |
| SHIP-04 | H | Block the destination temporarily | Queue, hold or approved diversion visible without phantom credit |
| SHIP-05 | H | Lose a shipment before unloading in a disposable game scenario | Undelivered quantity lost with no routine refund |
| SHIP-06 | O | Confirm six of ten items then report loss twice | Six credited, four lost and one original debit |
| SHIP-07 | O | Simulate a verified technical failure before any physical delivery | Single documented reversal, no reward or inventory |
| SHIP-08 | H | Queue one more order than the configured transport cap | Excess work stays queued and dispatches when capacity frees |
| SHIP-09 | R | Restart at queued, dispatched, airborne, arrived, unloading and departed states separately | One carrier or pending record per order and no repeated receipt |
| SHIP-10 | H | Change HQ while a shipment is airborne | Original destination retained until an explicit valid diversion |
| SHIP-11 | H | Purchase a flyable aircraft and check HQ before ferry | One supplier-side serial, no free aircraft at HQ |
| SHIP-12 | M | Two pilots attempt collection of the same purchased serial | One accepted pilot and one eventual destination record |
| SHIP-13 | H | Inspect supplier aircraft and operational player roles | Logistics carriers cannot be claimed as player stock |

## LOAN

Emergency borrowing

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| LOAN-01 | H | Lose the last usable aircraft with insufficient cash | Host can reach an offer from outside a cockpit |
| LOAN-02 | O | Occupy all seats temporarily with healthy aircraft | No permanent-loss loan is generated |
| LOAN-03 | O | Leave only an incompatible or unreachable serial | Eligibility uses agreed group rules and explains result |
| LOAN-04 | O | Quote 100000 cost with 30000 available in a fixture | Proposed shortfall model offers 70000 and shows terms |
| LOAN-05 | H | Accept from two host tabs and replay after restart | One linked acquisition, one debt and no loose extra cash |
| LOAN-06 | O | Apply 10000 eligible earnings against 70000 debt at a test rate of 20 percent | 8000 net, 2000 repaid, 68000 remaining |
| LOAN-07 | O | Repeat the same earning and then post a refund | No second deduction or repayment from refund |
| LOAN-08 | O | Apply the same rate when only 500 debt remains | 9500 net, zero debt, no negative remainder |
| LOAN-09 | R | Restore an unpaid loan after a week offline then simulate a technical order reversal | No offline accrual, linked unpaid draw and contribution reconciled once |
| LOAN-10 | H | Lose the financed replacement before paying off the first agreement | Debt survives, host sees a bounded recovery path and no unlimited grant |
| LOAN-11 | O | Compare a series of tiny payments with a single equivalent payment | Agreed rounding and carry applied deterministically |
| LOAN-12 | M | Viewer tries accepting, refinancing or forgiving a loan | Host-only enforcement and unchanged balance |

## MAP

Territory and map data

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| MAP-01 | O | Import the historical 201-site catalogue and compare stable keys and coordinates | Every retained, changed or retired site explained |
| MAP-02 | H | Inspect sample coastal, inland, border and neutral locations | No misplaced objects, inherited clutter or incorrect ownership |
| MAP-03 | H | Fly across a site without eligible ground presence | No control transfer |
| MAP-04 | H | Interrupt a valid hold before completion | Progress follows the configured hold rule and no premature payout |
| MAP-05 | R | Save a contested site and resume later | Controller, remaining progress and survivors match |
| MAP-06 | H | Change control twice and replay the original event | No duplicate original credit or regenerated stock |
| MAP-07 | M | View an unobserved location through the map and viewer | Unknown or aged intelligence, no hidden current data |

## CARGO

Owned equipment and manifests

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| CARGO-01 | H | Issue an owned crate from in-game menus with Commander closed | One reservation, one confirmed issue, no additional spending |
| CARGO-02 | O | Force a crate creation failure before confirmation | Reservation released once, stock intact |
| CARGO-03 | H | Load via CTLD and inspect native cargo view on a supported module | One holder, no second inventory |
| CARGO-04 | H | Exceed capacity or request an incompatible item | Rejection before transfer with useful explanation |
| CARGO-05 | M | Two crews attempt the same load | Single manifest holder and clear rejection for the other |
| CARGO-06 | H | Unload, unpack and repeat the old action | One deployed group or receipt only |
| CARGO-07 | R | Restart with cargo issued, loaded and partially unloaded in separate saves | Each surviving item has exactly one location |
| CARGO-08 | H | Lose a carrier after a partial unload | Only remaining cargo lost, previously received items intact |
| CARGO-09 | H | Use a pilot profile without the optional cargo module | Other jobs and ordinary supplier deliveries still work |

## RAID

Recovery and exports

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| RAID-01 | H | Attempt collection before a qualifying objective | No unrestricted access to hostile inventory |
| RAID-02 | M | Complete a valid recovery job with two crews claiming the same finite source | Source decreases once and ownership stays independent of capture |
| RAID-03 | H | Return recovered incompatible equipment to permitted storage | Recorded as incompatible, no immediate spendable credit |
| RAID-04 | H | Cancel a proposed export before pickup | Stock returns once and no payment |
| RAID-05 | H | Complete physical pickup and verified departure | Single export payment only after completion |
| RAID-06 | R | Reload between loading and departure, then report loss | No payment or phantom stock return |

## GROUND

Groups and orders

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| GROUND-01 | H | Form a group from available members and request them again | Members belong to one group only |
| GROUND-02 | H | Submit an allowed group order and inspect its progress | Pending, accepted, active and terminal states reflect real observations |
| GROUND-03 | O | Submit a task for an unavailable member or invalid location | Reject before dispatch |
| GROUND-04 | R | Resume a partially depleted group | Only survivors restored in the recorded area |
| GROUND-05 | M | Test with no Combined Arms owner and a friend viewer | Host can use ordinary group controls, viewer cannot issue orders |
| GROUND-06 | H | Observe friendly activity during an extended idle period with mission running | No automatic friendly combat aviation or unapproved strategic expansion |

## MOVE

Redistribution

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| MOVE-01 | H | Send a one-off transfer between eligible friendly locations | Origin reduced once, cargo in transit, destination credited on arrival |
| MOVE-02 | H | Interrupt a route and resume movement | No duplicate group or stock |
| MOVE-03 | O | Lose one carrier out of several | Only its manifest is lost |
| MOVE-04 | H | Enable a recurring route then reach the stock floor | No further departures below the agreed floor |
| MOVE-05 | H | Withdraw approval during an active journey | Existing manifest resolved, no unapproved repeat or commercial income |
| MOVE-06 | R | Restart with one route waiting and another moving | Correct positions or documented recovery states and single active task |

## HQ

Relocation

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| HQ-01 | H | Preview a destination with insufficient stands or storage | Capacity warnings and no silent relocation |
| HQ-02 | H | Start a valid move with assets still at the original field | Exactly one designated HQ and explicit pending transfers |
| HQ-03 | M | Ferry one aircraft and leave another behind | Both appear only at their real bases |
| HQ-04 | H | Move physical supplies separately from changing HQ designation | No duplication or relocation by flag alone |
| HQ-05 | R | Restart before and after cutover | One HQ and stable destination on each outstanding order |
| HQ-06 | H | Lose the destination partway through the move | Recoverable interruption, retained asset locations and clear host choices |
| HQ-07 | H | Lose the last HQ and compatible aircraft with zero cash | Host can enter an explicit recovery flow without an existing cockpit |

## WAR

Continuous objectives and game world

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| WAR-01 | H | Start a weak new campaign and review first activities | Useful solo work and no unavoidable immediate collapse |
| WAR-02 | M | Share a job and replay completion with overlapping participants | One agreed faction reward, no extra credit from duplicate events |
| WAR-03 | H | Abandon an objective or let the site change ownership first | Offer expires or adapts without stale payout |
| WAR-04 | O | Load a fixture with almost all territory controlled by players | New meaningful work, no forced ending or silent ownership reset |
| WAR-05 | O | Load the opposite extreme with one accessible recovery route | Faction can recover and campaign history remains |
| WAR-06 | O | Exhaust a source inventory and advance active time | No unrecorded regeneration of depleted groups or goods |
| WAR-07 | H | Compare low and high configured activity at the same world state | Measurable difference within population limits and no prohibited friendly roles |
| WAR-08 | H | Inspect optional native game effects through their lifecycle | Only supported in-game entities counted, caps respected and no synthetic outcomes |
| WAR-09 | O | Attempt reward replay, friendly loss credit and unverified completion | No invalid reward or debt repayment |
| WAR-10 | R | Restart with jobs accepted, abandoned and completed | Assignment, remaining duration and receipts survive exactly |

## PLAY

End-to-end scenarios

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| PLAY-01 | H | Solo host starts with one compatible client, accepts a short job, returns and reviews funds | One person can complete and understand the loop without paid role dependencies |
| PLAY-02 | M | Two friends join with different modules and swap roles after parking | Shared fleet and funds consistent across participants |
| PLAY-03 | M | One late friend joins as a viewer while host continues flying | Current briefing and permitted information, no authority leak |
| PLAY-04 | H | Host orders a replacement, receives stock, ferries an aircraft and services it | Physical and financial records agree at every step |
| PLAY-05 | R | Close a session with pending debt and deliveries, pull a compatible update and resume | Campaign continues without lost work, surprise defaults or offline progress |

## PERF

Performance and limits

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| PERF-01 | H | Collect three comparable 01a and 02 runs on the same machine | Baseline distributions include model time, frame times, memory and longest hitch |
| PERF-02 | H | Add one display, then more compatible displays in separate builds | Cost per increment measured, idle count stable |
| PERF-03 | M | Compare one, two and four pilots at matched settings where available | Report actual participants and separate host and client observations |
| PERF-04 | H | Load all known site records without materialising their inventory | Idle update cost and active entities remain bounded |
| PERF-05 | O | Saturate each work queue and then remove excess input | Safety-critical work completes, queue drains and old work does not starve |
| PERF-06 | H | Save during an active delivery and repeated viewer refresh | Save latency, hitch and update age measured, no duplicate effect |
| PERF-07 | R | Restore a large valid campaign twice | Restore latency measured and no growth in duplicates |
| PERF-08 | H | Compare ordinary logging with diagnostic verbosity | Record trace cost, file growth and any changed failure timing |

## LONG

Long-running reliability

| ID | Mode | Setup and action | Expected result |
|---|---|---|---|
| LONG-01 | H | Run a two-hour local session with periodic seat cycles, focus changes and completed work | No unexplained exit, stuck reservations or unbounded entity growth |
| LONG-02 | M | Repeat with guest joins, departures and spectator time | No lost shared state or duplicated pilot ownership |
| LONG-03 | R | Play across five shutdown and resume cycles including a compatible update | All balances, serials, active time and pending orders reconcile |
| LONG-04 | O | Advance a long synthetic campaign through both control extremes and repeated emergency credit | No terminal deadlock, infinite balance, negative inventory or implicit reset |
| LONG-05 | R | Restore a verified older backup into a separate campaign copy | Recovery is explainable and the newer original remains intact |
