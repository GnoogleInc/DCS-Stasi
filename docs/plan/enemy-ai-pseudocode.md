# Enemy AI — unified pseudocode specification

15 December 2026. Language-neutral design for a standalone host engine.
Companion to [S01–S13](enemy-ai-scenarios.md), [owner decisions](decisions.md)
and [external engine](external-campaign-engine.md). D131–D152 define owner
direction; algorithms below are proposed engineering rules, not working
features or verified native DCS capabilities. C++ is a candidate; no
language-specific rewrite is assumed. No ML, LLM or remote inference.

Scope: campaign state, game objective review, economic planning,
generic task dependencies, native assignment compatibility, persistence
and integration. Combat behavior remains within validated native simulator
tasks; target-specific weapon employment, interception, attack routing
and defensive placement tactics are not specified. A score is a review
priority, not a predicted combat outcome or execution authorization.

For detailed typed contracts, algorithms, reference defaults and exact
fixture expectations, see [module implementation specifications](ai-implementation/README.md).

## 1. State, types and invariants

```text
enum Evidence = UNKNOWN, VERIFIED, STALE, CONFLICTING
enum Gate = MET, UNMET, UNKNOWN, UNSUPPORTED
enum TaskState = PENDING, RESERVED, SUBMITTED, VERIFIED_ACTIVE,
                 VERIFIED_COMPLETE, FAILED, HELD, CANCELLED
enum AirframeState = RESERVE_UNVERIFIED, AVAILABLE, PREPARING,
                     DEPARTING, ACTIVE, RETURNING, SERVICING,
                     HELD, LOST, INACCESSIBLE

WorldRevision:
    campaign_id, revision, campaign_seconds, session_id
    own_sites, static_site_catalogue
    own_airframes, own_local_stock, treasury
    faction_observations, regional_history
    objectives, operations, task_index
    binding_commitments, provisional_plans, reservations
    transaction_receipts, native_request_journal

Observation:
    source_session, event_id, source_id, observed_at
    evidence_class, identified_type_or_unknown
    native_observation_fields, last_seen, expiry, historical_only

Objective:
    persistent_id, kind, game_scope, status
    review_priority, evidence_revision, reasons
    operation_ids, next_review, dependency_keys

Task:
    persistent_id, operation_id, template_id
    predecessor_ids, required_game_gates
    resource_requirements, completion_evidence
    state, request_id, revision, reason

NativeRequest:
    campaign_id, session_id, request_id, state_revision
    operation_id, task_id, entity_id, expected_entity_state
    whitelisted_action, validated_payload_reference

Receipt:
    request_id, session_id, outcome, verified_evidence, event_id
```

Use integer game currency, nonnegative counts and campaign seconds.
Missing telemetry is unknown, not zero, ready, clear or destroyed.
Authoritative ledgers and native entity identities have one writer.
Cash >= 0; each resource reserved at most once; stock cannot be negative;
each persistent physical entity maps to at most one active native object;
completion requires a verified receipt. Native ID is session-scoped.
Host streaming proximity is not faction intelligence. The planner gets
a read-only faction projection, never the full host census.

## 2. Host event loop and work scheduling (S01, S11)

```text
FUNCTION on_start():
    state = restore_last_verified_checkpoint()
    reconcile_pending_receipts_and_native_session()
    reconcile_airborne_restoration()  # section 11
    publish_read_only_faction_revision()
    enqueue_initial_objective_reviews()

FUNCTION receive_event(event):
    IF invalid_schema_or_wrong_session(event): reject
    IF event_id_already_seen(event): return
    IF conflicts_with_verified_receipt(event):
        hold_affected_record_for_review()
        return
    apply_event_to_authoritative_manager(event)
    mark_affected_dependency_keys_dirty(event)
    record_event_once(event)
    publish_consistent_revision()

FUNCTION planner_cycle(snapshot, work_budget):
    assert snapshot_is_immutable
    enqueue_due_periodic_reviews(snapshot.campaign_seconds)
    process_dirty_financial_and_observation_summaries()
    WHILE queue_not_empty AND work_budget_remaining:
        item = pop_next_stable_review()
        IF item.input_revision_changed:
            refresh_inputs_or_restart_incremental_review()
        evaluate_review_item(item)
        IF unfinished: retain_cursor_and_requeue(item)
    publish_proposals_with_input_revision()
    allocate_resources_from_current_authoritative_revision()
    publish_diagnostics()

FUNCTION native_tick():
    ingest_bounded_whitelisted_requests_without_waiting()
    process_native_requests_through_shared_managers()
    publish_verified_events_and_receipts()
```

Dependency index: key -> affected review IDs. Coalesce duplicate dirty
entries. Stable queue order uses due time, review class, persistent ID;
use a fair continuation rule so unfinished reviews are not starved.
Refresh interval and work budgets remain configurable and unmeasured.
Budget limits work per cycle, not strategic activity or sortie count.
Measure host evaluation latency, queue age, native overhead and bridge
latency separately. No native DCS API calls from host workers.

## 3. Intelligence and historical activity (S03, S06)

```text
FUNCTION ingest_observation(report):
    require native_verified_source AND correct_faction
    require 0 <= report.campaign_seconds <= current_campaign_seconds
    deduplicate_by_source_session_and_event_id()
    preserve_identification_and_position_as_separate_fields()
    update_observation_only_if_newer_verified_evidence()
    publish_faction_private_revision()

FUNCTION freshness(record, now):
    IF missing_record: return UNKNOWN
    quality = configured_quality[record.evidence_class]
    age = now - record.last_seen
    require age >= 0 AND expiry > 0
    return quality * max(0, 1 - age / expiry)

FUNCTION regional_history(region, now):
    recent = min(100, 100 * unique_reports_in_recent_window / reference)
    history = min(100, 100 * unique_reports_in_history_window / reference)
    confidence = normalized_recorded_history_duration()
    IF confidence < history_minimum: return INSUFFICIENT_HISTORY
    IF recent >= active_threshold AND history >= active_threshold:
        return ESTABLISHED
    IF recent >= active_threshold: return EMERGING
    IF history >= active_threshold: return RECOVERING
    return QUIET

FUNCTION classify_incident(event):
    previous = regional_summary_before_event(event.region)
    IF previous == ESTABLISHED: classification = EXPECTED
    ELSE IF previous == QUIET: classification = UNEXPECTED
    ELSE: classification = UNCERTAIN
    record_unique_event_and_classification()
    enqueue_regional_and_response_reviews()
```

Illustrative source quality (S06): identified observation 100,
unidentified observation 75, incident report 40. No contact or hidden
position is inferred from missing observations. Lost contact is not
confirmed destruction. Historical native IDs cannot be reused as current
identities after restart. Maintain bounded history and aggregate counters;
decay only with advancing campaign time. Windows and thresholds pending.

## 4. Strategic review and opening state (S01–S04)

Empty opening fleet: use verified treasury, own inventory and known
capabilities. No free or mandatory first aircraft, no fixed purchase
sequence. Generate recurring game objective reviews for expansion,
consolidation, information, reserve recovery and existing commitments.
A lack of information creates a review item, not a confirmed target.

```text
clamp100(x) = max(0, min(100, x))

FUNCTION strategic_review_scores(snapshot):
    activity = clamp100(100 * decayed_incident_count / incident_reference)
    cash_headroom = max(0, cash - binding_commitments
                           - nonoverlapping_planned_reserve)
    funds = clamp100(100 * cash_headroom / operating_budget_reference)
    intel = mean(normalized_observation_freshness_or_zero)
            if areas_exist else 0
    opportunities = clamp100(100 * verified_game_value / value_reference)

    scores[EXPANSION_REVIEW] =
        .30*(100-activity) + .25*funds + .20*intel + .25*opportunities
    scores[CONSOLIDATION] =
        30 + .40*activity + .30*(100-funds)
    scores[INFORMATION_REVIEW] = 25 + .60*(100-intel)
    scores[RESERVE_RECOVERY] = 15 + .45*(100-funds) + .25*activity

    return stable_descending_order(clamp_each_score(scores))

FUNCTION location_review_score(location):
    IF required_configured_values_unknown: return PENDING_INFORMATION
    value = .25*economic_value + .25*infrastructure_value
            + .30*configured_dependency_value + .20*existing_asset_value
    return clamp100(.45*value + .30*reported_activity + .25*readiness_gap)

FUNCTION update_objective_register(snapshot):
    FOR review_scope IN configured_game_review_scopes:
        scores = strategic_review_scores(snapshot)
        upsert_persistent_review_objectives(scores, review_scope)
    FOR objective IN affected_objectives:
        IF objective_no_longer_relevant: archive_with_reason()
        ELSE: enqueue_prerequisite_review()
```

All input components are normalized 0–100 with positive configurable
reference values; location dependency metadata is explicitly defined
game-economic and infrastructure relationships, not tactical route
inference. Unknown inputs do not establish eligibility. Opening neutral
locations with unknown current ownership remain investigation candidates.
Quiet reported activity can raise expansion review, but no scoring rule
grants territory. D147 revisable reserve supersedes earlier hard floor.
Scores and normalization are provisional, not validated balance.
Avoid resetting persistent objective identity on each update.

## 5. Operation graph and prerequisites (S12, S13)

```text
FUNCTION review_objective(objective, snapshot):
    IF objective_still_relevant == false:
        return ARCHIVE
    templates = validated_game_template_catalogue[objective.kind]
    IF templates_empty:
        return DEFER("no supported native template")

    FOR template IN bounded_catalogue_iterator(templates):
        graph = expand_declared_task_dependencies(template)
        IF cyclic(graph) OR invalid_task_schema(graph):
            reject_with_reason()
            continue
        IF review_work_budget_exhausted:
            retain_expansion_cursor()
            return PENDING
        FOR task IN graph:
            gates = evaluate_declared_game_requirements(task, snapshot)
            task.reason = list_non_met_gates(gates)
            task.status = PENDING
        retain_graph_for_common_resource_review()

FUNCTION advance_graph(operation):
    FOR task IN stable_topological_order(operation.graph):
        IF task.terminal OR task.has_outstanding_request: continue
        IF any(predecessor.state != VERIFIED_COMPLETE):
            defer(task, "dependency incomplete")
            continue
        IF any(required_gate != MET):
            defer(task, list_non_met_gates())
            continue
        publish_resource_request(task)

FUNCTION on_changed_requirement(key):
    FOR task IN reverse_dependency_index[key]:
        mark_pending_task_for_review()
        IF task.has_outstanding_native_request:
            reconcile_with_native_manager_before_releasing_resources()
    preserve_verified_completed_tasks_and_receipts()
```

Templates define generic supported game tasks and completion criteria.
The catalogue and native compatibility validator supply requirements.
No automatic creation of combat methods or target-specific task orders.
Native task issue is not task completion. Cycles invalid, oversized
template expansion must be bounded and diagnosed. A cancelled plan need
not cancel its strategic objective. Parallel tasks use distinct reservations.

## 6. Compatibility and allocation (S04, S12)

```text
FUNCTION compatibility_review(task, catalogue, inventory):
    FOR profile IN catalogue.supported_profiles(task.native_task_kind):
        IF profile.validation_status != VERIFIED:
            record_pending_validation(profile)
            continue
        IF not catalogue.valid_aircraft_and_store_schema(profile):
            reject(profile)
            continue
        calculate_missing_inventory_from_declared_requirements()
        calculate_game_purchase_cost_using_authoritative_prices()
        record_candidate_and_unmet_requirements()

FUNCTION allocate_requests(requests, ledger_revision):
    ordered = stable_sort(requests, review_priority_descending, task_id)
    FOR request IN ordered:
        IF request.input_revision_is_stale:
            requeue_for_review()
            continue
        IF request.already_reserved_or_submitted: continue
        IF any(request.required_gate != MET):
            defer_with_reason()
            continue
        IF not authority.can_reserve_exact_resources(request):
            defer("resource unavailable or already reserved")
            continue
        IF not authority.can_commit_actual_cash(request):
            defer("insufficient current cash")
            continue
        atomically_reserve_resources_and_create_request_journal_entry()
        publish_whitelisted_request()

FUNCTION on_native_receipt(receipt):
    require matching_session_request_and_entity
    IF already_applied(receipt): return
    IF queued: retain_reservation
    IF verified_applied: reconcile_authoritative_state_once()
    IF rejected_with_no_mutation: release_eligible_reservation()
    IF uncertain: hold_reservation_until_reconciled()
```

Resource keys include persistent airframe ID, local base/SKU/count,
cash commitment and native capacity where appropriate. No double
allocation. Existing compatible equipment considered before purchase
review, not automatically assumed ready. Paid local stock credits are
instant once verified. Purchases are not native aircraft registration.
Do not release uncertain requests on timeout or replay them blindly.

## 7. Financial forecast and plan changes (S09)

```text
FUNCTION update_recurring_rate(interval):
    require interval.hours > 0
    actual = deduplicated_recurring_paid_cost(interval) / interval.hours
    rate = actual if no_history else .70*previous_rate + .30*actual

FUNCTION forecast(snapshot, periods):
    balance = cash - unpaid_binding_commitments
    FOR period IN bounded_periods:
        balance += expected_income_from_verified_owned_sites(period)
        balance -= expected_uncommitted_recurring_cost(period)
        balance -= planned_one_off_cost_due_in(period)
        projected_balance[period] = balance

FUNCTION estimate_purchase_period(plan):
    FOR period IN forecast:
        IF projected_balance_without_this_plan(period)
           - plan.price >= desired_reserve(period):
            return period
    return UNFUNDED_IN_HORIZON

FUNCTION review_purchase(plan):
    available_now = max(0, cash - unpaid_binding_commitments)
    IF plan.price > available_now: return DEFER
    IF normal_purchase_respects_planned_reserve:
        return SUBMIT_FOR_PAYMENT_VALIDATION
    IF approved_exceptional_game_requirement:
        revise_uncommitted_plans()
        record_reserve_drawdown_and_affected_purchase_dates()
        return SUBMIT_FOR_PAYMENT_VALIDATION
    return DEFER
```

Use actual income cadence and fixed-point currency arithmetic. One-off
purchases excluded from recurring-rate estimate. Forecast excludes
expenses already debited and does not duplicate binding commitments.
No spend of forecast income before receipt. No hard unspendable reserve;
exception rule remains open. D23 fuel is economically unlimited,
onboard fuel finite. Forecast horizon, recurrence categories and
averaging weights are provisional.

## 8. Aircraft state machine and servicing (S05)

```text
ON validated_assignment:
    require verified_eligible_airframe AND unique_reservation
    mode = PARKING if loaded_base AND player_nearby else RUNWAY
    IF native_slot_unavailable: queue_without_spawn()
    ELSE: latch_mode_and_submit_to_shared_aircraft_manager()

ON verified_registration: transition_to_DEPARTING()
ON verified_takeoff: transition_to_ACTIVE()
ON validated_assignment_change: update_native_task_without_recreation()
ON verified_recovery_request: transition_to_RETURNING()

ON native_landing:
    require exact_identity_and_eligible_base
    IF loaded_base AND player_nearby:
        await_verified_parking_and_stationary_state()
    ELSE:
        await_verified_safe_ground_recovery()
    snapshot_remaining_resources_and_condition()
    request_native_retirement_once()

ON verified_native_retirement:
    reconcile_same_airframe_once()
    IF condition_unknown: state = HELD
    ELSE IF destroyed: state = LOST
    ELSE:
        duration = base_inspection
                 + ceil(missing_fuel_fraction * fuel_service_max)
                 + ceil(missing_store_fraction * stores_service_max)
                 + configured_repair_duration(condition)
        ready_at = campaign_seconds + duration
        state = SERVICING

ON service_review:
    IF now >= ready_at AND verified_required_service_receipts:
        state = AVAILABLE
    ELSE: retain_service_or_hold_reason()
```

Proximity affects detail only; latched native task is not deleted on
player movement. No airborne retirement on distance. No automatic
readiness from timer alone. Unknown fractions are not zero. Damage
repair model and coefficients require validation. Departure/arrival
native capacity, parking and physical conditions must be verified.
Loss of native identity is not automatically permanent destruction.

## 9. Base state and relocation (S07)

```text
ON verified_base_state_change:
    reconcile_ownership_separately_from_operational_state()
    invalidate_conflicting_pending_reservations()
    review_associated_aircraft_and_existing_assignments()
    enqueue_native_eligibility_reviews()

ON base_unavailable:
    FOR own_airborne_record_with_affected_home:
        alternatives = native_validated_friendly_recovery_options()
        IF alternatives_empty: retain_pending_recovery_review()
        ELSE: submit_eligible_recovery_request()
    reconcile_local_ground_inventory_through_ownership_manager()
```

No teleportation or free inventory credit. Recovery request is not
landing. Native task reassignment and recovery validation remain
prerequisites. S07 specifies owner direction and test cases.

## 10. After-action review (S08)

```text
FUNCTION evaluate_closed_operation(op):
    IF cancelled_before_execution: outcome = ABORTED
    ELSE IF required_outcome_evidence_missing: outcome = UNCONFIRMED
    ELSE:
        require total_planned_objective_weight > 0
        completion = verified_completed_weight / total_planned_weight
        require 0 <= completion <= 1
        IF completion == 1:
            outcome = COSTLY_SUCCESS if verified_losses else SUCCESS
        ELSE IF completion > 0: outcome = PARTIAL_SUCCESS
        ELSE: outcome = FAILURE
    cost = verified_replacement_value + consumed_store_value
           + incurred_service_cost
    variance = cost - authorised_budget
    record_outcome_once(outcome, cost, variance, evidence)
    record_supported_loss_category_or_unknown()
    IF unchanged_failed_proposal AND no_relevant_evidence_change:
        defer_with_reason()
    ELSE:
        enqueue_common_objective_and_prerequisite_review()
```

Freeze objective definition at acceptance. Monetary costs are evaluation
metrics; replacement value is not an additional cash debit. Keep cause,
completion and cost separate. Do not infer cause or generate tactical
adaptation from historical loss. Review does not automatically authorize
a retry. Retry timing and acceptable cost thresholds remain open.

## 11. Persistence and restoration (S10, D149)

```text
ON checkpoint:
    collect_consistent_verified_native_and_ledger_revision()
    validate_ids_counts_clock_and_receipts()
    write_temporary_revision_and_verify_digest()
    atomically_publish_revision()
    retain_previous_valid_revisions()

ON restart:
    load_last_complete_verified_revision()
    restore_campaign_clock_without_offline_advancement()
    reconcile_binding_commitments_and_pending_requests()
    FOR saved_airframe IN saved_airborne_records:
        IF duplicate_identity_or_invalid_essential_state:
            hold_for_review()
        ELSE IF native_saved_state_supported:
            reserve_same_persistent_identity()
            recreate_with_saved_fuel_and_remaining_loadout()
            await_verified_registration_and_assignment()
        ELSE: hold_for_review()
    resume_only_after_startup_reconciliation()
```

Use last checkpoint, not assumed shutdown position. D149 permits
omitting physical damage on surviving restored airborne aircraft;
permanent losses and ground service progress persist. No additional
paid issue for already owned remaining stores. If native payload
granularity cannot represent remaining stores, hold essential state
rather than replenish it. No offline income, servicing or intel ageing.
Exact native restoration remains unverified.

## 12. External map and streaming boundary (S11)

```text
FUNCTION load_static_map(cache_key):
    IF validated_cache_exists: use_read_only_tiles()
    ELSE: mark_cache_unavailable_and_request_export_review()

FUNCTION accept_export_tile(tile):
    validate_schema_bounds_version_and_checksum()
    store_tile_once()
    mark_incomplete_or_complete_coverage()

FUNCTION review_streaming(entity, host_rendering_inputs):
    IF active_airborne: retain_native_representation()
    ELSE:
        apply_existing_game_streaming_eligibility()
        IF transition_required:
            submit_to_shared_native_manager()
            reconcile_only_after_verified_receipt()

FUNCTION general_navigation_request(request):
    require supported_noncombat_navigation_schema
    consult_static_cache_and_game_navigation_data()
    submit_proposed_geometry_for_native_validation()
    IF native_validation_unavailable_or_rejected:
        record_pending_or_invalid()
```

Map cache uses native coordinate convention and versioned static
elevation/surface/road data; no guessed proprietary format. Generic
navigation, logistics and map display only; no attack routing or
threat-avoidance optimization. Native terrain/placement authority
remains final. Player proximity never enters faction planner input.
No virtual combat or unverified state transitions.

## 13. Implementation and regression gates

1. Typed read-only checkpoint adapter, event deduplication and invariant
   checks; compare current Python lab against recorded/synthetic fixtures.
2. Pure review functions with deterministic ordering and explicit reason
   codes; replay S01–S13 acceptance cases without native mutation.
3. Generic DAG scheduler, reservation and financial forecast tests,
   including duplicate receipts, stale revisions and interrupted writes.
4. Optional standalone C++ equivalent, only after profiling; identical
   input fixtures must produce equivalent review results. Benchmark
   median/p95/max, memory, queue age and throughput.
5. Native terrain cache/export, lifecycle, readback, request/receipt and
   startup reconciliation tests; do not replace live authority until
   verified. Preserve normal fresh-campaign release workflow.

Still open: task schema/profile contents, exact thresholds, reserve
exception policy, forecast windows, service coefficients, native
telemetry and remaining-loadout restoration support, terrain cache
resolution, IPC selection and actual native capacity. None of the
pseudocode constitutes a live test result. No gameplay code changed.
