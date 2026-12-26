# Foundation 06a86 · Stasi Commander

## Laptop and desktop

1. Update the full project folder on the Windows x64 laptop. Keep **Stasi.exe** beside **Start Stasi.cmd**. The executable launches the project and needs Python 3.9 or newer and a DCS World Dedicated Server installation with Syria. Close DCS and the updater on the laptop first.
2. Open **Stasi.exe**. Keep **Allow DCS players on my LAN** ticked to join from the PC. Tick **Share Commander on my trusted LAN** to control the campaign from the PC too. Untick **Open Commander on this laptop** for a headless host with no local map window. With both network options off, only the laptop can connect.
3. Start the server. The console shows the DCS address and password. With web sharing enabled, open the printed Commander URL on the PC, typically `http://<laptop-ip>:8765`. Use username `stasi` and the separate temporary Commander password. Web credentials grant host control. Only share the game password with other players.
4. Keep the host console running. The laptop can reopen Commander at `http://127.0.0.1:8765` even with LAN sharing enabled. The app uses Edge in an app window, falling back to the default browser. Closing that window leaves the dedicated server running.
5. Stop DCS normally via its local server controls. Allow the host to finish saving and exit. Earlier release saves remain separate. A new release starts a fresh campaign.

Commander uses HTTP on the trusted private network. Do not port-forward it. The app does not change the Windows firewall. See [dedicated setup](native06a71.md) for private firewall rules, explicit adapter selection and custom ports. The existing command-line launchers remain available. Add `--private-commander` to the dedicated launcher to keep only the game on the LAN. Add `--app-window` to open the laptop map.

## Playing from the map

- **Operations** shows suggested objectives. Click a site for its benefit, local stock and management options. Use **HQ & supplies** to purchase supplies or aircraft. **Orders**, **Supplies** and **Warehouse** show costs, stock and deliveries. Deployment, unit movement, recovery and repair still use the map's site or group inspector.
- **Capture missions** filters to neutral sites. Choose a target by name or click a marker. Check the staging base, distance and cost before pressing **Send**. Ground and air charters use the existing paid campaign queue. Wait for the DCS receipt. A blue square shows the reported team. A dotted line shows direction to the objective, not a predicted road route. Helicopter routes remain editable in flight. Control requires a physical uncontested team for 20 seconds.
- **Terrain** shows a 4 km grid of heights and water from DCS. It fills over roughly 45 seconds of running mission time. A late connection may take longer. The host renders the shaded image once per update and caches it. Ownership shading uses approximate territory cells. Zoom for detailed site bounds and runway outlines.
- **Red AI** requires a live campaign with fog off. It shows the current strategy, stated reason, spending priority, upcoming review, objective scores and reported operations. The gold ring marks a named strategic target. Select a flight and press **Fit flight**. Red diamonds show reported positions. Dashed paths show assigned routes with the work waypoint highlighted. Escorts show the lead's assigned path. Click a waypoint in the list to locate it. These are plans, not predictions of exact DCS movement. The log reports game decision rules, not inferred motives.

## Runtime and verification

The laptop runs the headless DCS process, campaign host, available C++ worker, log parsing, map image generation, command queue and saves. Concurrent screens share a short-lived snapshot and compressed responses. Successful commands invalidate the snapshot. Hidden screens pause normal polling. DCS still performs native terrain reads, sensor observations, mission tasks and object simulation. The browser draws the interactive map.

The shipped x64 launcher can be rebuilt with `tools/Build-Stasi.cmd` using an x64 Visual Studio developer prompt or Python with ziglang 0.13.0. Offline tests use `python tools/check_release.py`, `python tests/commander06a86.py` with lupa and `python tests/commander_ui06a86.py` with Playwright Chromium. Windows launch, actual LAN connectivity, live terrain and multiplayer DCS execution still require a live test.
