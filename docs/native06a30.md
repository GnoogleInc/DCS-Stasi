# Foundation 06a30 — preserve shared arrival routes

Grouped arrivals are retired only once every surviving member is independently eligible for normal ground/offshore handoff during the same observation tick. No individual aircraft is destroyed by the arrival cleanup routine. All surviving members are marked retiring before the native group is destroyed; existing individual receipts and fleet handoffs remain unchanged. Singles retain previous behaviour. A stopped formation member may occupy a runway while another lands; do not force-remove it to bypass native ATC. Live DCS validation is required.

Regression fixture now checks a parked lead with an airborne wing, waits until both finish their dwell, and confirms separate credits after group retirement.
