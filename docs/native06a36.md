# Foundation 06a36 — sustained regional response and remembered intelligence

- Positive air, ground and air-defence reports retain independent last-seen times and counts in the existing campaign intel ledger. A later partial report cannot refresh or erase an unobserved category. Each category expires after 30 campaign minutes for strategic use; the QRF air evidence expires after 15 minutes. Older saves seed memory from their previous single report. Commander exposes the separate ages.
- The Red game campaign categorises regional report patterns as quiet, new disturbance or sustained. Sustained requires a minimum 120 seconds between positive observations within the rolling 15-minute reporting window. Repeated loss receipts and positive sensor reports are evidence; this is not knowledge of a player's intent.
- QRF assignments prefer regions not already receiving a response. A second local assignment can be considered after distinct uncovered regions have been addressed if pressure is sustained. Keep the existing quiet two-flight and busy four-flight limits, CAP protection, native readiness, and paid two-pending-request protocol.
- The existing advanced fighter commitment setting now influences actual sustained QRF dispatch as well as reserve purchases. Routine CAP and new disturbances prefer baseline aircraft; advanced aircraft remain usable if the baseline is unavailable. The commitment percentage gives a deterministic mix for sustained response, not a guaranteed force fraction per short session.
- Fresh remembered air defence is restored into the running mission through the existing host manifest and prevents ordinary ground strike dispatch against that game site, even after an unrelated partial report. Counterattack and upgrade decisions use the independently timed saved reports too.
- Aircraft procurement weights verified lost, held, and aborted sortie outcomes more strongly using a smoothed model history. Returning and seeing contacts are not proof of objective success. No model is permanently banned by this rule.

This does not yet implement multi-aircraft strike packages or a full SEAD system. No target information is gained from a hidden player census, and no additional native combat slots have been added beyond the existing bounds.

## Testing

Start Stasi normally and host the generated 06a36 mission. On Commander Intelligence, look for each report category's separate age and the regional pattern; create successive positive reports in the same area at least two minutes apart, then create an isolated report elsewhere. Check that the new area receives attention while the old area's sustained status and baseline CAP are preserved. Confirm that a later aircraft-only observation does not clear previous classified air-defence knowledge, including after checkpoint and rehost.

Offline: native manifest/control mock, regional/independent evidence tests, 06a35 response tests, existing procurement/QRF/regions/upgrade/ammo/loadout tests, Commander Intelligence UI, full host-patched Lua assembly, mission packaging and checksum. Actual DCS sensor and flight outcomes require live testing.
