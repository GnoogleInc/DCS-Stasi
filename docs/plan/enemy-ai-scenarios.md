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

## Further scenarios for discussion (not approved in detail)

- S02: Players remain inactive.
- S03: A Red site reports losses.
- S04: Multiple competing incidents.
- S05: Aircraft low fuel or depleted stores.
- S06: Obstructed observation or loss of surveillance.
- S07: Home airfield unavailable.
- S08: Repeated operation failure.
- S09: Treasury near reserve floor.
- S10: Server restart with outstanding assignments.
- S11: Native unit capacity reached.

For each scenario record inputs available to Red, desired game behaviour,
forbidden state changes, and acceptance checks before implementation.
