# Live run cards

[Plan index](README.md) · [Full catalogue](tests.md) · [Copyable run form](run-template.md)

## Run now · Foundation 02 · one person · ten unpaused minutes

**Purpose.** Establish whether a normal multiplayer seat cycle works on the same machine as the earlier crashes. This release is a parked test. It cannot yet save a campaign or determine the outcome of a flight.

1. Finish the prior mission before pulling. Use the already checked-out Missions folder. Host **releases/DCS_Stasi_Foundation_02.miz** in local multiplayer on Syria. No Commander, extra script installation or guest needed.
2. Unpause and confirm Foundation 02. Start in spectators. Check the opening 11/11 and revision 0 if visible. A missed banner can be checked against the log.
3. Select the **Blue Su-25T at Rayak**, AS-004. Stay parked. Expect 10/11 at revision 1. Use the radio menu under F10 Other for fleet status if available. No radio command is required in spectators.
4. Return to spectators for ten unpaused seconds. Expect 11/11 at revision 2. Rejoin that same seat. Expect 10/11 at revision 3. If a slot is absent or blocked, record the message and stop this case.
5. Stay parked through minute five. For the first comparison keep focus throughout. For a separate repeat, switch away for 20 seconds after minute five and return. Resume if paused. Do not count paused minutes.
6. Return to spectators for at least ten unpaused seconds. Expect 11/11 at revision 4. End normally at ten model minutes and wait for the menu. Then shut the local server down as usual.

Expected host markers in dcs.log include [STASI-02], ready, checkout, return and heartbeat. Look for the four transitions in order. A rapid re-entry can look continuous, which is why the waiting interval matters. If the counts are wrong, record the actual sequence even if DCS stayed open. Relevant cases are SLOT-01 through SLOT-04, CRASH-01 and CRASH-02.

**Reply in chat with** the build, roughly how many unpaused minutes, the counts you saw, whether you switched windows and how it ended. If something failed, include the last action and the log from that run if available. No need to fill out the full engineering form to give feedback.

## Comparison only · Foundation 01a

If 02 crashes, preserve its evidence first. With identical DCS settings host releases/DCS_Stasi_Foundation_01a.miz. Stay in spectators, unpause, check for the clean map and remain for ten model minutes. Mirror the same focus timing. End normally. This isolates the clean observer baseline. It does not separate the new slot definition from the roster script.

## Optional current check · two people

Use a fresh 02 session with the host and a friend. Both attempt the same single slot. Record who entered and the count. The occupant releases it and waits ten unpaused seconds. The other person joins. Expect a single occupied serial throughout each occupied period. Both leave the slot before the host ends the mission. A guest leaving must not close the host session.

## Future cards · wait for the matching release

| Card | Setup and actions | Evidence needed |
|---|---|---|
| 02 lifecycle | One verified safe park, one touch-and-go, then one guest disconnect on separate runs | Serial, location, occupancy and reason for each release or hold |
| 03 display | Start with no pilot. Inspect a single display. Join a separate slot. On a later handoff build take the matching serial and release it. | Object counts before and after each action, collision or placement problems and frame times |
| 04 local save | Save a known balance, aircraft at a second field and a pending timer. End normally. Close the local server. Resume later. | Before and after revision, remaining model seconds, serial locations and unchanged balance |
| 04 recovery | Use a disposable copy with a missing latest generation, then a partial journal tail | Old valid generation selected, warning and exactly one application of valid receipts |
| 05 ground crew | Stay seated for native service. Park, leave and re-enter. Repeat with a friend taking the released seat. | Same serial, verified stock changes and no external maintenance requirement |
| 05 host and viewer | Host opens two tabs and a friend opens the viewer. Attempt one affordable order twice. | One debit, viewer cannot submit, no concealed information in viewer data |
| 05 supplier | Follow one ordinary delivery from purchase to departure. Repeat with an interrupted delivery. | Arrival alone never grants stock. Quantity credited matches unloaded quantity. |
| 05 loan | In a test campaign exhaust usable aircraft and available cash. Accept once, collect and earn. Restart. | One recovery purchase and exact outstanding balance after repayment |
| 06 transport | Load owned goods, unload part and interrupt the journey. Resume from the saved state. | Origin, destination, remaining cargo and losses sum correctly |
| 06 HQ | Move HQ with two aircraft and an outstanding delivery. Ferry one aircraft only. | One current HQ, two real aircraft locations and an explicit shipment destination |
| Endurance | Two-hour run with ordinary joins, focus changes, activity and a normal stop. Repeat across evenings. | No unexplained exit, active-time drift, leaked ownership or duplicate receipts |

## What to preserve immediately after a failure

- Before starting another mission, copy the relevant dcs.log and any matching archived log or DCS crash bundle to a separate private folder. On a typical Windows host start under the active Saved Games DCS profile's Logs directory. Use the actual profile if its name differs.
- If another mission already ran, retain both current and previous logs. Match mission name, startup marker and time. An archive can contain more than one mission. Do not discard an earlier crash because the next mission closed normally.
- Write down whether the process vanished, froze, returned to the menu, disconnected only a guest or stayed open with wrong campaign state. Record the last visible action, focus state and approximate time.
- No crash dialog is required to report a failure. Do not install another monitor just for the initial check. Keep personal details out of Git. A missing dump leaves the cause open.
