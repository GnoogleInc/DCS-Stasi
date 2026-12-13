# Foundation 05a

Close DCS, back up your campaign before migrating and run Start Stasi.cmd. Host the generated mission listed in Commander under **Next host**. Keep the launcher running. Wait for campaign readiness before joining.

## Supplier arrivals

Compact is the default for each mission. The scripted waypoint moves from 28 km to 16 km from Rayak with a lower target speed and a steeper requested descent towards the field. A short route or excessive terrain at the waypoint keeps the standard route. This checks one point only. DCS still selects the runway and controls final approach, including any extra circuit or go-around. Blue pilots can switch future dispatches using F10 → Other → Stasi | Toggle supplier approach. Flights in progress keep their route.

## Warehouse and saves

The Warehouse tab reports four configured native stock counts separately from cumulative receipts. On first import, 04a–04c saves start with configured stock plus completed paid deliveries. Previous ground crew usage was never recorded. Keep the old campaign backup for rollback with 04c. Version 3 checkpoints carry remaining quantities and preserve pending order details.

A new session reconciles these counts once, then reads them every ten simulation seconds and on save. Paid orders carry a bounded manifest. After parking and confirmed aircraft removal the mission adds stock and checks the result. Debug flights carry no stock. CTLD remains on the ledger only. A partial write can leave some items credited. Preserve dcs.log and the campaign files and inspect the order before any further action if review appears. Never repeat an uncertain order.

## Comparison and verification

The 0.31x src/mission/campaign/suppliers.lua unload and receipt flow informed the single completion check. The 03h and 04c foundation.lua routes and supplier tracking already use native Land and check parking. We kept these safeguards and the offshore spawn, changing only the intermediate waypoint for compact mode. The 04c ledger alone could not reflect consumption. The new depot limits native calls to four catalog entries from src/Commander/CampaignDefaults.json and avoids reapplying starting stock on each poll.

Rebuild from the repository root with python rebuild/build05a.py. Offline tests cover both routes, stock consumption, receipts, review, restore, controls, UI, bridge and launcher. Native DCS validation remains open.

For a live comparison, use a fresh test campaign. Check the logged approach mode and observe touchdown, taxi and parking. Confirm one paid delivery changes stock once and a debug flight leaves it alone. Compare with Standard on the next flight. Check that a ground crew deduction survives a confirmed 60-second save and rehost. Preserve logs before restarting if anything is uncertain.
