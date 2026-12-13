# Foundation 05f · Hardening

Close DCS, pull main, run Start Stasi.cmd and host the generated 05f Next host mission. Saves from 05e load unchanged. This release plays like 05e. It fixes one persistence fault and changes how releases are built. It is checked offline only; the 05e live questions (taxi, departure, three simultaneous arrivals) are still open.

## What changed in the mission

A ramp-display fault (a display not observed in time, an uncertain spawn or retirement) sets the airframe to held and suspends ramp changes. That is correct for the session. Before 05f the save also recorded the airframe as held, so after the next host, in a world with no displays at all, the aircraft stayed held for good and the stock stayed one lower. Nothing could release it. Faults are now marked and saved as available; the hold lasts for the session only. Any other hold is still saved as held.

A save made by 05e that already contains a stranded held aircraft keeps it. The only code that set held in 05e was this fault path. Start a new campaign, or import the save after a repair, if that happens.

Reference: `failDisplay` and `checkpoint` in `rebuild/lua/foundation.lua`. Regression test: `tests/held05.py` fails on the 05e script and passes on 05f. Legacy reference: `src/mission/campaign/fleet.lua` holds an airframe in session when a previous unit is still present, and holds interrupted sorties across a load. It never saved a hold that came from the display layer, so only that case is dropped here.

## What changed around it

- `rebuild/lua/foundation.lua` is the readable source of the mission script. Compare releases with `git diff`. `tools/pack_release.py <old> <new>` builds the MIZ. `build04a.py` to `build05e.py` stay as provenance.
- `rebuild/release.py` is the one place that names the current release. Five host modules used to spell `05e` in about twenty places. The 05e log protocol stays accepted, so either MIZ can be hosted.
- `tools/check_release.py` checks the MIZ hash, that the snapshot equals the packed script, that it compiles under Lua 5.1 and that no host module spells a release tag.
- The launcher replaces a leftover Stasi hook from any earlier release after an unclean exit, keeping a backup. It used to refuse unless the hook was on a fixed list of hashes. Another author's file is still refused.
- `tools/plan_check.py` no longer reads the aircraft names C-17 and IL-78 as test cases.
- [System map](system-map.md) describes the layers, wire formats and state machines.

## Checked

The Lua-driven suites pass under Lua 5.3 and under real Lua 5.1, which is what DCS embeds. Static analysis of the mission script found no undefined globals. Fleet ownership and parking selection survived randomised sequences with malformed stands.
