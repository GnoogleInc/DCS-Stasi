# 08 — Operation closure and after-action accounting

Covers S08 and D146. This module reconciles verified simulator outcomes,
not tactical methods. It produces outcome categories, ledger-derived
cost summaries and explicit review reasons. It does not authorise new
combat tasks.

## Record contract

OperationDefinition {id, revision, authorised_budget:Money,
  objectives:[{id, weight:positive integer, completion_receipt_kind}],
  accepted_at:Time}
OperationOutcome {operation_id, definition_revision, closed_at:Time,
  outcome:enum, completed_weight:Count, total_weight:Count,
  observed_loss_count:Count, lost_asset_value:Money,
  consumed_store_value:Money, incurred_service_cost:Money,
  cost:Money, variance:signed integer, evidence_complete:bool,
  receipt_ids:sorted unique list, causes:Map<entity_id,Known<Cause>>}

Definition is immutable once accepted. Positive weights, unique IDs,
checked totals; no empty objectives. Only explicitly declared supported
completion receipts count. Loss attribution may be UNKNOWN independently
of verified loss or completion. Record broad historical event categories
from validated native evidence; do not infer an attacker, location or
cause from absence.

## Algorithm

```text
close_operation(definition, verified_receipts, closure_state):
    require accepted immutable definition
    receipts = deduplicate_by_persistent_receipt_id(verified_receipts)
    reject conflicting duplicates
    require each receipt belongs to operation or has verified attribution

    total = checked_sum(objective.weight for objective in definition)
    completed = checked_sum(weight for unique verified completed objective)
    require 0 <= completed <= total
    losses = unique_verified_loss_entity_ids(receipts)
    loss_value = sum(verified_accounting_value for each loss)
    store_value = sum(verified_consumption_value for unique issue receipts)
    service_cost = sum(verified_incurred_cost for unique service receipts)
    # If a required monetary value is unknown, cost and variance are UNKNOWN.
    cost = checked_sum(loss_value, store_value, service_cost)
    variance = checked_signed_subtract(cost, authorised_budget)

    if cancelled_before_execution:
        outcome = ABORTED
    else if required_outcome_evidence_incomplete:
        outcome = UNCONFIRMED
    else if completed == total:
        outcome = COSTLY_SUCCESS if losses not empty else SUCCESS
    else if completed > 0:
        outcome = PARTIAL_SUCCESS
    else:
        outcome = FAILURE

    persist_outcome_once(operation_id, definition_revision, result)
    publish_review_reason(outcome, evidence_status, variance)
```

A closure record is a revisioned immutable result; later verified
evidence produces a new linked revision, not a second debit. If costs
are unknown, report known subtotal separately and do not publish it
as total. Replacement value measures asset loss, not a fresh payment.
No change to actual cash from this module. Record consumption separately
from purchase transactions to avoid confusing acquisition cost and
operation cost. If attribution is shared across operations, assign
cost through a single verified accounting rule; do not count the same
receipt in two aggregate totals.

## Review eligibility

An unsuccessful or unknown outcome does not automatically resubmit
the task. Generate an administrative review with reason
EVIDENCE_INCOMPLETE, NATIVE_VALIDATION_REQUIRED, RESOURCE_REVIEW or
OUTCOME_REVIEW as appropriate. Preserve the objective and existing
binding commitments. Repeated review of an unchanged failed proposal
must not create another native request. Only a revised proposal
submitted to common validation can proceed. Acceptable cost thresholds,
retry timing and detailed native mission profiles remain open.

## Exact worked cases

Definition weights A=2 and B=3, budget=100000. Both completed, one
verified lost asset valued 65000, verified consumption 12000 and service
3000 -> COSTLY_SUCCESS, completion 5/5, cost 80000, variance -20000.
Actual treasury does not change merely because this report is produced.
Only A completed with evidence complete -> PARTIAL_SUCCESS, 2/5.
No verified completion and incomplete evidence -> UNCONFIRMED, not
FAILURE. Duplicate receipt cannot increase either weight or cost.

F31–F35 extend reference fixtures. Native outcome and receipt attribution
support must be tested before live integration.
