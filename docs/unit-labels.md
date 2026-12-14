# Native unit labels
The player-facing labels are now set by the prepared mission's forcedOptions.labels
(Full = 1, as mapped by PyDCS) and Config/View/Labels.lua, not by territory marker
text. Restores the previous F10 site name/type labels. The custom format uses
the DCS object type token %N only; no range, pilot name or extended information.
DCS uses common per-category format tables for both coalitions. Chosen display
ranges are 5 km ground, 10 km aircraft and ships; weapons have no labels.
This is a mission archive setting, not a change to a client's installation.
Native loading and visual results require live verification.
References: https://www.airgoons.com/w/DCS_Reference/Labels
https://forum.dcs.world/topic/187225-force-label-config/

Time of day: no supported independent 6x daylight multiplier was established
for a live multiplayer session. Existing persistent start-time/clock controls
and actual simulation timing are unchanged rather than introduce a false
clock or speed up flight, combat, logistics and the economy.
