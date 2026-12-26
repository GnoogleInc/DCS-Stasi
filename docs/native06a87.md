# Foundation 06a87 · Stasi desktop

Open **Stasi.exe** in the full project folder on Windows x64. The previous launcher has been replaced by a desktop dashboard modelled on the DayZ Faction War control panel. The overview, strategic map, campaign manager and faction controls share one window.

## First run

Install Python 3.9 or newer with the Windows Python launcher or Python on PATH, the Microsoft Edge WebView2 Runtime and DCS World with Syria. For dedicated hosting, install DCS World Dedicated Server with Syria. The WebView2 loader is included. No build tools are needed to run the app.

1. Check **Overview**. The app scans both DCS and DCS.Stasi Saved Games profiles for current-release checkpoints and suggests the newest valid one. Choose **Continue**, **New campaign** or **Load save**. Load also accepts exported Stasi JSON from this release. New campaigns keep existing saves.
2. Choose the host, mission time and fog setting. Open **Host settings** to paste an installation directory or executable if detection fails. The app remembers separate paths for the client and server.
3. **Host locally** launches the playable DCS client and keeps Commander in the app. In DCS Multiplayer, create a server and select the prepared mission shown under Overview. Use **Copy mission path** to find it. Join as observer until the campaign is ready.
4. **Dedicated server** launches the headless server with the selected mission. The LAN game address and passwords are under Overview. The two web options independently control LAN sharing and opening a browser on the host. Both default on for dedicated hosting. The app remains available with both switched off.
5. On another PC, open the displayed LAN Commander address and sign in as **stasi** with the temporary web password. This grants campaign control. Give other pilots only the separate DCS password. HTTP is intended for a trusted private LAN. Do not forward the ports to the internet. See [network setup](native06a71.md).
6. Use **Strategic map** to send captures, manage purchases and inspect Red AI with fog disabled. Overview shows live totals, host activity and map-linked missions. **Campaign saves** includes manual save, backup export and next-host selection. Finish a live session by closing DCS normally. While hosting, the window close button minimises the app to keep the host and saves running. After DCS exits, allow about 30 seconds for the dashboard to return to the save picker.

When moving a checkpoint between profiles the app stages a verified copy and preserves the original. It does not synchronise files between computers. Use Export and Import to transfer a current-release checkpoint. Previous releases remain in their original folders and cannot be imported.

## Implementation and checks

The native window embeds WebView2, starts the Python controller without a visible console and uses a loopback-only startup interface. LAN browsers receive Commander, with no endpoint for starting local programs. The normal campaign lock, hook, mission builder and autosave lifecycle are reused. Check Commander-startup.log and Commander.log in the project folder for startup failures.

The Windows x64 executable was cross-compiled using Zig 0.13.0 and Microsoft WebView2 SDK 1.0.3537.50. To rebuild, run **tools/Build-Stasi.cmd** from an x64 Visual Studio developer prompt or with Python's ziglang module. The script verifies the SDK package before extracting its headers and loader. The loader is distributed with the Microsoft licence and notices in rebuild/native.

Offline checks cover save discovery and validation, mission preparation, browser navigation and campaign commands. Windows WebView2 initialisation, actual DCS startup and live LAN play still need testing on the host.
