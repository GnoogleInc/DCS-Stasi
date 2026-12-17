# Foundation 06a71 — Dedicated laptop host

## First setup on the laptop

1. Install the official [DCS World Dedicated Server](https://www.digitalcombatsimulator.com/en/downloads/world/server/) with the Syria terrain. Python 3.9 or newer and a full checkout of Stasi main are required. The normal render-capable DCS installation can also be explicitly selected if Syria is installed.
2. Close DCS and its updater. Double-click `Start Stasi Dedicated.cmd`. If the installation is not automatically detected, paste its installation folder or DCS.exe path; the launcher remembers the verified path in the separate `Saved Games/DCS.Stasi` profile. You may also use `Start Stasi Dedicated.cmd --dcs "D:\DCS World Server"`.
3. The launcher prepares the current campaign MIZ, installs Stasi's existing hook, writes `Config/serverSettings.lua` with that exact prepared mission, starts Commander, then starts DCS using `--server --norender -w DCS.Stasi`. It does not change the normal DCS client profile, modify MissionScripting.lua, open the router or modify the firewall automatically.
4. Keep the laptop plugged in and leave the launcher open. Wait for the printed address and passwords. The host and website bind to the chosen private LAN IPv4 address. If Windows has selected a VPN or another adapter, pass `--lan <laptop LAN IPv4>` (from `ipconfig`).
5. On the desktop, connect to the printed `IP:10308` in DCS multiplayer using the game password. Join as spectator while the mission starts; wait for Campaign READY before choosing aircraft. Open the printed `http://IP:8765` Commander address in a browser. Username `stasi`; enter the **separate** temporary Commander password printed by the launcher. Only share the game password with other pilots.

The default server is named Stasi Syria, unlisted, password-protected, eight players, no automatic mission rotation. Config requests pause when no clients are connected and resume with clients. If native DCS leaves the server paused, use its Local Web GUI on the laptop (normally port 8088) to resume. To change defaults use `--server-name`, `--max-players`, `--game-port`, `--port`, or `--profile DCS.Stasi2` for a separate instance. `--local-only` binds both services to loopback for local testing.

## Firewall and shutdown

Do not port-forward. If Windows prompts for permissions, allow Private networks only. If local access remains blocked, run `Enable Stasi LAN.ps1` from an elevated PowerShell in the Stasi folder, e.g. `powershell -ExecutionPolicy Bypass -File "Enable Stasi LAN.ps1"`. It adds only Stasi inbound rules restricted to the Private profile and local subnet: TCP 8765 (Commander), TCP/UDP 10308 (DCS). If custom ports are used, pass `-CommanderPort` and `-GamePort` accordingly. DCS local Web GUI is not opened by this script. Commander uses Basic authentication over HTTP, so use it only on a trusted private LAN.

Stop DCS via its Local Web GUI or exit the server normally and let the launcher stop on its own. Do not close Commander first: the campaign hook and checkpoint worker need to be running while DCS is active. The exact next prepared campaign is chosen on each launcher start; restart the server via the launcher after staging a new campaign or time-of-day change. If the campaign selection is damaged, use Commander recovery before restarting the launcher. Existing release-specific saves are retained; no old saves are imported.

## Verification

Offline checks cover server executable and Syria detection, persisted installation path, separate profile, mission-specific generated settings, temporary passwords, prior configuration backup, and headless invocation after preparation. The shipped MIZ is checksum verified. Windows, DCS native server start, firewall connectivity and actual pause/resume still require testing on the laptop.
