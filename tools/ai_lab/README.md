# AI laboratory — milestone 0

Offline standard-library-only Python prototype. Not imported by the game,
launcher or Commander. Run from the repository root with Python 3.10+:

    python tools/ai_lab/test_world.py

Build an immutable projection from a static site catalogue, confirmed own
site IDs, and previously validated Red ledger. The lab deliberately has no
full ownership map, player census, live telemetry or DCS connection.
Opening ownership is historical; unknown current ownership is unknown.
A reserve record is not a verified ready aircraft, and a committed record
does not demonstrate a native flight. Stock at inaccessible bases remains
in the ledger. Budget headroom is not authorization to spend.

The evaluator ranks administrative review objectives using fixed scores
and explicit prerequisites. It cannot issue orders, change the ledger,
launch aircraft or produce executable operations. No ML, external services,
or dependencies. Future work: validated checkpoint adapter, live
readiness/assignment observation and generic bounded prerequisite tracking.
This is not a complete strategic commander or operational planner.

Reference: legacy src/mission/campaign/opposition.lua maintains a separate
treasury/capacity ledger. Existing rebuild/enemy06.py, enemy_intel13.py
and enemy_regions25.py preserve separate stock, positive evidence and
regional records. Reuse those authoritative records rather than a second
persistent source of truth. The lab's shape checks do not replace the
existing campaign save validators; integration requires their verified
output. Scores are provisional.

Local prototype test, 15 December 2026: four unittest cases passed.
3,000 evaluations including snapshot creation, 201 synthetic sites,
100 synthetic airframes: median 0.276 ms, p95 0.432 ms, max 2.285 ms.
These are one container run, not host or DCS latency, and exclude native
telemetry/route costs. Re-run the benchmark on the host for comparison.
No runtime or MIZ changes; no new playable release required.

Future scenario fixtures: [AI acceptance scenarios](../../docs/plan/enemy-ai-scenarios.md). S01 records the owner-approved opening policy; not yet implemented or automated.
