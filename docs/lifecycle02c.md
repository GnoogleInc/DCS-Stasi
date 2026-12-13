# Foundation 02c — aircraft lifecycle diagnostic

Run from the main checkout: `Start Stasi.cmd --lifecycle-test`. Select dist/DCS_Stasi_Foundation_02c.miz in multiplayer. The launcher builds it locally from the pinned Foundation 02 release without editing that release or the DCS installation. Commander is still a read-only 02 companion and does not parse 02c; use the in-game status menu and [STASI-02c] log records instead.

## Live run card

1. Join the fixed Su-25T cold slot at Rayak; wait for checkout. Park at the original stand, release, wait two samples, and re-enter.
2. Fly away, disconnect, and observe pending recovery. If the native entity persists, no stock recovery is credited. If two valid nil lookups confirm absence, the diagnostic credits the same serial back at HQ.
3. In a fresh mission, deliberately lose the aircraft while checked out. Confirm the loss remains recorded, including if native DCS permits entry into the fixed slot again. Native slot entry is NOT gated yet.
4. Send the [STASI-02c] lines and any crash log. Compare to the original 02 control if needed.

## Limits

Only one serial is tracked. The build does not enforce dynamic slot admission, spawn aircraft, assign native AI return tasks, persist state or connect Commander orders. No loss may be inferred from a single missing roster sample. Parked return currently requires a stopped, grounded observation within 25m of the original stand. A loss event must match the observed unit identity; DCS event delivery and native unit-ID reuse are not verified. The HQ recovery is ledger-only, not a native relocation. Do not use this diagnostic as the playable campaign.
