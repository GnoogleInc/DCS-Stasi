# AI acceptance scenarios — living specification

15 December 2026. These are intended DCS game behaviours, not implemented
features or passed tests. See [AI design](enemy-ai-design.md).

See also [unified pseudocode](enemy-ai-pseudocode.md) for the shared
state, calculation and scheduler specification across all scenarios.

## Scenario format

For each discussed scenario, record the owner's accepted behaviour,
available inputs, readable pseudocode, expected outcomes and rejection
cases. Mark proposed logic separately from agreed requirements. Use the
same names for common planner interfaces across scenarios. Pseudocode is
a specification, not evidence of implementation.

## Shared decision loop (proposed pseudocode)

```text
WHEN campaign_ready:
    load_verified_snapshot()
    initialise_objectives()
    mark_objectives_dirty()

WHILE campaign_running:
    ingest_verified_events()
    update_read_only_world_state()
    expire_stale_reports()
    review_existing_operations()
    mark_affected_objectives_dirty()

    IF decision_event OR periodic_review_due:
        proposals = evaluate_dirty_objectives_within_budget()
        rank_proposals_by_utility(proposals)

        FOR proposal IN ranked_proposals:
            IF prerequisites_valid AND resources_available:
                reserve_and_submit_for_validation(proposal)
            ELSE:
                record_unmet_requirements_and_defer(proposal)

        record_decisions_and_reasons()
```

Only the authoritative execution and accounting managers may commit
orders. Reservations must not overlap; a proposal or reservation does
not mean a native mission has started. Failed validation returns to
review, without duplicate spending or spawning. Bounded work per cycle
and deterministic ordering remain mandatory.

## S01 — Opening campaign (owner-approved direction D139)

Initial conditions: Red owns its scenario territory, treasury and opening
ground assets. Its aircraft inventory starts empty; do not grant a free
opening fleet or enforce a fixed first aircraft purchase. The actual
opening treasury and sites come from campaign configuration, not this
test specification. Opponent equipment is unknown unless observed.

Expected behaviour:
- Evaluate own inventory and missing capabilities on the first ready
  checkpoint, even if no player has acted.
- Select its own opening priorities, including collecting information
  when it is insufficient. It may defer expensive commitments while
  waiting for evidence, but must not deadlock waiting for perfect data.
- Derive purchase requirements from justified game assignments and
  current budget. Re-evaluate outstanding plans when evidence changes.
- Red aircraft and ammunition purchases enter owned local inventory
  immediately after a successful paid transaction. There is no artificial
  physical supplier delivery time for these purchases. Native readiness,
  aircraft spawning, registration and mission validation are separate.
- Preserve finite resources, revisable reserves (D147), compatible stores and
  duplicate-transaction safeguards. No hidden Blue inventory access.

### S01 pseudocode (proposed)

```text
ON first_ready_checkpoint:
    inventory = read_own_inventory()
    funds = read_own_treasury()
    knowledge = read_verified_intelligence()
    objectives = generate_initial_objectives(inventory, knowledge)

    IF information_insufficient:
        include_information_review_objectives()

    FOR objective IN objectives:
        requirements = evaluate_game_prerequisites(objective)
        IF requirements_unknown:
            defer_with_reason(objective)
        ELSE IF resources_available:
            propose_for_validation(objective)
        ELSE IF missing_resources_affordable:
            propose_purchase_for_review(objective)
        ELSE:
            defer_with_reason(objective)

    rank_competing_proposals()
    reserve_resources_without_double_allocation()
    submit_selected_proposals_for_validation()
```

No mandatory initial aircraft model or purchase order. Unknown readiness
and unsupported native capabilities remain blocked. A validated paid
purchase credits inventory immediately, not native mission completion.
The existing transaction manager remains responsible for payment,
idempotency and stock changes.

Acceptance fixtures (not yet automated):
1. Empty fleet, enough funds: produce explainable capability review;
   no mandated first purchase or free airframe.
2. Empty fleet, insufficient funds: defer unaffordable commitment.
3. Missing evidence: retain unknown state and allow information-gathering
   objectives; do not fabricate a contact.
4. Changed evidence: refresh outstanding objective and resource review.
5. Identical verified snapshot: deterministic decision output and no
   duplicate transaction.
6. Successful future procurement receipt: inventory is available without
   simulated delivery delay; does not imply native aircraft readiness.

Existing code buys one aircraft per configured decision interval,
uses fixed role priorities and batches ammunition purchases. Instant
inventory credit is already distinct from the decision interval.
Replacing that fixed sequence with planned requirements is future work;
the owner has not specified an exact transaction throughput or update
interval. This is a design-only update.

## S02 — Quiet campaign and voluntary expansion (D140)

Owner direction: Red may actively claim other campaign locations when
reported opposition is low. Player inactivity itself is not an AI input.
Red considers expansion alongside consolidation, information gathering
and reserve recovery. No absence of reports proves an area is clear.

### Proposed decision calculation

Use bounded 0–100 game-policy inputs, calculated from the validated
faction-private snapshot:

- activity: decaying aggregate of verified own-site incident reports,
  normalized against a configurable saturation point. A low value is
  low *reported* activity, not a clearance certificate.
- funds: 100 times uncommitted spendable cash divided by a configurable
  reference operating budget, capped at 100. Subtract the planned reserve
  and all existing reservations first.
- intel: mean freshness of relevant observation records, with missing
  records contributing zero. This is observation coverage, not a
  probability of safety or a claim about current ownership.
- opportunities: normalized aggregate game value of eligible, known
  expansion opportunities. Opening neutral sites of unknown current
  ownership are investigation candidates only. No hidden ownership lookup.

The initial arithmetic is a proposal for tuning, not a validated
probability of mission success.

```text
clamp100(x) = min(100, max(0, x))

FUNCTION review_priorities(snapshot):
    activity = clamp100(100 * decayed_incidents / incident_reference)
    spendable = max(0, cash - planned_reserve - existing_reservations)
    funds = clamp100(100 * spendable / operating_budget_reference)

    FOR each relevant observation area:
        freshness = 0 if no verified report exists
        ELSE clamp100(100 * (1 - report_age / report_TTL))
    intel = mean(freshness_values) if any areas else 0

    opportunities = clamp100(100 * eligible_game_value / value_reference)

    score["expansion_review"] =
        0.30 * (100 - activity) + 0.25 * funds
        + 0.20 * intel + 0.25 * opportunities

    score["consolidation"] =
        30 + 0.40 * activity + 0.30 * (100 - funds)

    score["information_gathering"] = 25 + 0.60 * (100 - intel)

    score["reserve_recovery"] =
        15 + 0.45 * (100 - funds) + 0.25 * activity

    RETURN stable_sort_by_descending_score(clamp_all(score))
```

Reference budgets, incident saturation, observation expiry and opportunity
value normalization must be positive configurable game values. Weights
are deliberately simple, provisional and explainable. Reuse existing
verified report expiry and treasury conventions rather than independent
authoritative ledgers.

### Proposed allocation and verification

```text
FOR priority IN review_priorities(snapshot):
    FOR proposal IN bounded_game_proposals(priority):
        IF proposal is unsupported by current game implementation:
            record_blocked(proposal, "unsupported")
        ELSE IF required information is missing:
            record_pending_information(proposal)
        ELSE IF required resources exceed uncommitted availability:
            record_deferred(proposal, "insufficient resources")
        ELSE IF existing reservations conflict:
            record_deferred(proposal, "resource already allocated")
        ELSE:
            reserve_and_submit_for_validation(proposal)

ON verified game ownership change:
    reconcile territory and income through authoritative managers
    mark affected objectives dirty
```

For expansion review, consider the abstract economic value of a campaign
site, its verified eligibility and the opportunity cost of its required
resources. Keep unknown sites in information review, not an executable
capture list. No score overrides native capture rules, ownership
verification, finite inventory or required information. Other eligible
objectives may proceed concurrently when resources do not conflict.

Illustrative quiet-state inputs (activity=10, funds=70, intel=65,
opportunities=80): expansion review 77.5, consolidation 43, information
gathering 46, reserve recovery 31. The first score ranks review, not
permission to launch an operation.

### Acceptance fixtures (not yet automated)

1. Low reported activity, available funds and verified opportunities:
   expansion review can outrank routine consolidation.
2. No reports at all: knowledge remains unknown, no fabricated clearance
   or current site ownership; information review is available.
3. High recent losses or depleted funds: recompute priorities; no
   unaffordable proposal is accepted, even if its utility score is high.
4. Concurrent proposals require the same resource: one reservation only.
5. A site changes ownership: only a verified game capture changes
   treasury income or territory.
6. Identical snapshots produce identical rankings and reasons; stale
   reports lose influence without changing historical evidence.

Current neutral expansion/ownership execution is not established as a
working feature. This scenario is a specification only.

## S03 — Regional history and unexpected incidents (D141)

Owner direction: distinguish unexpected incidents from recurring activity
and established game frontlines. Red begins without an established history.
Over time it retains regional incident records and uses them to review
defence investment and routine game assignments. An unexpected incident
in an otherwise quiet region should prompt a timely review of the QRF
and observation queues. All assignments remain subject to existing native
readiness and budget gates. Unobserved opponents remain unknown.

### Proposed regional memory calculation

Maintain a bounded aggregate of verified incident reports per game region.
Separate historical frequency from current activity. Update on verified
events and campaign time, not wall-clock time while the game is stopped.

```text
ON periodic_regional_review:
    FOR region IN known_campaign_regions:
        recent = normalized_report_count(region, recent_window)
        history = normalized_report_count(region, history_window)
        confidence = normalized_history_coverage(region)

        IF confidence < history_minimum:
            regional_state = "insufficient history"
        ELSE IF recent >= active_threshold AND history >= active_threshold:
            regional_state = "established activity"
        ELSE IF recent >= active_threshold:
            regional_state = "emerging activity"
        ELSE IF history >= active_threshold:
            regional_state = "recovering"
        ELSE:
            regional_state = "quiet"

ON verified_incident:
    previous = read_regional_summary_before_event()
    record_incident_once()

    IF previous.confidence < history_minimum:
        classification = "uncertain / unexpected"
    ELSE IF previous.state == "established activity":
        classification = "expected"
    ELSE IF previous.state == "quiet":
        classification = "unexpected"
    ELSE:
        classification = "uncertain"

    mark_regional_objectives_dirty()
    mark_response_queue_dirty()
    record_classification_and_evidence()
```

Normalized report count = min(100, 100 * verified unique report count /
positive configurable reference count). History coverage measures the
available duration of a region's recorded game history, not certainty that
no enemy exists. Use stable event IDs to prevent repeated checkpoints
from inflating counts. Exact windows and thresholds are provisional.
Classification uses the prior snapshot, so the current event cannot
itself establish an expected pattern.

### Response and verification requirements

Review an unexpected incident without treating it as a confirmed target
or knowing who caused it. Consider existing game response and observation
assignments through the common proposal interface. Routine defence
development should reflect sustained regional game activity rather than
a single old incident. Do not infer precise hidden positions or routes
from an incident; a reported contact and its uncertainty remain distinct
from actual native detection. No unsupported new combat or capture action
is authorized by this classification.

### Acceptance fixtures (not yet automated)

1. Opening incident without history: uncertain/unexpected, never a
   pre-established frontline.
2. Repeated verified incidents across review windows: established
   regional activity; retain past losses separately.
3. Incident in a previously quiet region: unexpected classification
   using the pre-event snapshot, not a global reassessment of every area.
4. Activity subsides: recent score decreases while history remains
   available; no indefinite ongoing-incident assumption.
5. Duplicate checkpoint: no duplicate incident or resource commitment.
6. Hidden opponent position and destination are absent from the
   faction-private planner input.
7. Unavailable response resources: record deferred review, no free
   aircraft, stores or fabricated native mission.

This is a design-only update. Regional history parameters, response
policy, persistent report schema and native task support remain open.

## S04 — Competing regional requirements and consequences (D142)

Owner direction: Red chooses which game locations to defend according to
importance, current defensive capability, feasibility of additional
commitments and consequences of an unsupported or lost location. No
guaranteed equal regional resource distribution. The same finite resource
cannot be assigned to competing objectives. Review the effect on other
campaign systems, rather than only the directly affected site's income.

Use abstract campaign dependencies (income, factory discounts, stock
access, headquarters continuity and other explicitly defined game
relationships). No hidden opponent telemetry. Dependency links are
scenario metadata, not inferred real-world tactical routes.

### Proposed decision calculations

All component scores are normalized game values in [0,100]. Inputs and
weights are provisional; unknown values remain explicitly unresolved.

```text
location_value =
    0.25 * economic_value
    + 0.25 * infrastructure_value
    + 0.30 * dependency_value
    + 0.20 * existing_asset_value

review_priority =
    0.45 * location_value
    + 0.30 * reported_activity
    + 0.25 * readiness_gap

FUNCTION evaluate_competing_requests(snapshot):
    FOR request IN outstanding_requests:
        record_review_priority(request)
        record_game_dependencies(request)
        record_missing_requirements(request)

    FOR request IN stable_descending_priority_order:
        IF required_data_unknown OR native_support_unverified:
            defer_with_reason(request)
        ELSE IF resources_available AND reservations_do_not_conflict:
            reserve_and_submit_for_validation(request)
        ELSE:
            defer_with_reason(request)

    retain_unfulfilled_objectives()
    mark_affected_requests_dirty_on_verified_change()
```

Review is not execution authority. Existing commitments must be
reconciled through authoritative managers before resources are released.
A proposed reassignment never makes resources available twice.
Record the game-system consequences of any deferred request and expose
them in host diagnostics. The dependency representation and exact
normalization rules require further design. Do not claim quantitative
combat success or actual coverage from these review scores.

### Acceptance fixtures (not yet automated)

1. Two requests share one finite resource: at most one reservation.
2. High-value location with incomplete native readiness: review may be
   high priority but execution remains blocked.
3. Loss of a game dependency: dependent administrative records are
   marked dirty and recalculated from confirmed ownership.
4. A location with little direct income but substantial configured game
   dependencies can rank above a higher-income location.
5. Deferred request retains its reason, and is reconsidered when verified
   availability changes.
6. Same snapshot yields stable priority order; no automatic financial
   grant or native group creation from scoring.

## Deferred feature — Adaptive regional development

Owner discussion: retain aggregate native-detected game air activity and
allow future mobile defensive groups, helicopter transport and ammunition
support within the existing finite campaign mechanics. This is a deferred
game feature, not an implemented system. Requires persistent observation,
shared ground movement, transport and inventory managers first. No host
flight-path tracking of undetected players. Detailed allocation and
placement behavior is not specified here.

## S05 — Proximity-dependent ground lifecycle and condition-based service (D143)

Owner direction: at an actively loaded airbase with nearby players, Red
aircraft depart from parking and taxi, and recover via taxi/parking.
At a remote base use native runway departure, and recover after native
landing without a full parking taxi sequence. Flights remain native and
physical in either mode. Service turnaround depends on actual aircraft
condition and replenishment needs, not one fixed delay.

### Proposed departure/recovery policy

Use the shared aircraft manager's verified identities, runway/parking
availability and registration checks. Player proximity is a rendering
and simulation-detail input only; it never enters Red intelligence or
strategic decisions. Reuse existing native departure/landing checks.
Distance thresholds, loaded-base semantics and hysteresis require
validation. Do not switch modes by deleting an existing native aircraft.

```text
ON departure_requested:
    IF base_loaded AND player_nearby:
        mode = PARKING
    ELSE:
        mode = RUNWAY

    IF native_departure_slot_unavailable:
        queue_departure()
    ELSE:
        latch_mode_for_departure()
        submit_to_shared_aircraft_manager()
        await_verified_registration_and_takeoff()

ON native_landing_observed:
    confirm_exact_aircraft_and_eligible_airbase()
    IF base_loaded AND player_nearby:
        wait_for_verified_parking_and_stationary_state()
    ELSE:
        wait_for_verified_safe_ground_recovery()

    snapshot_condition_and_remaining_stores()
    request_shared_retirement_once()
    WHEN native_absence_confirmed:
        credit_same_airframe_to_servicing_once()
```

Never credit an airframe merely on a landing event. No recovery while
airborne, moving unsafely, identity uncertain or native deletion pending.
No forced airborne fallback from a blocked departure as a normal policy.
Existing fallback behaviour requires review in implementation. A player
entering/leaving proximity does not restart or duplicate a native task.
For observed recovery, parking completion support must be validated;
if native taxi/parking cannot be confirmed, keep the record pending.

### Proposed turnaround calculation

Use game-specific configurable service durations; do not assume exact
native damage classification or actual maintenance processes. All work
uses campaign seconds, not elapsed time while the mission is stopped.

```text
ON confirmed_recovery:
    IF identity_or_condition_unknown:
        state = HELD_FOR_REVIEW
    ELSE IF aircraft_destroyed:
        state = LOST
    ELSE:
        fuel_work = ceil(missing_fuel_fraction * fuel_service_max)
        stores_work = ceil(missing_store_fraction * stores_service_max)
        repair_work = configured_game_repair_duration(condition_class)
        service_duration = base_inspection + fuel_work
                           + stores_work + repair_work
        ready_at = campaign_seconds + service_duration
        state = SERVICING

ON service_review:
    IF campaign_seconds >= ready_at
       AND required_paid_resources_available
       AND service_receipts_verified:
        state = AVAILABLE
    ELSE:
        retain_servicing_or_hold_reason()
```

Fractions are bounded [0,1] from verified game records; unknown values
are not zero. Example condition classes are intact, minor damage, major
damage, unserviceable and unknown. Exact coefficients, native condition
readback, repair eligibility, serial vs parallel work and stock receipt
rules remain to be determined. The timer alone cannot grant fuel, weapons,
repair or aircraft readiness. No automatic repair of destroyed aircraft.
Service and retirement receipts must survive restart without duplication.

### Acceptance fixtures (not yet automated)

1. Nearby loaded base: parking departure and visible taxi when supported.
2. Remote base: runway departure; native takeoff remains mandatory.
3. Nearby arrival: native landing and verified ground parking recovery.
4. Remote arrival: native landing before safe retirement; no airborne
   disappearance or premature credit.
5. Proximity changes during departure or taxi: no duplicate airframe
   or task reset.
6. Runway unavailable: queue, not forced unsafe spawn.
7. Different verified fuel/store/damage states produce different service
   durations; missing telemetry holds rather than grants readiness.
8. Server restart or repeated receipt: one airframe, one stock debit,
   no elapsed service progress while stopped.
9. Player proximity inputs are absent from strategic intelligence.

This is design-only. Native DCS taxi, runway occupancy, condition and
safe recovery behaviour must be tested before release.

## S06 — Shared faction intelligence and persistent observation (D144)

Owner-approved direction: native Red observations contribute to a central,
faction-private strategic intelligence database. Accepted reports are
available immediately to Red's strategic systems. Individual aircraft
continue to use native DCS detection and engagement mechanics. AWACS,
reconnaissance and ground sensors may contribute verified observations;
none grants access to hidden opponent telemetry. Preserve historical
records across campaign sessions and age them in campaign time.

### Proposed record and freshness logic

Keep observation state (reported, observed, identified, stale, lost
contact, confirmed destroyed) separate from identification, source and
historical evidence. A missing report is unknown, not a negative contact.
A lost contact is not confirmed destruction. Native sensor identities
are session-scoped unless a verified persistent identity is available.
Do not merge records across sessions by guessing identity.

```text
ON verified_report:
    validate_faction_source_and_campaign_clock()
    reject_duplicate_or_conflicting_receipt()
    append_or_update_verified_observation()
    publish_shared_read_only_revision()
    mark_affected_information_reviews_dirty()

PERIODICALLY:
    FOR record IN bounded_observation_index:
        age = campaign_seconds - record.last_seen
        quality = configured_source_quality(record.evidence_class)
        freshness = quality * max(0, 1 - age / positive_expiry_period)
        IF freshness == 0:
            mark_observation_stale_without_erasing_history()
    persist_verified_changes_at_checkpoint()
```

Proposed illustrative quality values: identified native observation 100,
unidentified native observation 75, incident report 40. These and the
expiry periods are tuning parameters, not calibrated probabilities or
claims that a contact is still present. Identification and position
availability are independent evidence fields. Preserve existing native
detection gates and no omniscient host census. Bound history, deduplicate
receipts, and distinguish current observations from archived summaries.
No wall-clock decay while the campaign is stopped.

### Acceptance fixtures (not yet automated)

1. Verified Red observation is visible in the next strategic snapshot
   without an artificial communication delay.
2. Hidden Blue objects and player positions are absent from the input.
3. Unidentified detection cannot become identified without evidence.
4. Duplicate, stale or conflicting reports cannot fabricate freshness.
5. Missing detection or obstructed observation is not proof of absence.
6. Campaign restart retains historical evidence without reusing stale
   native identities as current contacts.
7. Loss of a sensor does not erase past reports or create new observations.
8. Native aircraft engagement remains unchanged by strategic publication.

Design-only. Exact native sensor capability, persistence schema, history
limits, freshness tuning and live AWACS integration remain unverified.

## S07 — Airbase incident, emergency assignments and relocation (D145)

Owner direction: when a Red airbase is attacked, review every resident
aircraft for emergency native defensive assignment or relocation. Aircraft
unable to undertake a defensive assignment but eligible to fly may
relocate. When a base is lost, airborne aircraft assigned to that base
should recover at another nearby eligible friendly airbase. Aircraft
that cannot safely depart remain subject to physical game outcomes.
No free evacuation, teleportation, automatic repair or duplicated aircraft.

### Proposed state and decision logic

Base operational state is distinct from ownership. A verified incident
can interrupt routine scheduling; it does not by itself prove a base has
changed ownership. Use shared native validation and resource reservations
for every assignment. An emergency request is not a successful takeoff.

```text
ON verified_base_incident:
    update_base_operational_state()
    suspend_conflicting_routine_requests()

    FOR aircraft IN own_resident_aircraft:
        IF native_readiness_unknown OR aircraft_unserviceable:
            record_held_reason()
        ELSE IF eligible_for_native_defensive_assignment:
            submit_emergency_assignment_for_validation()
        ELSE IF eligible_for_native_relocation:
            submit_relocation_for_validation()
        ELSE:
            record_held_reason()

ON verified_base_unavailable_or_lost:
    invalidate_pending_departure_and_arrival_reservations()
    reconcile_ground_assets_and_local_inventory()

    FOR aircraft IN verified_airborne_aircraft_with_affected_home:
        alternatives = eligible_friendly_recovery_bases()
        IF alternatives_not_empty:
            rank_by_simulator_distance_with_stable_tie_break()
            request_native_recovery_at_nearest_eligible_base()
        ELSE:
            record_recovery_pending_and_review_native_options()

ON verified_recovery:
    reconcile_same_airframe_identity_and_destination()
    apply_S05_service_and_receipt_rules()
```

Recovery eligibility uses verified friendly ownership, native aircraft
compatibility, availability, recovery validity and capacity. A pending
request does not transfer inventory. Reassignment must preserve native
identity and existing accounting; failed validation leaves a pending
record, not an automatic successful diversion. Do not spawn all resident
aircraft simultaneously without capacity checks or cancel verified
airborne tasks by deleting and recreating aircraft. Keep aircraft that
are destroyed, inaccessible or held distinct from recovered assets.
Ground stock at a lost airbase is reconciled by the authoritative
ownership and inventory managers; it does not follow airborne aircraft.

### Acceptance fixtures (not yet automated)

1. Verified airbase incident reviews every associated aircraft record
   without granting new aircraft or supplies.
2. Serviceable aircraft with different native role eligibility receive
   appropriate assignment reviews; unserviceable aircraft remain held.
3. Blocked departure capacity queues requests, rather than overlapping
   native spawns.
4. Verified loss of home base invalidates stale reservations but does
   not destroy or duplicate already-airborne aircraft.
5. Nearest base ineligible: select next eligible recovery option; no
   eligible base: hold recovery review with an explicit reason.
6. A recovery request, repeated receipt or restart does not transfer
   inventory twice.
7. Verified landing at another base reconciles the same aircraft and
   its condition-dependent servicing at the new location.
8. Ground assets are not credited elsewhere without verified movement.

Design-only. Native in-flight reassignment, base operational-state
signals, recovery capacity and inventory ownership reconciliation must
be validated. Symmetric airbase ownership remains an integration
dependency.

## S08 — After-action evaluation and repeated failures (D146)

Owner direction: judge each game operation by verified achievement and
resource cost rather than aircraft survival alone. A completed objective
with losses can be a costly success. Investigate verified reasons for
failure and reconsider the plan rather than repeatedly committing resources
to an unchanged failed assignment. No machine learning or autonomous
rewriting of rules.

### Proposed operation outcome and accounting

Freeze the objective definition and authorised budget when an operation
is accepted. Use verified, deduplicated native outcome receipts, not
issued tasks or presumed outcomes. Keep completion, cost and evidence
quality separate. All costs in the following formula are monetary game
ledger values; do not add unit counts to currency.

```text
ON operation_closed:
    IF cancelled_before_execution:
        outcome = ABORTED
    ELSE IF required_outcome_evidence_missing:
        outcome = UNCONFIRMED
    ELSE:
        completion = verified_completed_objective_weight /
                     positive_total_planned_objective_weight
        IF completion == 1:
            outcome = COSTLY_SUCCESS if verified_aircraft_losses else SUCCESS
        ELSE IF completion > 0:
            outcome = PARTIAL_SUCCESS
        ELSE:
            outcome = FAILURE

    cost = verified_replacement_value_of_lost_assets
           + consumed_store_value
           + incurred_service_cost
    variance = cost - authorised_budget
    record_outcome_and_cost_once()
    update_review_history()
```

Replacement value is an evaluation metric, not an additional cash debit.
Count actual transactions exactly once. Budget variance, lost asset count,
verified objective progress and evidence quality are separate fields.
Do not count unknown outcomes as confirmed failures or successes.
An empty objective definition is invalid.

### Proposed failure review

Use verified simulator event evidence when available. Distinguish native
execution failure, resource/preparation failure, recorded game losses
and unknown cause. Keep causal evidence separate from hypotheses. A
player or native ground unit being the recorded cause of a loss is a
historical fact only if the event supports it; do not infer the cause
from absence or proximity. Store broad cause categories for diagnostics.

```text
ON after_action_review:
    IF evidence_incomplete:
        mark_review_pending_information()
    ELSE IF native_execution_invalid:
        block_invalid_assignment_until_validation_changes()
    ELSE IF resource_requirements_unmet:
        return_to_resource_review()
    ELSE:
        review_objective_value_and_actual_cost()
        record_verified_failure_category()

    IF unchanged_failed_proposal AND no_new_relevant_evidence:
        defer_and_record_reason()

    IF revised_proposal_exists:
        send_to_common_prerequisite_and_budget_review()

    preserve_objective_if_still_relevant()
```

Loss attribution informs the review record rather than automatically
authorising another attempt or a new combat method. A costly success
does not automatically justify repeating the expense. Reassess against
remaining campaign resources and objective relevance. Retry limits,
cooldown, outcome weighting and acceptable game budget variance are
provisional; no detailed combat adaptation policy specified.

### Acceptance fixtures (not yet automated)

1. Fully verified objective with aircraft loss: costly success; cost
   recorded separately from achievement.
2. All aircraft return but verified objective incomplete: partial
   success or failure, not automatic success.
3. Missing outcome or loss attribution: unconfirmed or unknown; no
   fabricated cause.
4. Native task failure: invalid assignment held pending revalidation.
5. Unchanged failed proposal without new evidence: defer, not an
   endless retry loop.
6. Duplicate event or restart: no duplicate outcome, loss or debit.
7. Revised proposal: normal resource and native validation still apply.
8. Cancellation before execution: aborted, not combat failure.

Design-only. Existing native events and authoritative receipt/ledger
support must be verified before implementation.

## S09 — Rolling economic forecast and flexible reserve (D147)

Owner direction: forecast expected spending and income, plan purchases
ahead, and revise the plan when circumstances change. The contingency
reserve is spendable in exceptional circumstances, not an absolute cash
floor. Steady recurring ammunition expenditure should inform estimates
of when additional equipment purchases become affordable. Never spend
forecast income before it is received. Existing committed transactions
remain binding; planned expenditures and reserve targets are revisable.

### Proposed forecasting and allocation logic

Use authoritative paid transaction receipts and currently verified income
rules. All monetary values use campaign currency, and time uses campaign
seconds. Separate recurring expenses from exceptional purchases and
already committed debits. Avoid counting the same expense as a recurring
forecast, a planned commitment and an actual debit.

```text
ON completed_accounting_interval:
    observed_rate = recurring_paid_cost / positive_interval_hours
    IF no_prior_estimate:
        estimated_rate = observed_rate
    ELSE:
        estimated_rate = 0.70 * previous_rate + 0.30 * observed_rate

ON verified_financial_change OR scheduled_review:
    available_cash = max(0, cash - unpaid_binding_commitments)
    projected_cash = available_cash

    FOR period IN bounded_forecast_horizon:
        projected_cash += expected_income_for_period
        projected_cash -= expected_uncommitted_recurring_cost
        projected_cash -= planned_one_off_cost_for_period
        record_projected_balance()

    FOR purchase IN outstanding_eligible_purchase_plans:
        estimate_earliest_fundable_period()
        IF no_fundable_period:
            record_unfunded_plan()
        ELSE:
            record_estimated_purchase_date()

    reconcile_and_revise_uncommitted_plans()
```

Forecast income using verified ownership and configured income cadence;
do not assume unconfirmed territorial gains. The forecast is a planning
estimate, not an account balance. Treat missing transaction history as
unknown or use a labelled configurable initial estimate. Exclude one-off
equipment acquisitions from the recurring-rate estimate. The illustrative
0.70/0.30 weights, interval length and horizon are provisional.

```text
ON purchase_review:
    spendable_now = max(0, cash - unpaid_binding_commitments)
    IF actual_price > spendable_now:
        defer("insufficient current cash")
    ELSE IF normal_purchase_respects_planned_reserve:
        submit_paid_transaction_for_validation()
    ELSE IF exceptional_game_requirement_approved:
        revise_uncommitted_financial_plan()
        record_reserve_drawdown_and_affected_plans()
        submit_paid_transaction_for_validation()
    ELSE:
        defer("planned funds reserved")

ON verified_purchase_receipt:
    reconcile_authoritative_cash_and_inventory_once()
    refresh_forecast()
```

The exceptional requirement must pass the common objective and resource
review; a reserve exception cannot override the actual cash limit or
binding commitments. No negative cash, fabricated income, duplicate
receipts or automatic replenishment. The existing fixed reserve gates
must be migrated consistently before live implementation; this decision
supersedes older design descriptions of an inviolable reserve floor.
The precise exception policy and prioritization of competing purchases
remain open.

### Acceptance fixtures (not yet automated)

1. Stable recurring costs: deterministic forecast of net income and
   earliest estimated affordable purchase period.
2. One-off aircraft purchase: no artificial increase in recurring rate.
3. Income or recurring costs change: update forecast and outstanding plans.
4. Exceptional approved expense: may draw down desired reserve, but
   not exceed verified uncommitted cash.
5. Projected future income: cannot authorize payment today.
6. Nonpositive net income: no finite purchase date unless already funded
   or a verified later income change is included.
7. Duplicate receipt/restart: no repeated debit or double counting.
8. Missing history: explicitly uncertain estimate, not fabricated data.

Design-only. Existing treasury, transaction and procurement integrations
must be audited and tested. No live economy changes.

## S10 — Persistent operations and airborne restoration (D148, amended by D149)

Owner direction: restore airborne AI aircraft in flight after a campaign
restart, rather than automatically crediting them to a base. Preserve
the last verified campaign state, operations, inventory, finance,
historical intelligence, purchase plans, service progress and reservations.
Campaign time does not advance while the mission is stopped.

### Proposed checkpoint and restoration logic

Each saved airborne record needs persistent airframe and operation IDs,
verified position, altitude, heading, speed, remaining fuel and stores,
condition, assignment, remaining native route, recovery destination and
accumulated flight time. Record telemetry age and source session. Native
object IDs are not persistent airframe IDs. A checkpoint is an atomic
consistent revision of state and receipts, not a mix of unrelated samples.

```text
ON checkpoint:
    collect_verified_native_flight_records()
    reconcile_inventory_and_receipts()
    persist_atomic_validated_campaign_revision()

ON campaign_start:
    load_last_verified_revision()
    restore_campaign_clock_and_planner_state()
    reconcile_binding_reservations_and_pending_receipts()

    FOR airframe IN saved_airborne_records:
        IF identity_duplicate OR snapshot_invalid:
            hold_for_review()
        ELSE IF native_restoration_supported AND saved_state_valid:
            reserve_identity_for_new_session()
            submit_saved_flight_to_shared_aircraft_manager()
            await_verified_native_registration()
            reconcile_restored_assignment()
        ELSE:
            hold_for_restoration_review()

    reconcile_outstanding_operations()
    resume_scheduler_when_startup_reconciliation_complete()
```

Restore from the last complete checkpoint, not an assumed shutdown
position. A failed or unconfirmed restoration must not create an aircraft
at base, reset fuel or refill ammunition, duplicate a spawn, or silently
declare the flight lost. Reuse the shared loadout mechanism with saved remaining stores, without
another paid issue. If native loadout granularity cannot represent the
remaining stores, hold for review rather than restoring spent weapons.
Physical damage restoration is deliberately omitted under D149; surviving
airborne aircraft may restart undamaged. Preserve permanent losses and
existing ground service records. Damage is not a restoration blocker.
Validate other supported state fields before marking restoration complete.
Use the existing shared identity, registration, retirement and receipt
boundaries. No extra purchase charge for recreating an owned aircraft.
Do not replay already-applied transactions. Native task compatibility,
state restoration fidelity and checkpoint consistency need testing.

### Acceptance fixtures (not yet automated)

1. Valid saved airborne state: restore same airframe and operation, no
   duplicate purchase or inventory credit.
2. Spent stores or depleted fuel: no silent replenishment on restart.
3. Physical damage may be omitted on surviving airborne aircraft;
   invalid essential state or unrepresentable stores remain held.
4. Duplicate restoration receipt or interrupted startup: at most one
   native aircraft per persistent identity.
5. Previously lost or retired aircraft: no resurrection.
6. Long offline period: no income, servicing, flight time or intelligence
   ageing outside campaign time.
7. Saved assignment invalidated: return to review while preserving
   aircraft identity and verified state.
8. Interrupted checkpoint: recover the last complete validated revision;
   do not merge incompatible ledger and native records.

Design-only. Native exact fuel, remaining-store and task restoration
capability is unverified. Physical damage restoration is not required. Aircraft state must be validated
before the feature is released.

## S11 — Performance without artificial strategic handicaps (D150)

Owner direction: optimise AI computation and simulator integration, not
deliberately restrict Red's capability or activity for performance.
Retain finite resources, physical active aircraft, dynamic ground streaming
and native validation. Old fixed sortie counts are not desired policy.

```text
ON verified_state_change:
    update_indexed_snapshot()
    mark_affected_reviews_dirty()

ON scheduler_cycle:
    process_dirty_reviews_within_work_budget()
    retain_unfinished_work_for_next_cycle()
    reuse_valid_cached_results()
    publish_consistent_snapshot()

ON native_request:
    validate_identity_and_native_availability()
    serialize_through_shared_manager()
    queue_if_temporarily_unavailable()
    reconcile_verified_result_once()

ON performance_review:
    measure_host_latency_and_native_overhead()
    measure_queue_age_and_throughput()
    identify_redundant_work()
    optimise_and_regression_test()
```

Work budgets limit computation per update, not eligible objectives or
owned aircraft. Keep pending work and fair progress. Actual native
capacity, registration and availability remain hard prerequisites.
No removal of active airborne aircraft solely for performance.
Cache validity must be established and invalidated on changes.
Measure native overhead separately from host rule evaluation.

Acceptance fixtures (not yet automated):
1. Unchanged snapshot avoids redundant reviews; decisions unchanged.
2. Changed region invalidates affected records only.
3. Exhausted work budget retains pending work, without lost objectives.
4. No rejection solely because old fixed strategic sortie count reached.
5. Native capacity unavailable: queue safely and preserve unique identity.
6. Active aircraft remains physical regardless of player distance.
7. Large synthetic fixtures report median, p95, max latency, queue age,
   throughput and equivalent output against reference evaluator.
8. Live DCS overhead and stability measured separately.

Design-only. Native capacity and fixed-cap removal require testing.

## S12 — Mission-first equipment selection (D151)

Owner direction: derive aircraft and store requirements from the proposed
DCS game assignment, not a predetermined aircraft purchasing sequence.
Consider the objective, verified information and native mission-profile
requirements. Support different validated simulator task families,
including the previously discussed strike, rocket, bombing and SEAD
profiles, where native support is established. Exact combat profile
parameters and tactical selection rules are outside this specification.

### Proposed compatibility and resource review

Maintain a shared catalogue of native task compatibility, aircraft
models, supported store/pylon combinations, simulator constraints,
prices and validation status. Extend existing enemy_loadout09.py and
shared warehouse/aircraft managers rather than create parallel paid
stock or spawn mechanisms.

```text
ON assignment_proposed:
    read_abstract_game_objective()
    read_verified_information_and_requirements()
    profiles = catalogue.lookup_supported_task_profiles()

    FOR profile IN profiles:
        IF required_information_unknown:
            record_pending_information(profile)
        ELSE IF native_task_or_loadout_unverified:
            record_pending_validation(profile)
        ELSE:
            check_compatible_owned_aircraft_and_stores()
            calculate_missing_inventory_and_game_cost()
            check_financial_plan_and_existing_reservations()
            record_eligible_resource_proposal_or_defer_reason()

    submit_eligible_proposals_to_common_resource_review()

ON validated_purchase_receipt:
    reconcile_inventory_once()
    recheck_assignment_prerequisites()
```

Compatibility and affordability are mandatory gates, not scores that
can be overridden. Keep owned but unready aircraft distinct from ready
ones. A compatible payload definition is not proof of native task
success. No automatic purchase solely because a model is missing from
a target fleet composition. No new detailed combat method or weapon
employment optimisation is defined by this scenario.

Acceptance fixtures (not yet automated):
1. Two distinct native task families produce different catalogue
   compatibility requirements.
2. Unsupported aircraft/pylon/store combination is rejected.
3. Missing information or native validation remains pending.
4. Existing usable inventory is considered before new purchase review.
5. Conflicting reservations cannot double-allocate aircraft or stores.
6. Paid receipts are reconciled exactly once; no free equipment.
7. Changed assignment requirements invalidate stale resource proposals.

Design-only. Current enemy_loadout09.py uses static profiles and the
existing native verification handshake. A richer shared catalogue,
mission-profile validation and demand-driven procurement remain future
implementation work.

## S13 — Multi-stage operations and dependency planning (D152)

Owner direction: plan game operations as ordered, dependent assignments
rather than isolated dispatches. Consider reported opposition, unknown
information, resource requirements and native mission-profile validity.
Reconsider the plan when its assumptions or verified outcomes change.

### Proposed bounded hierarchical planner

An operation has a persistent ID, abstract objective, evidence revision,
authorised budget, assumptions, completion criteria and a finite directed
acyclic graph of tasks. Tasks declare required information, native
capabilities, resources, dependencies and evidence of completion.
Use a catalogue of validated game task templates, not unrestricted
generation of new combat methods. Opposition reports are evidence
inputs; unobserved conditions remain unknown. Detailed combat tactics,
weapon employment and target-specific sequencing are not defined here.

```text
ON objective_selected:
    read_verified_snapshot()
    candidates = supported_game_operation_templates(objective)

    FOR template IN bounded_candidates:
        graph = expand_declared_task_dependencies(template)
        IF graph_has_cycle OR graph_exceeds_work_limit:
            reject_template_with_reason()
        ELSE:
            classify_prerequisites_as_met_unmet_or_unknown()
            estimate_game_resource_requirements()
            check_binding_commitments_and_financial_plan()
            record_feasible_or_deferred_proposal()

    submit_eligible_proposals_to_common_resource_review()

ON operation_review:
    FOR task IN stable_dependency_order:
        IF dependencies_verified_complete AND prerequisites_valid:
            submit_to_shared_assignment_validator()
        ELSE:
            retain_pending_task_and_reason()

ON verified_result OR changed_relevant_assumption:
    reconcile_outcome_and_receipts_once()
    invalidate_affected_pending_tasks()
    retain_completed_verified_work()
    reconsider_remaining_operation()
```

An issued task is not evidence of success. Independent tasks may
proceed concurrently only when resource reservations do not conflict.
A failed task cannot unlock its dependants. Replanning preserves
persistent identities, verified expenditures and completed outcomes.
Unknown or unsupported prerequisites prevent execution, not necessarily
continued planning. Alternatives are reconsidered through the same
validated interfaces and financial rules. Use bounded incremental
evaluation and deterministic ordering; no model inference, training,
or exhaustive search.

### Acceptance fixtures (not yet automated)

1. Task with unmet dependency cannot execute.
2. Independent tasks can proceed without duplicate resource allocation.
3. A changed report invalidates only affected pending requirements.
4. Failed, unconfirmed or merely dispatched task does not unlock
   dependent tasks.
5. Cyclic or oversized graph is rejected with an explicit reason.
6. Insufficient resources defer the affected work without losing the
   objective or inventing equipment.
7. Replanning retains verified completed tasks and binding receipts.
8. Restart restores graph and task state without replaying transactions.
9. Repeated identical snapshots yield deterministic review results;
   work-budget exhaustion retains pending computation.

Design-only. Task schemas, bounded template expansion, validation,
outcome receipts and native task integration require implementation
and testing. Exact operation profiles and tactical decisions remain
outside this specification.

## Further design work

See [external campaign engine proposal](external-campaign-engine.md) for
consolidated decision precedence and the proposed host/native migration.

- Define common task schemas, validation interfaces and test fixtures.

For each scenario record inputs available to Red, desired game behaviour,
forbidden state changes, and acceptance checks before implementation.
