# 02 — Deterministic review scheduler

Covers S01–S04, S06, S11. This module ranks administrative game objectives, not physical execution. It has no native world access, payment or spawning authority.

## Scheduling contract

Input immutable Snapshot and configuration. Output ProposalReview {objective_id, input_dependency_versions, priority_bp, status, reasons, required_review_keys}. Use stable persistent key (kind, game scope); do not create a new objective each periodic scan. Index dependency key -> review IDs.

```text
mark_dirty(key, revision):
 for id in reverse_index[key]:
    dirty[id].latest_revision = max(old, revision)
    if not already_queued(id): push(id)

cycle(max_steps):
 enqueue_due_reviews(clock) # heap keyed by due time, class, ID
 for step in 1..max_steps:
    if queue.empty: break
    item = pop_fifo_ready_with_stable_ties()
    if dependency_versions_differ(item.cursor):
       discard_only_cursor; start_again_at_current_revision
    result = evaluate_one_bounded_step(item)
    if result.incomplete: push_to_tail(item)
    else:
       publish_if_dependency_versions_still_match(result)
       if changed_again: requeue(item)
```

Work steps are deterministic unit counts; wall-time watchdog yields at step boundary, not during a ledger mutation. Use FIFO for runnable continuations so a high-churn region cannot starve another. New periodic entries coalesce. Do not invalidate on unrelated global revision changes. Benchmark real elapsed time separately. Test default 256 steps/cycle is not a native sortie cap.

## Numeric rules

All formulas use basis points, checked arithmetic and one final rounding step. Define norm(value, reference) = clamp(round_half_up(10000*value/reference),0,10000), reference positive. Weighted score with integer percent weights = round_half_up(sum(weight*score)/100). Unknown input yields pending except where explicitly defined as zero *coverage*. Zero coverage does not mean absence of opposition.

Observation freshness:
```text
if record missing: return UNKNOWN
age = clock - observed_at
if age < 0: reject
freshness_bp = round_half_up(source_quality_bp * max(0, TTL-age)/TTL)
if age >= TTL: mark stale; retain historical evidence
```
Illustrative qualities: identified 10000, observed 7500, report 4000. Position and identification independent. No contact on an expired report. Observation identities session-scoped.

Regional history: use unique event IDs and time windows (now-window, now]; classify on pre-event snapshot. recent=norm(count_recent, recent_reference); historical=norm(count_history, history_reference); history_coverage=norm(recorded_duration, minimum_history_duration). Confidence denotes duration, not certainty of safety. If coverage below threshold -> INSUFFICIENT; else if recent and history >= active_threshold -> ESTABLISHED; else if recent >= threshold -> EMERGING; else if history >= threshold -> RECOVERING; else QUIET. Unexpected only if previous quiet, expected if established, otherwise uncertain. No actual enemy route inference. Maintain ordered timestamp deques or time buckets with exact boundary tests and bounded retention; receipt dedup independent.

## Strategy review

```text
A = normalized_recent_incidents
F = norm(max(0, cash-binding_cash_holds-planned_nonoverlap_reserve),
         budget_reference)
I = mean(freshness of configured review areas; missing contributes 0)
O = norm(sum(configured verified game opportunity values), value_reference)
expansion = round_half_up((30*(10000-A)+25*F+20*I+25*O)/100)
consolidation = clamp10000(3000+round_half_up((40*A+30*(10000-F))/100))
information = 2500+round_half_up(60*(10000-I)/100)
recovery = 1500+round_half_up((45*(10000-F)+25*A)/100)
sort descending score, then stable objective ID
```

Expansion review can be generated at start; unknown current ownership only allows information review. No objective automatically creates a capture or purchase. Empty fleet triggers catalogue and resource gap review; no hardcoded first aircraft. Existing objectives persist with updated priority and reason, including deferred ones.

Location review (abstract scenario metadata only):
```text
value = weighted(25 economic,25 infrastructure,30 configured dependency,20 assets)
review = weighted(45 value,30 reported activity,25 readiness gap)
```
Use configured game dependencies such as factory discount, stock access, economic income. No inferred tactical coverage corridors. Readiness gap for reference fixtures is a declared game resource shortfall, norm(max(0, required-ready),required) when required>0; unknown readiness stays unknown. Do not use invented combat effectiveness estimates. Missing metadata yields UNKNOWN_INFORMATION.

## Worked calculations

S02 A=1000,F=7000,I=6500,O=8000 -> expansion 7750, consolidation 4300, information 4600, recovery 3100. Order expansion, information, consolidation, recovery. This corrects no gameplay behavior; it formalizes the previously proposed weights. If all inputs are zero, expansion=3000, consolidation=6000, information=8500, recovery=6000. Stable ID tie break determines equal priorities.

Location values economic=2000, infrastructure=6000, dependency=9000, assets=3000: value=5300. Activity=4000 and readiness gap=6000 -> review=5085. These are review scores, not success probabilities.

Review intervals, quality, history references and thresholds are provisional test parameters. No measured host timing is implied. F06–F10.
