# 05 — Native bridge and lifecycle contracts

Covers S05, S07, S10. Existing native shared managers remain authoritative. Inspect rebuild/StasiDebugHook.lua, debug_bridge.py, aircraft_manager.lua, campaign04.py and legacy bridge before implementing. This is an adapter contract, not a new proven transport.

See [09 live integration](09-live-integration.md) for the D153 engine
handoff, epoch fencing, version negotiation and restart boundary. The
persistent bridge/ledger authority outlives replaceable engine workers.

## Request/receipt

```text
Request {version, campaign_id, session_id, request_id, task_id,
 entity_id, expected_entity_revision, action:whitelisted_enum,
 payload_ref, payload_digest, issued_at_campaign_seconds}
Receipt {version, session_id, request_id, event_id,
 result:QUEUED|VERIFIED_APPLIED|VERIFIED_NO_MUTATION|UNCERTAIN,
 evidence_kind, observed_at, verified_payload}
```

Native request IDs stable across retransmission of same request, distinct for confirmed new attempt. On wrong session or schema, reject without mutation. Unknown native result is UNCERTAIN, not confirmed failure. Existing log acknowledgements and hook requests first; compare IPC alternatives only after measurement. No raw Lua from host or browser.

```text
host_submit(req):
 validate request against current state
 persist reservation + request journal
 publish request through bounded transport
 on timeout: mark UNCERTAIN; query/reconcile; do not spawn again

native_receive(req):
 validate whitelist, session, payload size and identity
 if req already known: return existing receipt/state
 if prior identity unresolved: return UNCERTAIN
 enqueue through shared manager
 publish QUEUED
 when native result verified: publish evidence + final receipt
```

Transport acknowledgements are not native registration/landing/loss. Native tick never waits for host; bounded work and queued continuation. A native crash between mutation and receipt requires exact identity reconciliation before retry. Startup does not unlock normal slots until required restoration/warehouse/startup gate stages succeed or owner-approved explicit failure policy. Persist unresolved requests, not a false success.

## Aircraft transitions

| State | Required event | Next |
|---|---|---|
| RESERVE_UNVERIFIED | verified eligibility and service state | AVAILABLE |
| AVAILABLE | validated assignment + unique hold | PREPARING |
| PREPARING | verified native identity registered | DEPARTING |
| DEPARTING | native takeoff verified | ACTIVE |
| ACTIVE | accepted recovery task | RETURNING |
| ACTIVE/RETURNING | verified loss | LOST |
| RETURNING | verified landing + safe retirement and absence | SERVICING |
| SERVICING | time elapsed and verified service receipts | AVAILABLE |
| any nonterminal | conflicting/unknown identity | HELD |

An accepted recovery request is distinct from native task change; retain previous task state until verified. Loss requires native evidence; absence alone is not loss. On observed departure/recovery use parking and taxi; remote use runway departure and native landing with safe recovery. Player proximity is host detail only. Latch mode for operation, don't delete/recreate due to proximity. Native blocked runway -> queue. Exact proximity thresholds and native parking/clearance validation pending; never treat missing data as clear. Physical active flight not streamed out.

## Servicing

Given verified normalized missing fuel and stores in basis points and configured durations:
```text
duration = base_inspection_seconds
  + ceil(missing_fuel_bp * fuel_service_max_seconds / 10000)
  + ceil(missing_stores_bp * stores_service_max_seconds / 10000)
  + repair_duration[verified_condition]
ready_at = checked_add(campaign_clock,duration)
```
Reference test values inspection 60s, fuel max 300s, stores max 300s, intact repair 0, minor 600s, major 2400s. These are invented gameplay test values within prior illustrative ranges, not real repair estimates or final balance. UNREPAIRABLE or UNKNOWN holds. Missing store fraction computed only when declared original/remaining counts support it; zero original count means no replenishment needed if verified. No timer grants ammo or paid repairs. For fixture clock=1000, missing fuel 5000, stores 2500, minor -> duration 885, ready_at 1885. At 1885 with missing service receipt still SERVICING.

Base unavailability: invalidate unsubmitted conflicting reservations, reconcile submitted ones. Review all associated aircraft, retain native identity. Recovery alternatives must be friendly, compatible and native-eligible; use existing verified recovery selection interface. Relocation changes home only after verified landing/retirement. No automatic transfer of ground stock.

## Restoration

Save persistent ID, native position/heading/speed/altitude convention, remaining fuel/stores and assignment snapshot, source session, clock and evidence age. On restart use new native session with same persistent ID; reproduce remaining stores through validated shared loadout representation without second paid issue. D149 intentionally ignores physical damage on surviving airborne aircraft; permanent loss/ground service records persist. Unsupported essential remaining-store/fuel representation holds; do not silently refill. Exact damage restoration not required. Native support unverified. F22–F26.
