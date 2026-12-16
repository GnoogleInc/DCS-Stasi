# Foundation 06a42 — airbase footprints and grey neutral zones

Ordinary campaign zones stay circular and use a neutral grey outline and fill as soon as ownership is neutral. F10 recolours the existing markup without relying on remove/recreate of the same IDs, with retries for unavailable marks. Commander uses the same ownership colour; selecting a neutral site does not turn its boundary yellow. Airbase bounds stay polygonal even when neutral, so the displayed footprint remains the capture area.

At startup, all 44 mapped airbases are checked against native DCS runway geometry and parking terminals, including Rayak. A rectangle aligned to the longest runway encloses every validated runway corner and parking position with an additional 250 m margin. The same polygon is used by game territory presence and ground placement checks. Incomplete native data leaves the original catalogue geometry intact and logs a fallback; there is no claim this rectangle is an exact real airport fence. Native DCS airfield symbols and built-in markers remain distinct from campaign markup.

Commander receives the live calculated footprints from this mission session; it retains catalogue geometry before the report. Regional frontier lines retain the existing approximate static campaign geometry. See the DCS [runway](https://wiki.hoggit.us/view/DCS_func_getRunways), [parking](https://wiki.hoggit.us/view/DCS_func_getParking) and [markup](https://wiki.hoggit.us/view/DCS_func_setMarkupColorFill) API references.

## Live check

Restart and host the prepared 06a42 mission. Zoom into Rayak on F10 and Commander (Zoom to site). The campaign airfield rectangle should cover the entire runway, apron and terminals; if a separate DCS circle remains, check whether it is a built-in map symbol. Vacate an ordinary owned site and check that its existing circle changes to grey in both views; recapture it and verify blue. Check `airbase bounds fallback` in dcs.log if a base is still incorrect. Offline tests do not certify actual Syria simulator geometry.
