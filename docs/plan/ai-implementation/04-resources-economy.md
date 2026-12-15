# 04 — Resources, reservations and financial forecasting

Covers S01, S04, S09, S12. One financial authority, initially existing host ledger. All examples use invented generic SKUs and administrative/benign logistics tasks. No combat loadout or tactical selection policy specified.

## Reservation transaction

ResourceRequest {task_id, attempt, priority_bp, dependency_versions, airframe_ids, stock[(base,sku,count)], cash_hold, required_native_validation}. Combine duplicate stock keys before validation with checked arithmetic. Reject duplicate airframe ID in request. Cash hold is unpaid commitment; already debited money cannot also be held. A planned reserve is not binding.

```text
allocate_batch(requests):
 sort descending priority_bp, then task_id, then attempt
 for req:
    if request_key already exists: return existing status
    if dependency_versions_changed: reject STALE_REVISION
    if gates not MET: defer
    for each airframe:
       require owned, eligible_verified, not already reserved
    for each stock key:
       available = owned - held
       require available >= requested
    require cash - binding_cash_holds >= req.cash_hold
    require approved reserve policy (ordinary or explicit exception)
    if any failed: return all blockers; change nothing
    atomically commit reservation and request journal entry
```

On verified paid receipt: apply debit and inventory credit once in same transaction, reduce corresponding cash hold by actual debit. On verified issue: decrement owned and related reserved counts once. On confirmed release without mutation: subtract holds, never add physical stock. Uncertain request holds remain until native reconciliation. Validate resulting state before publish. Partial verified receipt only adjusts supported quantities; unresolved remainder remains held. An identical idempotency key with different payload is CONFLICT, not new purchase.

Compatibility catalogue entries declare model/task schema IDs, store identifiers and native validation status/version. Reject unknown or incompatible combinations; do not fill in missing profile data from assumptions. Missing inventory for declared task requirement q = max(0,q-(owned-held)). Existing ready assets considered in review; owning something is not proof of readiness. Price = sum(missing_count * verified_current_unit_price), checked integer. Missing price => UNKNOWN_INFORMATION. No automatic first model or cheapest-only fleet policy. The template is validated by native manager; this module only computes declared requirements and cost.

## Forecast

Use integer money, campaign seconds, and rational fixed-point rate (currency per interval). Default reference test interval 3600 seconds. Each completed interval sums paid receipts classified recurring (ammunition, supported paid servicing; fuel economy remains unlimited D23). Exclude one-off acquisitions. Do not treat missing receipts as zero expenditure. For equal intervals rate_next=round_half_up((7*previous+3*observed)/10); initialize with first complete interval. For unequal intervals convert to a common rate using checked rational arithmetic. Only update on closed verified interval, not repeated display refresh.

```text
forecast(t0, horizon, candidate_plan):
 B = cash - unpaid_binding_cash_holds
 for bucket in chronological order:
    B += expected_income_at_verified_game_schedule(bucket)
    B -= recurring_forecast_not_already_debited_or_held(bucket)
    B -= planned_one_off_cost_not_already_held(bucket)
    output B  # signed; negative means forecast shortfall
```

When estimating a candidate purchase time, omit that candidate from prior planned debits; insert once at first period where price fits desired reserve and all subsequent scheduled binding commitments remain covered over horizon. Future expected income is never authorization to spend now. Test horizon finite; outside is UNFUNDED_IN_HORIZON, not 'never affordable'. If estimated balance negative, flag shortfall and review revisable plans. Never alter actual balance via forecast.

```text
review_purchase(plan):
 headroom = max(0, cash - unpaid_binding_cash_holds)
 if price > headroom: defer INSUFFICIENT_CASH
 if price + desired_nonoverlap_reserve <= headroom: eligible_for_payment_review
 else if explicit_exception_approved:
     revise_uncommitted_plans; record reserve drawdown
     eligible_for_payment_review
 else: defer PLANNED_RESERVE
```

Exception criteria are an open gameplay policy; initial test requires explicit approved exception token. Cannot cancel binding transactions to fund another. Do not claim an automatic strategic exception algorithm is complete.

## Examples

Cash 250000, no holds, income 100000/hour, recurring 45000/hour, price 180000, desired reserve 75000: now requires 255000 -> not ordinary affordable. At hour 1 forecast 305000 -> eligible forecast period 1. Actual purchase at t0 only under an approved reserve exception. With binding hold 100000, actual headroom 150000 -> cannot buy even with exception.

Rate previous 45000, last verified recurring 60000 -> 49500. A 180000 one-off aircraft receipt excluded. Stock owned 12 held 5 request 8 -> reject; request 7 -> can hold all remaining, owned remains 12 until issue. F16–F21.
