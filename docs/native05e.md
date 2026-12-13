# Foundation 05e · Three suppliers

Close DCS, pull main, run Start Stasi.cmd and host the generated 05e Next host mission. Back up your save before upgrading. Older versions cannot read multiple pending flights.

Commander accepts up to three pending shipments. Orders shows cargo and transport status separately. The three physical slots include debug and returning aircraft. Each slot uses a different offshore origin. A full ramp or no available aircraft slot can trigger direct settlement under the 05d guarantee.

The legacy src/mission/campaign/suppliers.lua used native LandReFuAr with a two-minute stop and an offshore return waypoint. Paid arrivals now use that route with the 05d protections and compact approach. Cargo still settles independently on landing or fallback. A stalled departure can retire after ten minutes continuously parked. Debug flights retain the 05d landing-only route.

The previous single-flight save now also accepts multiple inbound positions. Restoration pairs positions by order ID and preserves each manifest. Completed orders never relaunch on rehost, including aircraft that were heading home. The three-flight limit currently applies to the implemented Blue supplier service.

Run python rebuild/build05e.py to rebuild. Offline checks include tests/imports05.py for three orders, a fourth rejection, restored inbound positions, simulated outbound retirement and no duplicate credit after another restart. Live DCS taxi, departure and simultaneous arrival behaviour remain unverified. Observe one paid return before testing three together and preserve the log if a transport stalls.
