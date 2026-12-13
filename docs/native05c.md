# Foundation 05c · Rayak overflow deliveries

Run Start Stasi.cmd after closing DCS. Host the generated 05c mission shown under **Next host**. Keep the launcher running. The host watches dcs.log even with the browser closed.

The pre-rebuild src/mission/campaign/suppliers.lua treated a missing supplier before unloading as a loss. Foundation 05b gave a missing transport 60 seconds to return, then sent it to review. The 04a incident log showed a native Rayak parking refusal between a confirmed landing and disappearance. This release handles that specific case without treating every disappearance as a delivery.

The 05b preflight check and normal parking flow remain in place. A paid transport must have a verified unit identity and a Rayak LAND event. Within 30 simulation seconds of landing the mission must observe it missing. The host must see the native Rayak parking refusal for the same carrier model between the landing and missing markers. It forwards only the session, order ID and landing attempt to the mission. The warning has no reliable unique unit identifier, so overlapping arrivals of the same model could be ambiguous. Stasi allows one supplier at a time.

After 60 continuous simulation seconds of absence the next safe poll applies the original manifest once using the normal warehouse verification, order receipt and checkpoint. Search the log for Rayak parking fallback unloading and the matching complete or review state. Reappearance cancels eligibility. A crash, an unexplained disappearance, a debug flight or an earlier log cannot generate a fallback receipt. Failed writes remain under review. Existing orders from older runs are not retroactively credited.

Build with python rebuild/build05c.py. Run python tests/parking05.py for the host warning parser, mission and hook simulation, saved inventory, crash, reappearance and write failure cases. The live acceptance check requires a paid arrival with a real parking refusal. Confirm the order completes once and remaining inventory survives a rehost. Never resend an uncertain order.
