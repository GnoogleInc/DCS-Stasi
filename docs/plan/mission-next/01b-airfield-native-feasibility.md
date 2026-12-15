# N01B — Native aircraft and airfield management feasibility

15 December 2026 — documentation/source review; no live DCS test. Owner wants tighter native AI traffic management, particularly ignoring unnecessary runway obstructions, not a replacement pilot. Keep physics, collisions, taxiing and flight native. This is a supplemental investigation before N02; not an implementation gate.

## Evidence classification
- API: a documented or community-catalogued callable interface; not necessarily verified locally.
- Upstream: observed in upstream source/docs or release notes, not local proof.
- Local observed: prior Stasi tests recorded in LEARNED.md.
- Workaround: Stasi-side policy, not an override of native logic.
- Unknown: no callable interface established by this review. Absence from public docs is not proof of impossibility.

## Capability catalogue
| Capability | Evidence | Limit / action |
|---|---|---|
| Airfield enumeration, IDs, coalition, category | API S1,S2 | Keep native IDs session scoped; distinguish ships/FARPs. |
| Runway geometry | API S2,S3 | getRunways gives geometry; names/course may be misleading; compare observed direction. |
| Parking geometry and availability | API S2,S4 | getParking(false/true); not an atomic reservation or arrival assignment. |
| Start parked uncontrolled AI | API S5 | Schedule Start command; verify actual startup. |
| Departure parking, cold/hot/runway start | API S5,S6 | Verify actual native registration and position; no guarantee of exact departure runway. |
| Landing destination and route | API S6 | airdromeId identifies destination airfield, not runway end; route is a request. |
| Landing style | Upstream S7,S8 | LANDING_OPTIONS (36 in reference): straight-in, force pair, restrict pair, overhead break; discover actual enum/value support; paired applies to multi-unit groups. |
| Formation runway lineup | Upstream S8,S9 | ALLOW_LINE_UP_RW (37 in reference); official formation takeoff feature; exact parameter/type and aircraft support need live validation. |
| Vertical takeoff/landing preference | API S10 | Prefer, not enforce; aircraft/version regressions possible. |
| Helicopter landing away from airbase | API S11 | Land task documented for helicopters; not arbitrary fixed-wing landing. |
| Airfield ATC radio silence | API/local observed S12 | Radio calls suppressed, no evidence that occupancy or guidance is bypassed. |
| AI radio silence | API S7 | Separate from airfield radio silence; neither proves ATC override. |
| Exact takeoff/landing runway | Unknown S13 | Wind influences native selection but exceptions exist; MOOSE's chosen runway is its own scheduling assumption. |
| Ignore selected obstruction; force clearance; adjust native separation | Unknown S2,S13 | No public setter found. Do not advertise as implemented. |
| Taxi/stop/resume on specific taxiway | Unknown | Normal controller route/task facilities do not prove taxiway or ground clearance control. |
| Read native ATC queue, assignment, clearance or blocker ID | Unknown | Separate observed and inferred state; never report inferred as native. |
| Force arrival parking | Unknown | Own reservations can predict capacity, not compel assignment. |
| Runway/taxiway occupancy observation | Workaround S2,S3,S4 | Combine physical position, velocity, aircraft footprint/geometry, events. Distinguish native vs inferred obstruction. |
| Queue arrivals/departures/holding and limits | Workaround S13 | MOOSE demonstrates external scheduling; cannot grant native clearance. |
| Stuck AI recovery | Existing Stasi policy | Verify owner, ground state, group safety, no players, native absence before recovery receipt; not an ATC override. |
| Wreck clearance | Unknown/conditional | Do not assume Unit.destroy can remove every native wreck or crater. Preserve damage consequences; test separately. |
| Touchdown/takeoff/landing/shutdown evidence | API S14 | Distinguish runway touch from land, runway takeoff from takeoff; corroborate movement and event coverage per version. |
| Terrain taxiway/airfield data | Upstream lead S15,S16 | Separate terrain module documents Airdromes roadnet, getRunwayList/getStandList, path functions; scope/version/licensing and runtime availability unknown. Geometry read does not imply writable AI routes. |
| Native plugin | Upstream S17,S18,S19 | Compiled RPC and live debug bridges exist; no demonstrated occupancy setter in reviewed public surface. Do not assume DLL grants undocumented engine access. |

## Source findings and prior evidence
MOOSE FlightControl documents limits on concurrent taxi/landing, parking guards, runway damage tracking, external holding and radio support. It explicitly describes limited native runway authority and wind-based selection exceptions. Its configurable clearances are framework permissions, not proof of overriding the engine. MOOSE Controllable documents landing approaches and caches option writes; avoid redundant calls and invalidate cache after respawn or other writers. DCS official 2.9.30.28536 notes confirm AI runway lineup/group takeoff (also earlier release notes). Community option lists may lag the installed version.

Stasi LEARNED.md already records Rayak 04 requested/22 actual; radio silent did not resolve arrival; removal of lead affected airborne wingman; option 36 is a request; earlier direct speed changes were associated with crashes, not proven causal. Reuse shared Fleet.aircraft.spawn, native event/identity manager, and existing runway observations. Do not introduce a parallel faction manager. See docs/native06a6.md, native06a17.md, native06a18.md, native06a29.md, native06a30.md and docs/aircraft-manager.md. Prior local evidence is taken from project notes, not rerun today.

## Recommended boundary
External scheduler owns desired runway, parking reservations, queues, inferred physical occupancy, recovery requests and reasons. Native adapter reads geometry/state/events and applies only capability-verified requests. DCS owns actual runway use, flight, taxi, collision and damage. Record requested / accepted / observed separately. Unknown capability is unavailable by default; a successful call is not proof of effect. No arbitrary per-frame writes, no combat/strategic policy changes, no removal of players, no immunity or teleporting active airborne aircraft. Keep debug operations separate from paid inventory. Avoid binary patching, private memory manipulation and integrity-check bypass; request ED-supported interface for missing controls.

## Next laboratory (proposed, not executed)
Use disposable test sessions with unarmed test aircraft, no paid campaign assets. Record DCS build, theatre, aircraft, group size, host mode, mission time, request/receipt/event timeline, geometry and outcomes. Use same conditions for paired comparisons. Baseline first, then change one option at a time; test both listen and dedicated server, unchanged clients. Use Rayak plus a multi-runway airfield and a helicopter site. Repetition count proposed: 10 per condition for initial regression screen; publish counts, not guarantees.
- A01 Read-only inventory of callable Airbase/Controller/Unit/terrain interfaces and AI.Option names in permitted Lua environments. Report actual version and source. No invocation of unknown functions.
- A02 Compare native runway geometry and parking reports against observed movement; verify coordinate conventions and reciprocal runway identity.
- A03 Compare baseline and ATC radio silence. Measure radio responses and native movement separately.
- A04 Compare runway request vs actual runway in repeat arrivals; test whether native selection remains independent of scheduler preference.
- A05 Controlled occupancy observations: use disposable stationary AI and clear runway controls, record native delay/recovery; do not assume an override or remove a player. Record whether actual blockage or inference.
- A06 Landing-style option checks: straight-in, single, paired, overhead; verify actual sequence and native errors. A07 lineup option baseline vs enabled, record group departures and collisions.
- A08 Compare scheduler permissions and observed takeoff/landing, including arrivals while departures taxi; report stall duration and throughput.
- A09 Confirm event ordering and safe parking handoff; ensure a landed lead cannot invalidate airborne wingman and that recovery cannot duplicate an airframe.
- A10 Read-only terrain API availability and taxi network export; compare map geometry against observed path, do not imply native path setter.
- A11 Verify vertical helicopter preference across supported models. A12 Verify plugin transport and live engine restart using read-only telemetry; preserve native assignments.
- A13 Crash regression: capture last accepted call and last verified event, distinguish Lua errors from native process crash; do not enable previously risky live controller changes by default.
- A14 Obtain an ED-supported interface or vendor confirmation for occupancy exclusions, clearance override, explicit runway, taxi route, arrival parking, native separation and blockage reason. If unavailable, leave capabilities disabled.

## Source links (reviewed 15 December 2026)
S1 https://www.digitalcombatsimulator.com/en/support/faq/1257/
S2 https://wiki.hoggitworld.com/view/DCS_Class_Airbase
S3 https://wiki.hoggit.us/view/DCS_func_getRunways
S4 https://wiki.hoggit.us/view/DCS_func_getParking
S5 https://forum.dcs.world/topic/306095-spawn-ai-but-stop-them-from-taking-off/
S6 https://wiki.hoggitworld.com/view/DCS_task_mission
S7 https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/Wrapper.Controllable.html
S8 https://flightcontrol-master.github.io/MOOSE_DOCS/Documentation/DCS.html
S9 https://www.digitalcombatsimulator.com/en/news/changelog/release/2.9.30.28536/ (indexed release note; direct open unavailable)
S10 https://wiki.hoggitworld.com/view/DCS_option_prefer_vertical
S11 https://wiki.hoggitworld.com/view/DCS_task_land
S12 https://wiki.hoggitworld.com/view/DCS_func_setRadioSilentMode
S13 https://github.com/FlightControl-Master/MOOSE/blob/master-ng/Moose%20Development/Moose/Ops/FlightControl.lua
S14 https://wiki.hoggitworld.com/view/DCS_event_runway_takeoff
S15 https://modding.caffeinesimulations.com/Aircraft/Lua/Modules/Terrain/
S16 https://github.com/VEAF/dcs-maps/issues/5
S17 https://github.com/DCS-gRPC/rust-server
S18 https://github.com/Pax1601/DCSOlympus
S19 https://github.com/flying-dice/dcs-studio/blob/main/skills/dcs-studio/SKILL.md
S20 https://github.com/YoloWingPixie/dcs-world-schema (environment API dump/probe lead, not audited)
S21 https://forum.dcs.world/topic/216203-ai-blocking-runway/ (historical report, not current regression proof)
S22 https://forum.dcs.world/topic/190247-ai-cant-land-if-other-aircraft-are-taxiing-to-runway/ (historical report)
S23 https://forum.dcs.world/topic/385030-ai-runway-line-up-option-bug-2ndright-airplane-makes-first-rolling/ (formation option bug report)

## Gate
Public research recorded; native feasibility remains open. N02 may catalogue supported interfaces and explicitly pending tests, but may not treat this as a proven native override. No new executable or playable release; no native DLL installed. No full third-party source audit or local DCS runtime available here.
