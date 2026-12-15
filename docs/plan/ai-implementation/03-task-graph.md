# 03 — Generic operation and task graph

Covers S12–S13. A declarative graph scheduler for validated simulator tasks. It does not derive combat tactics, weapon employment or target-specific sequences. Initial tests use abstract administrative tasks and benign logistics.

## Schema

```text
Template {id, version, supported_game_task_kind,
 nodes:[Node], edges:[(predecessor,successor)]}
Node {local_id, gate_ids:[Id], resource_requirements,
 completion_kind, completion_key, optional:bool}
Operation {id, objective_id, template_hash, input_dependency_versions,
 authorised_budget, nodes:Map<Id,Task>, state}
Task {id, operation_id, node_id, predecessor_ids,
 state, gate_results, current_request_id:Known<Id>, attempt:u32,
 completion_receipt_id:Known<Id>, reason}
GateDefinition {id, kind, source_key, expected, required}
```

Initial gate kinds: RECORD_EXISTS, RECORD_REVISION_MATCH, BOOLEAN_TRUE, COUNT_AT_LEAST, CASH_AT_LEAST, NATIVE_SCHEMA_VERIFIED, PREDECESSOR_COMPLETE. Evaluate only declared fields from typed adapters. No eval, arbitrary Lua, or unrestricted rule scripts. Missing record/field returns UNKNOWN. Unvalidated native support returns UNSUPPORTED. Wrong type rejects template. Actual availability rechecked at allocation.

```text
evaluate_gate(g,snapshot):
 if unsupported kind: return UNSUPPORTED
 v = typed_lookup(g.source_key)
 if v is unknown: return UNKNOWN
 if g.kind == RECORD_EXISTS: return MET if present else UNMET
 if g.kind == BOOLEAN_TRUE: return MET if v == true else UNMET
 if g.kind == COUNT_AT_LEAST: return MET if v >= expected else UNMET
 if g.kind == CASH_AT_LEAST: return MET if actual_uncommitted_cash >= expected else UNMET
 if g.kind == RECORD_REVISION_MATCH: compare exact revision
 if g.kind == NATIVE_SCHEMA_VERIFIED: require matching validated catalogue revision
 if g.kind == PREDECESSOR_COMPLETE: require verified completion receipt
```

RECORD_EXISTS needs a verified absent/present lookup rather than unknown; UNKNOWN for missing coverage. For any required gate non-MET, record sorted reason list; never convert unknown to false evidence.

## Graph construction

Validate unique node IDs, edge endpoints, no duplicate edges, supported completion schema, positive configuration limits. Instantiate stable IDs as operation ID + local node ID; retries do not create new node identity. Use Kahn's algorithm:
```text
indegree = count_unique_predecessors_per_node
ready = min_heap(all nodes with indegree==0, local_id)
order = []
while ready not empty:
    n = pop(ready); append(order,n)
    for successor in sorted(outgoing[n]):
        indegree[successor] -= 1
        if indegree[successor]==0: push(ready,successor)
if len(order)!=len(nodes): reject CYCLE
```
O((V+E) log V) with heap (sorting adjacency may add edge-sort cost); cache immutable validated order. Bounds are malformed-template/work safeguards, not campaign-size restrictions. Larger legitimate graphs may use incremental review; do not silently truncate.

## Scheduler states and transition guards

| From | Event | To |
|---|---|---|
| PENDING | gates met, atomic reservation | RESERVED |
| RESERVED | durable request journal then send | SUBMITTED |
| SUBMITTED | matching verified active receipt | VERIFIED_ACTIVE |
| SUBMITTED/VERIFIED_ACTIVE | matching verified completion | VERIFIED_COMPLETE |
| SUBMITTED/VERIFIED_ACTIVE | confirmed failure | FAILED |
| SUBMITTED/VERIFIED_ACTIVE | uncertain receipt | HELD |
| RESERVED | verified unsent cancellation | CANCELLED, release |
| HELD | confirmed applied/active/complete | corresponding verified state |
| HELD | confirmed no mutation | PENDING or CANCELLED |
| PENDING | objective invalid | CANCELLED |

Terminal nodes cannot be reopened in place; explicit revised operation links to prior operation and retains verified completed outcomes. A native rejection with proof of no mutation can return to PENDING with a new attempt ID after revalidation. No timeout-based release.

```text
advance(operation, snapshot):
 for n in cached_topological_order:
    if n.state != PENDING: continue
    if any predecessor not VERIFIED_COMPLETE:
         reason=DEPENDENCY_PENDING; continue
    gates = evaluate_all_required_gates(n)
    if any != MET: record sorted blockers; continue
    emit idempotent ResourceRequest(n.id,n.attempt,dependency_versions)
```

Replan: update only affected pending nodes; if existing request submitted, retain reservations until native manager confirms result/cancellation. Completed work is immutable. If task semantics change, archive old plan and create revised plan referencing evidence; never pretend an old receipt completed a different task. Failed predecessor blocks downstream work; optional task only bypassed by an explicit validated alternative template, not silently skipped.

Worked generic example: A=inventory inspection, B=vehicle readiness inspection, C=delivery manifest preparation; edges A->C, B->C. Both A/B ready at t0, C blocked. A complete then B submitted -> C remains blocked. B complete -> C ready. A repeated receipt no-op. F11–F15.
