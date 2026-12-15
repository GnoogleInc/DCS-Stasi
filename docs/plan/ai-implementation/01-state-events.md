# 01 — State, identifiers and events

## Primitive types

All persisted data is versioned. Proposed wire format is UTF-8 JSON for the reference adapter, not a selected final IPC. JSON integer values within [0, 2^53-1] survive Lua number representation. Internal C++ may use checked uint64/int64; do not convert large IDs to Lua numeric values. Use strings for IDs. Currency is integer campaign dollars; no fractional currency. Seconds are integer advancing campaign seconds. Coordinates are finite metres in DCS local axes; altitude convention must be tagged. No NaN, infinity or implicit units. A required field missing is INVALID_SCHEMA; optional data uses explicit tagged unknown, never a zero substitute.

```text
Id = nonempty ASCII [A-Za-z0-9_.:-], length <= 96
Count = integer 0..2^31-1
Money = integer 0..2^53-1
Time = integer 0..2^53-1
Score = integer basis points 0..10000
Known<T> = {status: KNOWN, value:T} | {status: UNKNOWN, reason:Reason}
Gate = MET | UNMET | UNKNOWN | UNSUPPORTED
Reason = stable enum + optional diagnostic string
EntityKey = {campaign_id:Id, entity_id:Id}
NativeKey = {session_id:Id, group_id:Id, unit_id:Id}
```

Use checked add/subtract/multiply with a wider temporary. Invalid or overflowing input rejects a whole candidate revision, never partially updates money. Scores are basis points: 10000 means 100/100, 1 means 0.01 points. For nonnegative rational rounding use round-half-up = floor((2*n+d)/(2*d)) with wide temporary, d>0. Signed currency deltas are separately checked signed integers. Forecast is signed, authoritative cash cannot be negative.

## Records and indexes

```text
Snapshot {
 schema_version:u32, campaign_id:Id, session_id:Id, revision:u53,
 campaign_seconds:Time, catalogue_hash:hex64, config_hash:hex64,
 sites:Map<Id,Site>, airframes:Map<Id,Airframe>,
 stock:Map<(base_id,sku),Stock>, treasury:Money,
 transactions:Map<Id,Transaction>, reservations:Map<Id,Reservation>,
 observations:Map<Id,Observation>, operations:Map<Id,Operation>,
 event_watermarks:Map<Id,Sequence>, request_journal:Map<Id,Request>
}
Site {id, static_kind, confirmed_own:bool, ownership_evidence, revision}
Airframe {id, model_id, home_base, lifecycle_state, revision,
 native_key:Known<NativeKey>, fuel_fraction_bp:Known<Score>,
 remaining_stores:Known<sorted list of SKU,count>,
 condition:Known<Condition>, service_ready_at:Known<Time>}
Stock {owned_count:Count, reserved_count:Count, revision:u53}
Transaction {id, status, amount:Money, category, paid_at:Known<Time>}
Reservation {id, task_id, airframe_ids, stock_counts, cash_hold,
 status, created_revision}
Observation {id, source_session, source_event, observed_at,
 source_class, identity:Known<Id>, native_fields, historical:bool}
```

Existing authoritative stock is derived using existing verified ledger rules, not a new conflicting store. Adapter maps legacy values to these types; do not infer new semantics from a field name. Keep adapter mapping table and source revision for every field. For example airframe reserve in enemy06 is RESERVE_UNVERIFIED, not native AVAILABLE. Missing operation/telemetry never invents readiness.

Index site/airframe/stock by persistent ID; index dependencies by (record_kind, ID, revision). A host-only physical census used for streaming is a distinct schema and must not be serializable as faction input. Static scenario catalogue includes opening owners only; current non-owned site ownership is unknown unless a permitted verified report establishes it.

## Event envelope and order

```text
Event {schema_version, campaign_id, source_session, source_stream,
 seq:u53, event_id:Id, campaign_seconds, kind:enum,
 entity_id:Id, expected_revision:Known<u53>, payload, payload_digest}
```

Accepted kinds initially: CLOCK, OWNERSHIP_RECEIPT, INVENTORY_RECEIPT,
NATIVE_REGISTRATION, NATIVE_TAKEOFF, NATIVE_LANDING, NATIVE_RETIREMENT,
NATIVE_LOSS, OBSERVATION, SERVICE_RECEIPT, REQUEST_RECEIPT.
Each kind has a typed payload adapter; unsupported kinds rejected. No arbitrary code.

```text
receive(event):
 validate_schema_bounds_digest_and_session(event)
 if event_id already seen:
     if digest identical: return DUPLICATE_NOOP
     else: quarantine stream; return CONFLICT
 if seq <= committed_watermark: return OLD_OR_CONFLICT
 if seq != committed_watermark+1:
     buffer within bounded gap window; request resync; return GAP
 if event.clock > verified_native_clock: defer pending clock
 if expected_revision present and mismatches:
     reconcile against authoritative manager; return STALE_REVISION
 stage copy-on-write changes
 validate all invariants and references
 commit event+watermark+ledger delta in same revision
 publish immutable revision; invalidate dependent review keys
 drain contiguous buffered events subject to work budget
```

CLOCK updates authoritative campaign clock monotonically and is handled before events dependent on that clock; after rehost clock is restored with a new session. Buffer overflow stops acceptance of that stream until verified resync; never drop a ledger event and continue as if applied. Conflicting duplicate IDs cannot mutate records. Retain durable financial and native mutation receipts across restart, compact only with verified checkpoint coverage and stream watermark. A session change does not reset persistent transaction IDs.

## Invariants and reasons

Validate before publishing: unique IDs, valid references, own-base requirement for local inventory use, reserved<=owned, cash holds<=cash, no duplicate airframe reservation, no active native object mapped to multiple persistent IDs, terminal loss irreversible, monotonic clock and revision, no completion on mere submission. Reason codes: INVALID_SCHEMA, WRONG_SESSION, DUPLICATE_NOOP, CONFLICT, GAP, STALE_REVISION, UNKNOWN_INFORMATION, UNSUPPORTED_NATIVE, INSUFFICIENT_CASH, INSUFFICIENT_STOCK, RESOURCE_RESERVED, DEPENDENCY_PENDING, NATIVE_PENDING, NATIVE_REJECTED, RECEIPT_UNCERTAIN, OBJECTIVE_OBSOLETE. Add structured details, not parsing free text to determine state.

Acceptance: F01–F05 in reference fixtures. Mapping current checkpoints requires actual code audit; none is implemented by this document.
