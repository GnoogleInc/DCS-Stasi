# Foundation 03 / first integration slice

Foundation 02 remains byte-for-byte unchanged. This is a companion-only candidate, not a new MIZ.

## Launch

From the repository root, on the foundation-03-integration branch:

    python rebuild/commander03.py

Open http://127.0.0.1:8765 and host releases/DCS_Stasi_Foundation_02.miz manually in DCS multiplayer. For another profile use --log followed by the full path to Logs/dcs.log. No DCS install changes, hooks, launcher, file desanitisation, or definition export are needed.

## Salvage

- Reused existing 02 campaign summary and heartbeat, without modifying the mission.
- Reused the previous Commander server's Python standard-library HTTP pattern, Windows Saved Games profile discovery and bounded input strategy.
- Reused the actual previous campaign aircraft prices, parking classifications and starting fleet from CampaignDefaults.json.
- Existing old website and two-way bridge remain archived in src; they are not protocol-compatible with 02 and are not yet enabled.

## Validation

    python -B tests/commander03.py

Start in spectators, then join AS-004 and expect 10/11. Park and return to spectators: expect 11/11. Rejoin. Confirm the display updates and revision increases. Alt+Tab, then end the mission normally. Check the display becomes stale within 35 seconds after the last newly observed heartbeat. Initial old log data must display historical, not live. This is not proof of order authority: paused DCS, a stopped mission and a stalled writer all become stale.

No pilot names or runtime unit IDs are exposed. No POST operations are supported. LAN access is not enabled; friends' viewer mode is deferred until scope and privacy are verified. The catalogue shows opening stock, not current stock per aircraft type.

## Next increments

Continue the existing ramp and lifecycle safety gates (02c / 03a) independently. Prepare pure treasury and versioned persistence before enabling real purchasing, then wire the old browser panels to a versioned read-only projection and tested order protocol. No save migration. Do not activate the old native warehouse, suppliers, AI or CTLD modules in bulk.
