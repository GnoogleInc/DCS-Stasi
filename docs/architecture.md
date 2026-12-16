# Rebuild decision | 13 December 2026

This page is the decision record and its early stages. For how the code is laid out today, see the [system map](system-map.md).

See the [expanded roadmap](plan/README.md) and [owner decisions](plan/decisions.md) for the current scope. Local hosting ends at shutdown. The host alone commands and friends have read-only views.

Keep the full campaign available. Build a separate small runtime and bring features across only after each boundary can be exercised and measured. The evidence shows several different faults and no proven long-lived release. Reverting the entire game to 0.28b would also bring back its old hook and different settings.

## Current boundaries

- archive contains immutable reference packages. Its original 031x package supplies mission assets. Never edit a historical package to fix a newer build.
- src/mission contains ordered sections of the 031x bugfix release. These remain one Lua chunk with shared locals. The order file is authoritative. The Tools fragments are historical build inputs or test fixtures. Check parity if either side changes.
- src/Commander contains the Python service and its browser client. The shipped legacy service remains loopback only.
- rebuild/campaign.lua owns the new schema, opening balance, shared HQ, stable airframe IDs and exclusive checkout and return rules. It accepts validated host events only through a local function. Exact retries return the original revision and conflicting request reuse fails. The reducer trusts its caller to have verified DCS events. Its request history currently lives in memory and grows with accepted events.
- rebuild/dcs.lua owns the new timer, F10 status and logging. It has no slot or order binding yet. Foundation 01 replaces both legacy script resources in the existing 031x MIZ container. MIST becomes an empty script. The inherited placed map objects, other triggers and briefing remain. Foundation is an observer experiment, not a blank terrain or a full campaign.
- Foundation 01a removes inherited unit groups, zones and stale mission resources. Only the Foundation startup trigger remains. Dynamic spawning and cargo are disabled. Treat this as a new observer baseline and record its results separately.
- Foundation 02 uses rebuild/session.lua instead of the observer adapter. tools/session.py adds the fixed client from rebuild/rayak.lua. The roster drives in-memory checkout and return. Read [02 limitations](../records/02.txt) before extending it.
- tools/foundation.py supplies the opening cash and aircraft from the legacy generated defaults and fixes HQ at Rayak for this first scenario. Future scenarios should use one explicit validated configuration document. No save migration exists.

## Proposed sequence and acceptance evidence

| Stage | Isolated change | Evidence before extending |
|---|---|---|
| 01 observer | New timer, status and in-memory ledger only | Three fresh 10-minute spectator runs with normal mission end. Compare elapsed time using the DCS log. Record hooks and client version. |
| 02 player session | Resolve player events by ID and name. Connect the pure checkout and return rules. | Two players race for the last aircraft, reconnect, leave and rejoin. Verify one owner and no duplicated aircraft. |
| 03 ramp | Start with display off. Compare static displays, then native uncontrolled parking separately. | Record initial and later group counts, slot collisions, removals and return handling. Compare identical player actions. |
| 04 persistence | Versioned primitive snapshots and a durable event journal. Store request identities and accepted outcomes together. | Repeat save, interrupted write, checksum failure, previous snapshot fallback, restore and duplicate replay with identical balances. |
| 05 Commander | Read-only projection first, then typed, bounded order requests. Keep DCS as the authority for physical handoffs. | Reject wrong session, duplicate, stale and over-budget orders. Confirm one debit per accepted order and one receipt per shipment. |
| 06 campaign | Add depots, physical suppliers, ground logistics, territory, economy and opposition separately. | Test one feature at a time, then combinations and an extended multiplayer run. Track model time, update costs and memory. |

These are proposed release criteria. They are not observed passes. Preserve the [original requirements](DCS_Antistasi_Master_Development_Plan.txt), including shared ownership, physical deliveries, one movable HQ, an expandable treasury-funded AI air force without arbitrary fleet caps, and full Syria coverage. Do not connect the legacy browser to the new runtime until their protocol is explicitly versioned.

## Failure and rollback

Keep native handles in short-lived adapter calls. Queue primitive domain events and process them in a deterministic order. Bound work per update and record durations. Write a pending receipt before ambiguous native mutations. If confirmation is unavailable, retain it for reconciliation. Never automatically repeat a potentially successful write.

Revert one stage by selecting the previous commit and its matching package. Retain original saves separately. A release record should include the source SHA, package SHA-256, schema, live test conditions, unresolved defects and migration instructions. No silent save conversion.
