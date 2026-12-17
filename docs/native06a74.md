# Foundation 06a74 — native site streaming

- Native player positions drive game site streaming before fleet reconciliation, independently of aircraft inventory and parking.
- Nearby site loads and promotions take precedence over distant retirement. Existing streaming categories and hysteresis are retained.
- Defender placement attempts each roster slot independently. A failed cosmetic layout falls back to a bounded search of the site footprint; terrain, runway, parking and world-object checks remain.
- Partial groups retain stable slot IDs; absent, uncreated slots are not combat losses. A wholly absent native creation retries; uncertain native identities remain under review.
- Commander development view shows native observed count, requested count, phase and failure reason for a selected site.
- This release starts a fresh campaign. Native DCS testing is still outstanding.
