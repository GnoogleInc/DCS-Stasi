# 10 — External DCS projects: integration reference review

15 December 2026. Documentation and public repository review, not a native
benchmark or installation test. No third-party code copied or dependencies
added. Use these patterns in the existing shared Stasi managers; check
upstream licensing and exact version before adopting any code.

## Reference projects

| Project | Documented pattern | Stasi implication |
|---|---|---|
| [DCS-gRPC](https://github.com/DCS-gRPC/rust-server) | Rust RPC server, typed protobuf contracts, live event streams, optional authentication, native request throughput limit, separate hook/mission initialization | Evaluate as optional transport against our current bridge; retain Stasi authority, durable receipts and worker reconnect |
| [MOOSE event dispatcher](https://flightcontrol-master.github.io/MOOSE_DOCS_DEVELOP/Documentation/Core.Event.html), [scheduler](https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/Core.Scheduler.html), [spawn wrappers](https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/Core.Spawn.html) | Event subscription, ordering, reusable scheduler and central object database | One event dispatcher, normalized records, stable manager interfaces and explicit timer ownership; don't install parallel spawn managers |
| [MIST documentation](https://wiki.hoggitworld.com/view/Mission_Scripting_Tools_Documentation), [dynAdd](https://wiki.hoggitworld.com/view/MIST_dynAdd), [scheduleFunction](https://wiki.hoggitworld.com/view/MIST_scheduleFunction) | Table-based native object utilities, scheduled callbacks, event-handler registration/removal | Centralize data validation, common native wrappers and removable callback handles |
| [DCS-SRS](https://github.com/ciribob/DCS-SimpleRadioStandalone), [export entry](https://github.com/ciribob/DCS-SimpleRadioStandalone/blob/master/Scripts/Export.lua), [plugin entry](https://github.com/ciribob/DCS-SimpleRadioStandalone/blob/master/Scripts/DCS-SRS/entry.lua) | Standalone application plus DCS export script, hook and plugin packaging | Separate lifecycle of external worker from installed adapter; coexist with other hooks/exports; don't assume cockpit export can replace server mission API |
| [DCSServerBot](https://github.com/Special-K-s-Flightsim-Bots/DCSServerBot), [plugin guide](https://github.com/Special-K-s-Flightsim-Bots/DCSServerBot/blob/master/plugins/README.md), [monitoring](https://github.com/Special-K-s-Flightsim-Bots/DCSServerBot/blob/master/services/monitoring/README.md) | Modular host services/plugins, hook and mission callbacks, external process monitoring | Separate supervision, diagnostics and native session status from engine; optional adapter detection and explicit compatibility checks |
| [DCS Olympus](https://github.com/Pax1601/DCSOlympus) | Browser-based live map interaction with a running simulator; project warns native object workload still affects performance | Reference for responsive Commander map and host-only diagnostics; separate private faction data from administrator views |
| [CTLD](https://github.com/ciribob/DCS-CTLD/blob/master/README.md) | Cargo/logistics callback API; project documents simulated sling-load workaround for native crash issues | Integrate through typed callbacks and shared inventory receipts, feature-gate unverified native cargo modes |
| [DCS Retribution](https://github.com/dcs-retribution/dcs-retribution), [campaign overview](https://github.com/dcs-retribution/dcs-retribution/wiki) | External persistent campaign and generated MIZ missions | Version data independently of mission package; not evidence of same-mission hot replacement |

## DCS-gRPC evaluation

Upstream README documents a localhost server, authentication option,
throughput control, protobuf schemas, event stream and a development DLL
reload mechanism. The repository is AGPL-3.0: check obligations and
dependency compatibility before integration; do not copy source merely
because it is public. The documented initialization loads trusted plugin
bootstrap before sandbox sanitization; unrestricted Eval is off by
default. Retain sandbox protections. Do not enable Eval for Stasi, expose
raw native control to Commander, or implement an unrestricted remote Lua
console. The upstream development reload is not proof of Stasi state
continuity.

Candidates:
A. Current typed hook-file/log transport with independent supervisor.
B. Localhost typed socket transport through a validated hook adapter.
C. DCS-gRPC as a separately installed, version-pinned transport behind
   Stasi's existing authority boundary, restricted to benign verification
   during the prototype.

Do not pick a transport before measuring. Initial comparison must use
read-only time/status and benign event/message fixtures; no combat
automation. For every candidate measure round-trip median/p95/max,
event loss/duplication on reconnect, native tick overhead, idle overhead,
startup stability, dependency installation, and failure recovery.
Check the user's installed DCS build and multiplayer hook environment.
Document the exact upstream version/commit used in actual tests.

## Common native API design lessons (proposals)

- Capability manifest contains stable method ID, schema version, supported
  read/event features, validation state and explicit unsupported reason.
- Separate event collection from subscribers and policy. One registered
  handler per stable owner, normalize then queue; handlers cannot directly
  mutate host state. Unsubscribe/cancel timers on supported module unload.
- Prefer typed data requests, not executable source. Batch compatible
  reads and coalesce ordinary telemetry; never coalesce away authoritative
  receipts. Validate all fields and native identity at execution.
- Use the existing shared aircraft, ground, warehouse and lifecycle
  managers. A wrapper library is not a reason to duplicate state or
  bypass native verification.
- Keep transport sequence IDs separate from persistent entity/request IDs.
  Reconnect reconciles state and receipts before enabling new proposals.
- Separate health metrics: DCS process, mission session, native adapter,
  integration service, engine epoch, event freshness and unresolved
  requests. A heartbeat is not startup readiness.
- Keep a stable bootstrap and isolated optional modules. Reload only
  explicitly validated modules with owned callbacks/timers, state
  schema checks and rollback; never rerun the entire mission script.

## Prototype gate and acceptance

1. Launch a minimal mission and compare existing bridge baseline with
   selected read-only candidate.
2. Query time/status repeatedly, collect harmless test events and verify
   exact sequence/deduplication; record latency and native performance.
3. Disconnect/restart only the external test worker while mission remains
   active; verify same mission identity and no reset.
4. Test invalid schema, stale session, duplicate benign request, unavailable
   capability, interrupted connection and queue overflow.
5. Test coexistence with installed hooks and clean uninstall/rollback.
6. Only after evidence review, select the transport and build the
   persistent integration service in small increments.

No runtime changes, external installation, license compatibility
determination, native performance measurement or full source-code audit
performed in this review. D153 live-engine replacement requirements remain.
