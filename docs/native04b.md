# Foundation 04b • Campaign controls

Close DCS, run Start Stasi.cmd, host the 04b mission in local multiplayer and unpause. Wait for the active hook and a recent heartbeat before joining. Existing 04a saves in the selected profile's StasiCampaign/Syria folder are used automatically. No DCS installation change or manual build is required.

## Using Campaign

- **Save now** requests a checkpoint on the next successful mission tick. Wait for confirmation before exiting. The mission must be unpaused. If confirmation times out after 45 seconds, check the latest verified time before retrying. F10 and the 60-second automatic schedule still work.
- **Load** copies a verified checkpoint into a separate campaign. **New campaign** selects the opening fleet and a fresh budget. **Import save** checks a Commander JSON export and stages a copy. Rehost 04b to apply the pending selection. Cancel it any time before the next launch. There is no in-flight world replacement.
- **Export** downloads one verified save to your browser. Keep exports separately for long-term recovery. An integrity check detects damage, but cannot establish who created the file. Use trusted campaign files.
- **Earlier campaigns** keeps access to the previous histories. Each campaign rotates its own five generations. Loading an earlier point keeps the original history intact. A campaign without a first save has no history. Save before you leave. The last verified time comes from disk. Playtime comes from the latest mission report when live.

The original folder remains the first campaign. Additional campaigns live in separate subfolders. selection.json identifies the active and pending campaigns. Back up the whole Syria folder when offline to keep all histories. A damaged selection blocks automatic startup until the host chooses a recovery point or starts fresh. A corrupt latest checkpoint falls back to the next verified save. Unknown schema versions block automatic loading. A previously staged copy that becomes damaged must be cancelled or replaced.

## Audit and design

Compared the original src/mission/campaign/persistence.lua native checkpoint with 04a's data-only restore, launcher watcher and market journal. The native path required a separate host mission save. Reuse the external watcher and the restricted hook. A unique manual request ID now travels through the mission checkpoint footer. Commander confirms that ID only after the complete frame has been checksummed, flushed to disk and read back. A concurrent automatic save cannot acknowledge it.

04a verified file checksums without fully checking order semantics. Imports and disk loads now check model and catalogue membership, quantities, cost, weight, capacity, duplicate IDs, order states and budget. Checkpoints reject repeated results, backward time and missing baseline journal IDs. Session and selection revisions reject stale browser requests. Import and export use the same loopback host checks and launch token as existing commands. The 8 MiB file cap applies to each generation.

The [04a recovery rules](native04a.md) still apply. Occupied aircraft return to available stock. Paid interrupted transport orders restart offshore using the existing order ID. No exact in-flight positions, weather or world clock resume. Debug changes persist.

## Verification

Offline coverage includes tests/checkpoints04.py, tests/campaign_controls.py, tests/campaign_ui.js, tests/host_bridge.py, tests/market_orders.py, tests/supplier03g.py, tests/debug_bridge.py and tests/launcher03.py. The UI test uses a simulated DOM.

For live testing save a disposable campaign, export it, make another stock change and save again. Select the older checkpoint, rehost and confirm only the selected stock appears. Check the original history under Earlier campaigns. Test cancelling a selection before rehosting. Confirm new campaign and import separately. Check one interrupted delivery and verify cash is charged once. Windows process handling, browser layout and native DCS callbacks remain live gates.
