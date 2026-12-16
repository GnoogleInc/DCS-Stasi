# Foundation 06a41 — visible drone contacts

The game sensor adapter previously attempted to use `lastTime` and `lastPos` for currently visible contacts. The [DCS detection API](https://www.digitalcombatsimulator.com/en/support/faq/1268/) only defines these history fields for targets that are no longer visible. A current drone contact could consequently appear in Commander but never reach the campaign site ledger, or be rejected as stale.

If native detection reports both current visibility and known range, sample the game's object position at that observation, using the current scan clock. If not visible, retain the controller's reported historical position and timestamp, only when native range is known. Do not read other objects' positions, or invent a coordinate when range is unknown. An equal-time unlocated report cannot erase a located diagnostic report. Commander exposes the native range flag separately from visibility and position.

A fresh, classified, located drone report within the existing game-site radius now reaches the existing positive-only site ledger. This does not change campaign response eligibility, ownership, resources, or scheduler limits. A contact outside the site radius, an unidentified contact or a bearing-only contact may still lack an actionable game-site report. This is not a guaranteed aircraft dispatch.

## Live check

Start the prepared 06a41 campaign. In Commander → Intelligence, inspect the drone's ground contact: Visible, Range known and X/Z should distinguish live ranged observations from bearing-only contacts. Check Reports available to the campaign AI after the next recon/checkpoint cycle. If a current ranged contact appears but has no site report, record the native contact row and site ownership; if the report is present but nothing happens, inspect Candidate AI decisions and the Enemy flight/operation state. Offline mock tests cover adapter, site-ledger handover, wire parser and UI; not a real native DCS drone flight.
