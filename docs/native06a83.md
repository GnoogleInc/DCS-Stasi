# Foundation 06a83 · Persistent Red commander

Update the repository and run `Start Stasi.cmd`. Host the generated Syria mission shown in Commander. This development version starts a fresh campaign and leaves earlier save folders intact.

## What changes in play

Red chooses a main objective for up to 30 campaign minutes and reviews it every five. Confirmed damage, a change of control, an operation ending or a recovery crisis can interrupt that schedule. Red can defend, recapture, expand, observe or recover. A funded operation can keep its priority through a brief distraction. A review can renew an unfinished goal.

The objective determines which purchases go first, which eligible ground losses are replaced first and where reconnaissance and spare patrols are useful. The existing prices, technology progression, cash reserve and native aircraft checks still apply. Red pauses new territorial purchases during defence and recovery. Existing missions can continue.

The first patrol keeps its normal assignment. Spare patrols can cover a threatened Red site, an expected area of renewed activity or a friendly location near a paid operation. They still need a suitable aircraft and an acceptable route. The dispatcher can support another operation if the first is blocked. Ground departures skip disabled warehouses and the site currently prioritised for defence.

Red remembers up to 192 recent incidents over four campaign hours. It groups repeated samples of one event. Repeated isolated fly-bys can reduce the priority of another brief report at that site. Sustained activity, multiple contacts or confirmed damage override that interpretation. Red can still be distracted.

Two or more repeated transitions between sites with a majority pattern can prompt a survey or extra patrol coverage. The score reflects the frequency of the pattern. It does not reveal a player, identify individual pilots or create a target. Old reports expire. This is rule-based memory.

A recent inconclusive ground operation draws more reconnaissance attention. Support attempts and their outcomes survive rehosting. When reconnaissance is available, a returned support aircraft can trigger a follow-up survey before dispatch. New evidence of opposition can hold the operation or require another attempt. A successful return never awards territory.

## Seeing decisions

With fog of war disabled, open **Enemy** for the objective, reason, spending priority, review timers, pattern information and five recent decisions. The campaign keeps twelve decisions. A site marked held was still Red when pressure subsided. A site marked secured changed to Red ownership. Neither result attributes kills to a sortie.

## Verification and limits

The offline tests cover save restoration, repeated contacts, plan changes, procurement, competing operations, a generated Lua 5.1 mission receiving the host manifest, and a six-hour checkpoint replay with and without 21 restarts. Replay inputs are simulated campaign reports.

In DCS, check the Enemy page during a sustained attack and again after switching locations. Check the native patrol destinations, a blocked operation alongside an eligible one and a restart after a support sortie. Dedicated suppression-of-air-defence packages, individual pilot profiling and coordinated formation escorts remain outside this build. Known defence reports continue to hold affected missions. Live multiplayer behaviour remains unverified.
