# N01 — Mission architecture and authority

**Owner decision — 15 December 2026:** No built-in hardware watchdog or AC-only restriction. The owner monitors the host independently. All earlier host-safety, hardware permission, sensor qualification and protective shutdown requirements in this design programme are superseded. Retain the ordinary launcher, campaign persistence, native DCS controls and owner-only Commander access.


15 December 2026. Proposed architectural baseline for the next Stasi
mission. This section defines process boundaries, state ownership,
failure behaviour and migration guardrails. It does not implement a new
mission or approve a particular third-party dependency.

## 1. Goals and non-goals

The new mission must retain existing campaign/player semantics unless an
owner decision changes them. Keep DCS authoritative for physical objects,
flight, movement, sensing, damage and native task outcomes. Move
changeable game policy, review calculations, forecasts, generic task
scheduling, static map processing and UI projection outside DCS.
Allow compatible live worker updates without kicking players, rehosting
or resetting progress (D153). No arbitrary AI activity quotas (D150).
No ML, LLM or remote inference (D138).

The native side should be comprehensive in reusable supported capability,
small in policy, and conservative about native mutations. Do not
reimplement DCS physics or adjudicate virtual combat. No general remote
Lua execution, replacement of the whole live mission script, or
unverified native success. Never infer enemy knowledge from full host
telemetry. Combat tactics and weapon employment remain native simulator
behaviour, not a new external optimization system.

## 2. Current source baseline

Reviewed tree and relevant source at ea414c3. The system map describes
the lineage but contains historical descriptions; verify actual current
source before migration.

| Existing component | Current responsibility / evidence | Disposition |
|---|---|---|
| rebuild/launch03.py | main refuses running DCS; installs temporary hook, starts HTTP and autosave; cleanup clears request and may remove owned hook | Split launch, session supervision and worker attach |
| rebuild/StasiDebugHook.lua | typed file polling, net.dostring_in calls, startup admission; explicit arrival reload only | Preserve proven hook boundary; audit N02 |
| rebuild/debug_bridge.py | typed submissions, log acknowledgements and readiness | First transport adapter/control |
| rebuild/campaign04.py | validate/read/encode, Campaign.begin/commit/store/poll, autosave | Preserve one canonical writer; extract adapter, not duplicate save logic |
| rebuild/manage04.py, development_build.py | campaign selection, staged builds and fingerprint | Separate live worker version from playable mission launch |
| rebuild/world04.py, release.py | prepared MIZ and release metadata | Keep immutable active mission and A/B staging |
| rebuild/lua/foundation.lua | native managers assembled into mission runtime | Reduce policy incrementally, keep stable bootstrap |
| aircraft_manager.lua, ground_manager.lua, airfield_resolver.lua | existing shared native lifecycle/geometry | Reuse; audit native capabilities in N02 |
| intelligence_manager.lua, warehouse_catalog.lua | common native observations and inventory read/restore | Reuse; keep faction visibility and native stock distinct |
| ground_construction.lua, supply_transport.lua, player_recovery.lua | player-facing native lifecycle and logistics | Retain verified behaviours; migrate policy behind contracts |
| rebuild/economy05.py, market03.py, inventory05.py | host-side ledger and order book | One transaction authority, no second ledger |
| rebuild/enemy06.py, enemy07.py, enemy_ammo08.py, enemy_loadout09.py and related enemy modules | existing host planning/manifest policy | Incremental replacement after reference fixtures; no parallel active writer |
| rebuild/commander03.py | HTTP/UI projection | Separate restartable client/service |
| src/mission/bridge.lua | legacy direct filesystem relay | Reference only; known historical write/relay issues |

Existing shared Lua manager boundaries are the starting point, not a
reason to create new duplicate wrappers. Full capability/caller audit
belongs to N02. Do not declare untested source paths working features.

## 3. Target logical topology

```text
  Player clients ---- DCS server process
                           |
                     mission adapter
                     native object managers
                           |
                     server hook / transport
                           |
                  persistent integration authority
                 /        |           |          \
           canonical    request     private      host-only
             ledger     journal     projection   diagnostics
                 |          |           |            |
                 +----------+-----------+            |
                            |                         |
                 replaceable engine worker       Commander UI
                   read -> propose              typed requests
                            |
                   static map/cache reader

  Session supervisor: starts/stops owned processes, verifies identity,
  stages immutable builds and handles worker replacement.
```

All components may run on one host PC. Logical modules need not become
separate processes if they share a lifetime and authority. Initially
keep existing Python launcher/UI/ledger adapters; put the worker in a
separate process. A standalone C++ worker is the preferred candidate
after parity/performance testing, not a blanket rewrite mandate.

## 4. Component contract

| Component | Owns | Must not own |
|---|---|---|
| Mission bootstrap | versioned adapter registration, one scheduler, native event callback ownership | strategy, economic forecasts, host network waits |
| Native managers | physical identity, validated native reads/mutations, actual outcome receipts | second treasury, fabricated outcome |
| Hook/transport | session-aware message delivery, whitelist and connection health | resource allocation or gameplay decisions |
| Integration authority | canonical campaign revision, verified ledger/event application, durable requests/reservations, epoch fencing | unverified native state, duplicate ledger |
| Engine worker | read-only snapshots, review proposals, ephemeral indexes and calculations | direct DCS connection, durable cash/stock mutation |
| Commander | authenticated local controls and projections | bypass of shared command validation |
| Map cache | versioned static samples, validity and read-only lookup | authoritative native clearance or unseen contacts |
| Supervisor | lifecycle of owned processes and immutable build artifacts | killing unrelated DCS instances, resetting campaign on worker restart |

One writer per persistent record. Existing canonical ledger remains the
authority during migration; integration delegates to it or explicitly
takes over in one verified cutover. No simultaneous old/new spending.
Native observations update factual state only after evidence validation.
Any host mirror of native inventory records the native evidence revision
and must not overwrite actual consumed inventory during polling.

## 5. Identity and version axes

```text
CampaignId       persists across mission sessions
MissionSessionId changes on actual mission load
NativeObjectId   scoped to MissionSessionId
PersistentId    stable logical asset identity across sessions
StateRevision   monotonic within CampaignId
RequestId       durable idempotency key independent of worker epoch
EngineEpoch     exclusive proposal writer generation
MissionBuildId  immutable hosted MIZ and adapter capability version
EngineBuildId   replaceable executable/configuration revision
ProtocolVersion negotiated typed contract version
MapCacheKey     theatre/map revision/coordinate/schema/sample format
```

Never use one ID as a substitute for another. Replacing an engine changes
EngineEpoch and EngineBuildId, not CampaignId, MissionSessionId, or
physical identity. A rehost changes MissionSessionId. Fresh playable
launch policy stays in manage04; live worker replacement is explicit
same-session continuation. Use existing verified saves, immutable
mission artifacts, and distinct state schema versions. Migration is a
validated change of representation, not a reset.

## 6. Message flow and authority transaction

```text
native event:
    capture immutable evidence in callback
    enqueue through stable native scheduler
    publish event with session/sequence
    integration validates and applies once
    publish canonical revision and permitted projections

engine review:
    read immutable permitted snapshot
    calculate proposed review or generic assignment
    emit proposal with epoch and dependency revisions
    authority verifies permissions, current versions and resources
    atomically reserve and journal accepted request
    adapter validates current native identity and capability
    native manager executes on its safe tick
    receipt reconciled once; only verified evidence updates completion

commander request:
    authenticate role and scope
    submit same typed validation and receipt path
    render pending/verified/held state, never claim success at submission
```

Separation between transport acknowledgement, accepted native request and
verified outcome is mandatory. Requests with uncertain mutation retain
reservations until reconciled. Bounded queues, no waits on native tick.
When ordinary telemetry is coalesced, authoritative receipts remain
durable and ordered. Specific envelope, limits, reconnect and event
ordering contract belongs to N03.

## 7. Lifecycle and failure boundaries

| State | Admission / new proposals | Existing physical state |
|---|---|---|
| NO_MISSION | no proposals | no live native session |
| RESTORING | startup observer only as existing gate permits | reconcile warehouse, native identity and saved state |
| READY_ENGINE_OFFLINE | current admitted players retained; suspend new engine proposals | native tasks continue, authority collects receipts |
| READY_ENGINE_ATTACHING | no candidate mutations until compatible/current | existing session continues |
| READY_ACTIVE | typed proposals through exclusive epoch | normal physical simulation |
| READY_DEGRADED | affected requests held; unaffected verified work allowed by authority | preserve objects; diagnose missing evidence |
| SESSION_ENDED | stop live requests, retain final verified revision | no offline campaign advancement |

Normal planned update: stop old proposal generation, keep supervisor and
authority alive, snapshot and journal, launch replacement read-only,
resynchronise, fence old epoch and activate new. Failed candidate:
rollback executable against current state, never undo native events.
Unexpected worker crash: same mission, no new proposals until attach.
Transport or authority failure: continue native tasks, prevent unsafe
new mutations, reconcile identities and receipts before reactivation.
Do not relock already admitted players just because the worker restarted.
Cold startup gate and live replacement are separate state machines.

## 8. Native extensibility and dependencies

Use shared manager capabilities rather than role-specific duplicate
implementations. Native capability manifest declares method/schema
version, permitted parameters/events, validation state and explicit
unsupported reason. Existing arrival reload is narrow; generic core
reload prohibited. New native capabilities may require rehost or full
DCS restart. Mark reload boundary per capability in N02.

Transport candidates: current typed file/log baseline, validated local
socket hook, DCS-gRPC as optional version-pinned reference. Compare on
benign read/status fixtures, latency, native overhead, reconnect,
dependency and licence obligations. No arbitrary Eval. Do not pick
gRPC or a DLL based on documentation alone. See
[external reference review](../ai-implementation/10-external-references.md).
MOOSE/MIST event ownership and SRS/serverbot separation inform the design;
no source imported or plugin installed.

## 9. Migration rules

First build read-only projection and mock integration service outside
the mission. Reuse current receipt/ledger validators. Keep existing
release runnable. Shadow worker can compare outputs, never dispatch or
spend. Introduce typed boundary via existing native managers and
validate one capability at a time. When switching authority, stop old
writer, reconcile latest revision, verify exclusive ownership, then
enable new writer. Preserve older releases, saves and checksums.
No changed playable build without normal release artifacts and fresh
campaign testing unless an explicit continuation test is selected.

## 10. Acceptance gates for implementation (not executed)

| ID | Fixture | Expected |
|---|---|---|
| A01 | planner receives full host census field | reject schema/projection; no hidden knowledge |
| A02 | engine worker exits | same mission and campaign; authority remains active |
| A03 | old epoch proposes after replacement | reject, unchanged ledger |
| A04 | outstanding receipt arrives during worker outage | apply exactly once, new worker sees result |
| A05 | native callback emits duplicate event | one committed mutation |
| A06 | native outcome unknown after timeout | hold reservation, no blind replay |
| A07 | incompatible required capability | reject candidate; keep current engine |
| A08 | mission ended for one hour | no offline clock/income advancement |
| A09 | engine updated while mission advances | same native IDs, players, clock monotonic |
| A10 | legacy writer still active at cutover | block new write authority |
| A11 | changed playable build normal launch | new campaign default; old saves intact |
| A12 | map cache unavailable | explicit unknown; no fabricated native clearance |

## 11. Completion and remaining decisions

N01 design gate: component ownership, lifetimes, data flow, identity,
failure behaviour, migration guardrails and acceptance criteria documented.
Current source anchors inspected; not a line-by-line native capability
audit. No runtime changes or native tests. Choices left explicitly open:
transport and language benchmark (N03/N10), native capability completeness
and reload support (N02), startup/package details (N04), concrete schemas
(N05), map bounds and cache/export performance (N06). Exact gameplay
balance and native task profiles require later validation.

Next N02: native adapter capability inventory and audit, not implementation
of a new mission. Do not advance to N03 until N02 design gate is complete.
