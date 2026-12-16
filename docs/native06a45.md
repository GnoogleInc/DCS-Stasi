# Foundation 06a45 — Aircraft queue and regional game allocation

The native flight dispatcher now sorts existing paid assignment requests by
the current shared objective score, with request age and ID as stable
tie-breakers. Pending native aircraft count as registering coverage, whereas
unlaunched payment requests do not count as native coverage. When an existing
baseline patrol is missing, a queued fighter can restore it using its existing
payment request. A waiting baseline assignment reserves the final combat
slot; other eligible launches can proceed when more than one slot remains.
The normal grant nonce, native registration, two-request and flight limits
remain authoritative. No extra aircraft are created by the queue alone.

Optional spare CAP choices prefer different game regions within the existing
model preference. UAV review allocations use the actual remembered game
coordinate rather than the UI's nearest-site label.

Newly purchased game aircraft consider same-role regional inventory as well
as overall base inventory and existing activity reports. Already purchased
aircraft remain at their assigned home bases. The region report distinguishes
fighter, recon and transport reserves rather than counting every inactive
airframe as equivalent.

Commander Intelligence shows paid queue priority, waiting payment, ready
grant, reserved baseline and native selection. This is a decision snapshot,
not proof of spawning. Existing live-flight status remains independent.
No new save schema or combat capacity.

Live check: observe two queued aircraft with different assignment priorities;
confirm the highest eligible grant is selected, and a missing baseline can
use the final slot. Compare the queue to native flight registration and the
home-base aircraft inventory. Native DCS launch timing and controller behavior
are not verified by these offline fixtures.
