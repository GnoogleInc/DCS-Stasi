# Native unit labels
The player-facing labels are now set by the prepared mission's forcedOptions.labels
(Full = 1, as mapped by PyDCS) and Config/View/Labels.lua, not by territory marker
text. Restores the previous F10 site name/type labels. The client renderer uses literal broad-category text, not model names.
AIR and NAV appear within 5 km, with ^ and ~ symbols out to 10 km.
GND appears within 2.5 km, with a dash out to 5 km. Weapons have no
labels. Existing coalition colours and maximum ranges are unchanged.
Native Labels.lua cannot discriminate SAM, AAA, infantry or armour within
GroundFormat; no server-side scripting, exports, overlays or executable
modifications are used. The same file can be copied into
Saved Games/DCS/Config/View/Labels.lua for personal use. A mission-embedded
Labels.lua overrides that local file, so Stasi packages this client-rendered
preset for its own players. Native loading and visual results require live
verification.
References: https://www.airgoons.com/w/DCS_Reference/Labels
https://forum.dcs.world/topic/187225-force-label-config/

Time of day: no supported independent 6x daylight multiplier was established
for a live multiplayer session. Existing persistent start-time/clock controls
and actual simulation timing are unchanged rather than introduce a false
clock or speed up flight, combat, logistics and the economy.
