# External campaign engine — consolidated technical proposal

15 December 2026. Architecture proposal in response to the owner's question
about moving work outside DCS. C++ is a candidate, not an approved wholesale
rewrite or a measured performance improvement. The existing runtime remains
unchanged. See [owner decisions](decisions.md), [AI design](enemy-ai-design.md)
and [S01–S13](enemy-ai-scenarios.md).

See the [next mission architecture](mission-next/01-architecture.md) for
process lifetimes, authority, migration and failure boundaries. The staged
[design programme](mission-next/README.md) governs the order of further work.

## Authority boundaries

D153: the [persistent integration service](ai-implementation/09-live-integration.md)
must support compatible engine replacement and reconnect in the same live
mission. It owns the durable request journal and authoritative ledger
adapter independently of replaceable planner workers. Native-side changes
remain subject to capability checks and restart requirements.

- External host: deterministic objective reviews, operation dependencies,
  financial forecasts, persistent records, catalogue compatibility, private
  observation history, cache management and abstract game navigation.
- Native Lua: shared creation/retirement and identity checks, actual
  occupancy/readiness, typed task validation, native events and receipts,
  final terrain/placement validation, startup gate and physical streaming.
- DCS: physical flight, movement, sensing, weapons, damage and landing.
  No external fabricated combat outcomes or unseen player intelligence.
- Commander: UI and diagnostics. Full host observations used for streaming
  must never enter faction-private decision inputs.

Current architecture already has Python host and typed hook files in,
DCS log acknowledgements out (docs/system-map.md, rebuild/debug_bridge.py,
rebuild/StasiDebugHook.lua, rebuild/launch03.py). Preserve that proven
boundary initially. Legacy src/mission/bridge.lua used direct filesystem
frames and had reported write/relay issues; do not blindly reinstate it.
Benchmark current transfer cost before selecting a different transport.
Keep the whitelist, session/sequence IDs, size checks, startup gates,
nonblocking processing, verified receipts and idempotent reconciliation.
A lost or late reply must not mean a second native mutation. No arbitrary
Lua from browser or external planner; no injected C++ DLL in DCS.

See [external DCS project review](ai-implementation/10-external-references.md)
for transport candidates, reusable design patterns and prototype tests.
DCS-gRPC is an evaluation candidate, not an adopted dependency.

## External coarse map

Start with the existing 201-site static catalogue (rebuild/territory06.py,
sites06.json) and native map coordinate convention. Cache versioned static
terrain elevation and surface classes from documented DCS land functions;
native road-path information is available for general game navigation.
Do not depend on undocumented proprietary terrain file formats. Export
incrementally in a separate test mission; actual cost, supported extent,
map version identification and permissions need validation.

Sources: https://wiki.hoggitworld.com/view/DCS_func_getHeight
https://wiki.hoggitworld.com/view/DCS_func_getSurfaceType
https://wiki.hoggitworld.com/view/DCS_func_findPathOnRoads
https://www.digitalcombatsimulator.com/en/support/faq/1252/

Keep static terrain tiles, game site/infrastructure metadata, general
navigation data and dynamic entity records separate. Cache keyed by
theatre, native build/map revision, coordinate convention, bounds, grid
spacing and schema; invalidate incompatible caches. Partial export is
explicitly incomplete. Coarse data does not establish native obstacle,
terrain clearance, airfield eligibility or actual sensor coverage.
Use it for general simulator navigation, logistics and map UI; native
validation remains authoritative. No threat-avoidance, attack routing,
interception prediction or weapon employment optimisation specified.

Illustrative 1000 x 1000 km square with 5 raw bytes/cell: 1 km grid 5 MB,
500 m 20 MB, 250 m 80 MB, 100 m 500 MB, excluding other layers and indexes.
Actual map bounds and appropriate resolution are to be measured.
Use shared immutable data and tile loading rather than copying it for
each aircraft. Do not sample the entire map during every startup.

## Streaming and persistence

Keep existing virtual reserve and garrison streaming mechanisms, with
verified transitions between ledger records and native objects. Physical
active aircraft remain loaded. Friendly physical units and long-range
native systems retain existing owner requirements. No virtual combat,
free repairs/rearm, or disappearing active aircraft. Native object
identity differs from persistent entity identity; a failed streaming
request retains a pending record. D149 allows ignoring physical airborne
damage only during restart restoration, not ordinary streaming.
D143 player proximity is simulation detail only, not Red intelligence.

## Reconciled decision precedence

- D139/D151 supersede fixed opening purchases, cheapest-only profiles and
  compulsory fleet composition. Current live code remains old policy
  until the validated replacement is integrated.
- D147 supersedes an inviolable reserve floor: forecast income and recurring
  spending; revise uncommitted reserves, never spend unavailable cash.
  Fuel remains economically unlimited under D23; onboard fuel is finite.
- D149 amends D148: omit physical airborne damage on restart; keep remaining
  stores/fuel, permanent losses and ground service records. Unsupported
  essential restoration stays pending. No offline campaign time.
- D150 supersedes fixed strategic sortie caps and tier quota proposals.
  Computation work budgets and actual native capacity are distinct.
- D144 requires faction-private verified intelligence; host streaming
  proximity and omniscient diagnostics are not strategic inputs.
- D152 uses dependency graphs, verified prerequisites and completion;
  scores are review priorities, not mission authorisation or calibrated
  success estimates. Unsupported native tasks remain pending.

The [unified AI pseudocode](enemy-ai-pseudocode.md) defines the proposed
host-side calculation and native request/receipt boundaries before migration.

See [detailed module contracts](ai-implementation/README.md) for typed
state, deterministic algorithms, reference fixtures and validation gates.

## Proposed migration sequence

1. Define typed immutable snapshot, request and receipt contracts; adapt
   the existing Python AI lab to validated checkpoints in read-only mode.
   No runtime mutations; synthetic and recorded fixture regression tests.
2. Build a standalone C++ prototype only if profiling or data scale
   justifies it. Compare identical fixtures and deterministic results
   against Python. Keep Python launcher, save ownership and UI initially.
3. Test static terrain export/cache on a separate native test mission;
   measure sample latency, cache size, reload and invalidation.
4. Implement generic simulator navigation validation and benign logistics
   fixture tests. Compare against native terrain/route results.
5. Validate live aircraft lifecycle, readiness and shared typed assignment
   interface before switching the live decision authority. One authority
   per ledger; no concurrent Python/C++ spending or dispatch.
6. Introduce planner features incrementally, replay S01–S13 fixtures,
   then test native integration and multiplayer under the release gates.

Measure median/p95/max host calculation, end-to-end receipt latency,
native query/update overhead, queue age, throughput, memory, startup
and sustained multiplayer frame timing separately. The earlier Python
lab's synthetic timing is not a C++ or native benchmark. C++ can provide
compact arrays, efficient indexes and worker threads but is not proven
necessary; native DCS simulation may dominate costs. Keep worker threads
off native DCS state. Do not claim improvement before measuring.

Open issues: selected IPC and language, actual map extent and grid
resolution, cache validity, native route/restore capability, native
capacity, all unvalidated scenario weights and detailed task profiles.
No gameplay changes or MIZ release in this design-only increment.
