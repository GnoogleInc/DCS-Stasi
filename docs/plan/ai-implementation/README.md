# AI implementation specification — proposed module contracts

15 December 2026. Detailed engineering companion to the [unified pseudocode](../enemy-ai-pseudocode.md), [scenario register](../enemy-ai-scenarios.md), [owner decisions](../decisions.md) and [external engine proposal](../external-campaign-engine.md).

This is a design increment, not working gameplay. Owner decisions D131–D152 take precedence. Defaults below are provisional engineering/test values unless already approved. The implementation may begin with Python reference functions and a C++ equivalent after measurement; no LLM, ML or remote inference. Scope is deterministic game state management, administrative review, finances, generic dependency scheduling, simulator compatibility and native lifecycle. Native simulator combat is not replaced by custom tactical algorithms. Detailed combat tactics, target-specific weapon employment, interception and threat-avoidance routing are outside this specification.

See the [staged next mission design programme](../mission-next/README.md).
These AI module contracts are inputs to that broader design, not a replacement
for the native adapter and integration design gates.

## Modules and ownership

| Module | Inputs | Outputs | Authoritative writes |
|---|---|---|---|
| [01 State and event contracts](01-state-events.md) | Validated checkpoints and receipts | Immutable revision, typed events | Single host authority, existing ledger adapters |
| [02 Scheduler and reviews](02-scheduler-reviews.md) | Private snapshots, configured game metadata | Dirty reviews, priorities, reasons | Review records only |
| [03 Generic task graph](03-task-graph.md) | Declared templates, prerequisite evidence | Validated graph and ready task IDs | Operation/task state via receipt reconciliation |
| [04 Resources and economy](04-resources-economy.md) | Owned stock, prices, requests, financial history | Reservation decisions, forecast, purchase dates | One authoritative transaction manager |
| [05 Lifecycle and bridge](05-lifecycle-bridge.md) | Native receipts, shared manager validation | Aircraft states, typed requests, service records | Native physical mutations only in Lua |
| [06 Map, persistence and performance](06-map-persistence.md) | Native terrain export, verified revisions | Cache, checkpoints, diagnostics | Atomic files, no competing world authority |
| [08 After-action accounting](08-after-action.md) | Verified operation outcomes and receipts | Completion and cost review | Outcome records only |
| [09 Live integration](09-live-integration.md) | Engine hello, verified state, native capability handshake | Safe worker handoff and reconnect | Persistent integration authority |
| [10 External references](10-external-references.md) | Public project documentation | Transport and adapter evaluation plan | None |
| [07 Reference fixtures](07-fixtures.md) | Synthetic inputs | Exact expected outputs | None |

[Provisional configuration](config.example.json) is an illustrative test configuration, not loaded by the game. Validate it before use; never silently use missing defaults for native capabilities.

## Implementation sequence

1. M01: schema, adapter and event validation; read-only current checkpoint input. No live changes. Reuse existing campaign04.py validators and AI lab.
2. M02: pure calculations, fixed-point arithmetic, review scheduling and deterministic fixtures. Compare independent reference outputs.
3. M03: generic task graph, transaction/reservation simulator and financial forecast; in-memory only.
4. M04: versioned bridge and native lifecycle adapter in isolated tests; no live authority until receipt and startup tests pass.
5. M05: terrain cache export in a separate test mission; generic logistics/navigation validation.
6. M06: benchmark C++ candidate with identical fixtures. Migrate only measured bottlenecks; existing Python launcher/UI retained initially.
7. M07: introduce verified features one at a time with fresh campaign, built MIZ, SHA256, prior releases retained and normal release gates.

## Required evidence

For every module: explicit schema validation, exact positive and negative fixtures, deterministic replay, reason codes, dependency invalidation, missing-data cases and boundary tests. Tests in 07 are specifications, not executed tests. Separate offline timing from actual DCS latency and multiplayer stability. Native capabilities require native test receipts. Do not treat an offline fixture as native proof.

Unresolved: native task/profile contents, actual simulator support and map bounds, transport benchmark, final tuning and exception criteria. There is no complete combat decision policy or guarantee that the live AI meets all scenarios yet. This specification adds implementable foundations, not a finished autonomous game AI.
