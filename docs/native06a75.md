# Foundation 06a75 — F10 deployment zones

1. On the DCS F10 map, set marker visibility to Blue coalition. Place at least three markers in boundary order: `zone marker 1`, `zone marker 2`, `zone marker 3`. More corners are optional. For another polygon, use `zone 2 marker 1`, etc. Up to 32 zones and 16 consecutive corners per zone. Marker edits and deletions update the outline; crossing/duplicate/missing corners invalidate the polygon.
2. Select the deploy zone in Commander, select an equipment system, change quantities of each component to add (zero excludes a component), and submit. The native mission validates the latest polygon revision, available supplies, friendly ownership and usable game terrain. The default quantities match the catalogue. A maximum of 24 additions per order; repeat to expand.
3. Existing native air defence equipment is retained; additions use the existing safe merge when possible and consolidate on rehost otherwise. No free repairs or ammunition.
4. Airfield bounds now pad native runway and parking extents by 750 m and construction uses that same territory boundary instead of the old HQ-centred radius. Terrain and runway/parking exclusions remain.
5. Friendly territory construction uses HQ construction stock; FARP construction uses its existing local stock. A remote field FARP still needs a deposited field supply cache.
6. Units and expenses persist through existing checkpoints. F10 deploy-zone markers are session-local; recreate them after a server rehost.

Offline mock and generated-runtime tests passed; live DCS validation remains outstanding. Every new Foundation release starts a fresh campaign.
