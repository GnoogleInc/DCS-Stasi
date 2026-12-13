# Foundation 04a • Campaign saves

## Hosting and recovery

Close DCS, run Start Stasi.cmd, host the packaged 04a mission locally and unpause. Wait until Commander reports campaign readiness and a current fleet heartbeat before entering a slot. Leave the host window open. The browser can close. A standalone mission without the host waits for a handshake to prevent accidentally replacing an existing campaign with the opening fleet.

04a starts fresh if there are no 04a saves. There is no conversion of earlier session-only games. The default save directory is `%USERPROFILE%\Saved Games\DCS\StasiCampaign\Syria` under the selected DCS profile. It holds the five latest JSON generations. To back up, copy this folder after shutdown. To start over, move it aside with DCS and Commander closed. To recover an archived campaign, first move the existing folder aside and restore the archived folder in its place.

The mission requests a checkpoint every 60 advancing simulation seconds on its regular two-second tick. Pausing stops the clock. Completed command acknowledgements and supplier completion or loss also trigger checkpoints. F10 → Other → Stasi | Save campaign requests a checkpoint on the next successful tick. Before exiting, unpause and wait for the Saved time to change in Commander. There is no guaranteed shutdown save. After a crash, changes after the last verified checkpoint can be lost.

## What resumes

- The ordered fleet records preserve serial numbers, types, held aircraft, losses and removals. Occupied aircraft return to Rayak stock. Physical ramp representations are rebuilt. Debug edits persist.
- Market orders, costs, balances calculated from the opening budget, delivered stock and campaign elapsed seconds resume together. Only commands reflected in the mission checkpoint are considered committed. A paid flight interrupted before completion starts at the offshore origin again with the same order ID. Completed shipments do not fly twice. Debug-only flights have no cargo or payment and do not resume.
- In-flight player positions, individual parking stands, native cargo, world time, weather and future enemy state are outside this release. There is no offline progress.

## Data path

The mission waits for a session-bound data packet from the host hook before running its fleet poll. The hook forwards a restricted string to a fixed restore function. Save files are never executed as Lua. No MissionScripting.lua edits are required. The host reads numbered chunks from the DCS log, verifies their count and Adler-32 checksum, and joins the order results to the local Market journal. Keep normal DCS scripting logs enabled. The launcher writes a temporary file, flushes, checks the bytes, atomically replaces the target and verifies the SHA-256 digest and schema before pruning. A damaged latest file falls back to an older verified generation. Unsupported versions and wholly damaged histories block startup. Preserve the directory and Commander.log on error.

## Design comparisons

The earlier Stasi src/mission/campaign/persistence.lua used native mission persistence and crash recovery. The 03h Market journal alone could not reproduce the fleet. This release retains the tested host boundary and adds standalone campaign generations.

- [Pretense persistence](https://github.com/GoldJohnKing/pretense) separates campaign state and player statistics. Its documented mission file access would require sandbox changes here.
- [Foothold](https://files.digitalcombatsimulator.com/en/files/3319499/) also keeps campaign progress in Saved Games.
- [VEAF persistent campaigns](https://veaf.github.io/documentation/dev/en/mission-maker/PERSISTENT_CAMPAIGN/) use timed state saves and define what happens to underway units. Stasi uses a similar interval and an explicit paid-flight restart policy.
- [Liberation](https://github.com/dcs-liberation/dcs_liberation/blob/develop/changelog.md) groups save assets for recovery and reporting. A single JSON snapshot holds this smaller campaign.
- [Retribution](https://github.com/dcs-retribution/dcs-retribution) handles campaign compatibility and migration. Its game/persistency.py separates named saves and autosaves. 04a refuses unknown formats until a migration is available.

## Verification

The packaged script and hook run under texlua with simulated DCS interfaces in tests/checkpoints04.py. The tests cover the timer boundary, duplicate ticks, manual save, automatic order checkpoint, mixed fleet states, paid flight restart and completion, rotation, damaged generations, failed replacement and schema refusal. The host and Market tests run against local HTTP. Run rebuild/build04a.py only for development builds from 03h. The playable .miz is already included.

Windows multiplayer remains unverified. Check a stock change, close the browser, allow more than 60 simulation seconds, reopen Commander and confirm the time. Stop and rehost the same mission. Compare aircraft, cash and orders, then test an interrupted delivery. Use a disposable copy for recovery testing.
