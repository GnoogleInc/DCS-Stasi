# Foundation 03h • Offshore deliveries and session Market

Run Start Stasi.cmd with DCS closed. Host DCS_Stasi_Foundation_03h.miz in local multiplayer and unpause. Keep Commander open for receipts. The 03g mission remains available for rollback.

## Transport

The shared supplier route in l10n/DEFAULT/foundation.lua now starts at 33.90° N, 35.30° E, west of Beirut, at 3,800 m MSL. DCS converts this to map coordinates and checks the water surface before spawn. The approach point is 28 km short of Rayak. The flight deadline includes distance and an allowance for landing and taxi. Both Market and Debug use this route. As in src/mission/campaign/suppliers.lua and 03g, the first waypoint applies SetInvisible and SetImmortal. It now applies SetUnlimitedFuel too. No new controller calls. Invisibility concerns AI detection. Human observers can still see aircraft.

## Market

Adapted the original freight, model definitions and aircraft collection browser from src/Commander/Commander.html. Reused exact item mapping and server validation conventions from src/Commander/CommanderServer.py with CampaignDefaults.json and WeaponCompatibility.json. The previous 03g read-only catalogue remains available as a reference. Only the eight configured cargo entries are priced for orders. The old full live warehouse catalogue is unavailable in this rebuild.

Session orders have a separate budget, local journal and order revision. No persistent campaign treasury or save changes. Only the active 03h host can submit. The host checks session, revision, hook freshness, price, capacity and balance. A C-130 carries 18 t and an IL-76MD carries 40 t in this game configuration. One supplier at a time. Rejection returns the reserved amount. A lost shipment costs the quoted amount. Missing receipts never grant stock. Read Orders for the outcome. Aircraft purchases use an immediate single-aircraft receipt at Rayak. Remote collection sites are unavailable. Freight appears only in Commander's session ledger after the mission confirms successful retirement following parking. Native ammunition and CTLD issue remain separate. No automatic restoration across mission restarts. The journal is in the host profile under StasiDebug. Do not replay uncertain commands.

## Checks

Run the Python scripts in tests named launcher03, debug_bridge, host_bridge, supplier03g and market_orders. The supplier03g regression now exercises the 03h mission. Verify the release digest using its .sha256 file.

In live DCS, confirm the offshore origin and heading, AI protection and constant fuel, mountain clearance, landing and retirement. Compare Orders with the mission log and check one Rayak aircraft receipt against available aircraft. Windows and live DCS checks remain outstanding.
