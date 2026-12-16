# Commander UI refresh (03d, no mission change)

References inspected before implementation: `src/Commander/Commander.html` (header metrics, navigation, aircraft name catalogue, market browsing, compatibility filters and SVG site map), `src/Commander/CampaignDefaults.json` and `src/Commander/WeaponCompatibility.json`. Retain the older useful tabbed structure, colours, catalogue names and aircraft/weapon matching rather than the previous one-page diagnostic. Apply the owner's square-cornered appearance, no exports and no historical statistics.

`rebuild/Commander.html` is the new external HTML served by the existing localhost-only `rebuild/commander03.py`. Overview and Aircraft display actual session stock and aggregate ramp, occupied, held and lost values from the existing bridge. Market provides searchable aircraft, partial legacy weapon compatibility (183 mapped entries), and equipment reference tables. Old prices are explicitly labelled legacy placeholders. Only the reported HQ appears on the clickable zoomable schematic map; no invented territory, enemy inventory or positions. Orders, Treasury, CTLD, Ground forces and Logistics remain visibly unavailable until their authoritative feeds/actions are implemented. No writes, purchase actions or mission changes. The existing launcher and 03d MIZ are unchanged.

Verification: the exact committed HTML JavaScript was parsed and exercised using a simulated DOM and real legacy catalogue data: all ten tabs, session metrics, aircraft search, weapon filter, equipment, map zoom, site selection, HQ navigation, disconnected status, HTML escaping and empty state passed. This is not a full browser or Windows/DCS test. Python HTTP/reference regressions are in tests/commander03.py; distinguish whether they have actually been run. Normal use: pull main, restart Start Stasi.cmd (or restart Commander to pick up the changed HTML), and refresh the browser.


## Inventory-first view — 14 December

Inventory combines native Rayak ammunition, available aircraft, incoming orders and historical CTLD receipts with explicit location and source. Unknown secondary-zone stock is not zero. Market shows stock and inbound quantities before ordering. Offline UI preview is read-only: `python rebuild/commander03.py --preview` or `python rebuild/commander03.py --save PATH_TO_VERIFIED_CHECKPOINT`. No DCS launch or mutation. Actual multi-base inventory, supplies and deployed equipment feeds remain pending. Existing host interface remains authoritative for mutations.


## Inventory list refinement

Left-hand friendly airbase selector plus All locations aggregate view. Single list: general supplies first (unknown until implemented), aircraft, ammunition, then any pending legacy crates. Names left; in-stock and ordered quantities right. Hide empty catalogue rows; pending-only items remain visible. Individual airbase view includes known overall stock per item. Current native inventory and delivery coverage is Rayak only: totals are explicitly partial when other friendly sites are owned; unknown locations are not zero. No change to backend, orders or saves.

Inventory always displays three numeric columns: In stock, Ordered, Total stock. Total stock is the current reported quantity across all locations, excluding pending deliveries. Unreported locations show unknown local values and retain known global stock; aggregate coverage remains explicitly partial where needed.


## Native DCS map and placement reference

Commander now includes campaign trigger-zone geometry (circle radii and polygon vertices), plus a separately refreshed native DCS airfield layer. The native layer reads airbase coalition and category, runway centre/course/length/width, and parking-stand positions from DCS. Blue CTLD assets are plotted when their live object position can be resolved. Airfield geometry is sampled every 60 seconds; the existing red-unit feed remains on its own 12-second refresh. The map supports wheel zoom, zoom buttons and reset while retaining the current view across ordinary data refreshes.

These overlays improve situational awareness but are not a terrain-clearance verdict. A campaign boundary is not necessarily buildable ground. Runway and parking geometry are real DCS observations; final placement still needs a point-specific native check for surface, slope, object clearance and the selected object's footprint. No placement or mission state is changed by this map feed. Live DCS verification is still required.


## Hierarchical ground placement selector

The active Commander is launched by `Start Stasi.cmd` through `rebuild/launch03.py` and serves `rebuild/Commander.html`. Ground placement is part of the **Map** inspector's Ground commands panel, not a separate Placement tab and not a DCS in-game menu. The selector is hierarchical: choose an item category, choose a system (for example Patriot), then select its individual native components. Repeated components are shown with their required count; starting placement queues one map click per selected unit. The user can clear individual selections or select all components. There is no faction dropdown: this command path deploys the supported friendly Blue ground catalogue. Redfor SAM templates belong to the separate enemy-AI catalogue and are not selectable through this friendly placement command.

Placement uses the existing `/api/ground` command and game-side validation. The browser selection itself does not deploy anything; units are only requested after the user places each selected component on the map and presses Deploy group.
