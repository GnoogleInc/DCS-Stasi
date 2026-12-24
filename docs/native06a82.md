# Foundation 06a82 · Syria

Run `Start Stasi.cmd` and host the generated mission listed in Commander. This release starts a new campaign and leaves the earlier save folders intact.

## Rescue a pilot

An occupied Blue aircraft ejecting outside friendly territory creates a rescue marker at the ejection point. Select the pilot under Overview or on the map, or use the coalition F10 marker. Hold a helicopter within 100 m and below 30 m above the terrain for 15 seconds. Wait for the boarding message, then land and stop inside a Blue airbase or within 250 m of a live FARP. The next checkpoint credits $5,000 once. Aircraft losses still count.

Up to 12 rescues can run at once. Each has one campaign hour including the trip home. Rescues use markers. They do not simulate parachute drift or infantry. If the helicopter disappears or the mission restarts, the passenger becomes available for pickup at the last recorded position.

## Keep a FARP supplied

Select a live Blue FARP on the Commander map and enable automatic resupply. The default is off. Below 500 points, a UH-1H can take 250 points from Rayak. Dispatch rotates between eligible FARPs, with one flight at a time and at least ten campaign minutes between successful launches. Disabling the service lets the current trip finish.

A successful spawn debits HQ stock. A stationary arrival within 350 m credits the FARP if it has capacity. A destroyed helicopter, lost destination or one-hour timeout loses the shipment. Rehosting resumes the paid flight from the saved position. Each dispatch uses one of the shared 512 transport records. A failed spawn leaves the stock untouched. Manual CTLD cargo remains available.

## Damage and recovery

| Event | Downtime | Repair bill | Campaign effect |
|---|---:|---:|---|
| Observed bomb impact on a runway | 15 min | $20,000 | Red avoids the field for launches and returns. Rayak pauses new aircraft orders. |
| Destroyed Stasi warehouse | 20 min | $10,000 | Pauses local deployment, charter departures and Red launches. Rayak also pauses new supply orders and cargo loading. |
| Destroyed production asset | 30 min | $15,000 | Suspends the existing oil or factory benefit. |

The owner at the time of damage pays. Repairs finish on the campaign clock even at zero cash. Unpaid bills carry forward behind committed orders. Commander shows repair timers and outstanding charges. Existing purchases continue.

The mission places a separate warehouse near occupied airbases when a player approaches within 30 km and a clear position is available. Runway detection checks bomb hits or disappearance shortly after observing a bomb low over a native runway rectangle. It can miss impacts or count low detonations. Closures apply to the whole airbase in Stasi. Native terrain, ATC, DCS stores and player slots remain unchanged.

After three confirmed Red aircraft losses within ten minutes, Red pauses new strike and bomber launches for ten minutes. Reserve purchases focus on fighters, transports, reconnaissance and AWACS. Operating bases remain eligible during other fields' repairs. Blue SAM sites suggest intercepts for already reported aircraft within 40 km. Ordinary sites use 20 km. No additional contacts are revealed.

## Live checks still needed

1. Test a runway hit and a miss, then verify the timer, order restrictions and one charge after rehosting.
2. Destroy a warehouse, verify the local restrictions, then watch for a replacement after repair.
3. Enable two low-stock FARPs, restart with a helicopter airborne, then compare HQ and destination balances after delivery and loss.
4. Test an ejection with a second player, boarding, disconnect, recovery and expiry. Check both F10 and Commander.
5. Confirm Red diversions, defensive sorties and the return of strike launches after the regroup period.

Offline checks cover the generated host, Lua 5.1 compilation, mocked native events, ledger validation, save and reload, and Commander rendering. DCS multiplayer behaviour remains unverified.
