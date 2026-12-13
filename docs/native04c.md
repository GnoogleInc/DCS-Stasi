# Foundation 04c • World restoration

## Start and resume

1. Close DCS and the updater. Run Start Stasi.cmd.
2. Read **Next host** above the Commander tabs. Host that exact file in local multiplayer. The launcher writes Stasi_04c_A.miz or Stasi_04c_B.miz under Missions/Stasi in the selected Saved Games profile. These are launcher-managed working copies. Leave the release template unchanged.
3. Unpause and wait for a recent heartbeat and campaign readiness. When the mission is running, Next host shows the copy prepared for the next launch. Remain in the current mission.
4. For a deliberate shutdown, use Campaign → Save now. Wait for verification. After a load, import or new campaign selection, wait for Next host to update before rehosting. A stale time or weather stamp blocks restore and leaves the save intact.

## State rules

- The campaign clock starts on 4 June 2020 at 11:10 local mission time. Saved advancing simulation seconds determine the date and time of the next start, including midnight, month and year rollover. No offline elapsed time is added. The short interval before the restore handshake is excluded.
- Save format 2 retains the mission weather settings for temperature, QNH, visibility, ground turbulence, three wind layers and cloud base, thickness and density. The template supplies its remaining static weather settings. This does not simulate evolving fronts or preserve individual cloud formations. Commander displays the prepared date and a weather summary.
- Each available serial retains its stand preference at Rayak. A player parked near a terminal can also retain that preference. Reservations, compatibility, separation and fresh occupancy checks still apply. A blocked stand can lead to a different safe stand or reserve storage. Player slots release on a restart, including aircraft flown by players. In-flight pilots do not resume in the air.
- An interrupted paid supplier uses its last observed airborne position and bounded speed when at least 12 km and at most 95 km from Rayak, within the altitude limits and with 750 m of terrain clearance. Routing is replanned to Rayak. The first 60 seconds after creation have no new native position observations. Missing, low, very close and ground positions use the offshore route. The same order ID and payment are retained. Only completion credits cargo. Unpaid diagnostic flights do not resume.
- Versions 04a and 04b lack saved stand and supplier coordinates. On migration they use normal stand allocation, the offshore restart, elapsed campaign time and the default weather. Export the old save before switching back to an older launcher. It cannot load format 2.

## Implementation and evidence

Compared src/mission/campaign/fleet.lua restoreRamp, suppliers.lua restoreImports and persistence.lua restoreNative with 04b. Reuse serial ownership and delayed group observation. No immediate controller inspection or DCS installation edits. The host applies validated numeric values to a trusted mission template. It generates an independent ZIP, checks its members and replaces the inactive working copy atomically. Neither the campaign JSON nor the weather data supplies executable Lua.

Run tests/world_resume.py for the prepared mission round trip, clock rollover, position and weather checks, safe stand substitution, close-in fallback, migration and selection. The existing campaign, launcher, hook, Market and supplier checks still apply. Simulated APIs cannot verify live DCS date handling, parking allocation, client joins, approach behaviour or Windows file locks.

In live multiplayer use a disposable campaign. Note a parked aircraft and dispatch a paid delivery. Wait until it has been airborne for over a minute, save while still inbound and record the time, funds and stand. Restart and check the file shown in Commander, mission date, weather, ramp and airborne supplier. Verify there is one flight, one charge and one receipt. Check rehosting again without closing DCS.
