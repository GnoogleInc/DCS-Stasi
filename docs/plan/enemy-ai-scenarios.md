# AI acceptance scenarios — living specification

15 December 2026. These are intended DCS game behaviours, not implemented
features or passed tests. See [AI design](enemy-ai-design.md).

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
- Preserve finite resources, reserve floor, compatible stores and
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
  reference operating budget, capped at 100. Subtract the reserve floor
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
    spendable = max(0, cash - reserve_floor - existing_reservations)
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

## Further scenarios for discussion (not approved in detail)

- S05: Aircraft low fuel or depleted stores.
- S06: Obstructed observation or loss of surveillance.
- S07: Home airfield unavailable.
- S08: Repeated operation failure.
- S09: Treasury near reserve floor.
- S10: Server restart with outstanding assignments.
- S11: Native unit capacity reached.

For each scenario record inputs available to Red, desired game behaviour,
forbidden state changes, and acceptance checks before implementation.
