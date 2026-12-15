# Next Stasi mission — staged design programme

15 December 2026. Owner requested comprehensive design in consecutive
finished sections, rather than a rushed whole-system redesign.
This is a design programme, not a playable release. Continue from the
first unfinished stage, never skip a gate. Existing owner decisions,
including D131–D153 and earlier gameplay decisions, remain authoritative.
Existing AI design and module specifications are inputs, not a claim of
working native features.

**Owner decision — 15 December 2026:** No built-in hardware watchdog or AC-only restriction. The owner monitors the host independently. All earlier host-safety, hardware permission, sensor qualification and protective shutdown requirements in this design programme are superseded. Retain the ordinary launcher, campaign persistence, native DCS controls and owner-only Commander access.

## Design sequence

| Stage | Design deliverable | Status |
|---|---|---|
| N01 | [Architecture, ownership and process lifetimes](01-architecture.md) | Design baseline complete; prototype choices tracked as open |
| N01B | [Native aircraft and airfield feasibility](01b-airfield-native-feasibility.md) | Public research recorded; live capability tests pending |
| N02 | [Native adapter catalogue and assembled caller audit](02-native-adapter-catalogue.md) | Local design consolidated. Live capability and migration gates open. |
| N03 | [Integration protocol, transport evaluation and live handoff](03-protocol-and-live-handoff.md) | Protocol designed. Target transport comparison open. |
| N04 | [Mission package, startup/admission and configuration](04-startup-and-admission.md) | Startup and local admission designed. |
| N05 | [Canonical campaign data, receipts and persistence](05-canonical-state-and-recovery.md) | Storage design and isolated transaction checks. |
| N06 | [Syria map cache and navigation](06-map-cache-and-navigation.md) | Map index and navigation checked offline; multi-map infrastructure deferred. |
| N07 | [Physical lifecycle, warehouse and streaming interfaces](07-physical-lifecycle-and-streaming.md) | Physical transitions specified. |
| N08 | [Player controls, logistics and Commander workflows](08-commander-and-player-workflows.md) | Player and host workflows specified. |
| N09 | [Campaign economy, objective reviews and generic assignment scheduler](09-economy-and-scheduler.md) | Economy and scheduler checked offline. |
| N10 | [Migration plan, offline/native tests and release acceptance](10-migration-and-release-acceptance.md) | Release plan recorded; raw template mismatch reconciled; full checker pending. |

N09 references the existing [AI module contracts](../ai-implementation/README.md).
Native simulator combat remains native; detailed tactical optimization
is not part of this engineering programme.

## Gate rules

For each stage, inspect actual current source and relevant legacy
implementation/documentation, record the selected design, alternatives
and reasons, define interfaces and ownership, enumerate failure cases,
specify measurable acceptance tests, and mark unresolved assumptions.
A design gate is complete when its contracts are explicit and open
dependencies are tracked; an implementation gate requires actual tests.
Never describe a proposed contract as an implemented feature.
If a missing decision genuinely blocks the next section, resolve it
before advancing. Do not quietly choose a conflicting gameplay rule.

The first stage establishes logical architecture independent of whether
C++ or Python is used and independent of transport selection. Real
transport selection follows N02/N03 evidence; no adopted external plugin
or rewrite is assumed. N01 does not close those later gates.

## Continuation

Owner direction (scope clarification): deliver a working Syria campaign before introducing multi-map support. Reuse the existing Syria catalogue, mission template and data paths; keep map data separate where practical without speculative abstraction. The [N06 portability proposal](06-map-cache-and-navigation.md#6-deferred-map-portability-future-direction) is retained for later, not an initial release gate. Defer generic package loading, map generation/editor, map selection and second-map acceptance tests. Retain Syria identity checks, save integrity, capability validation and Level 4 limitations.

N01B records public airfield-control research and pending native tests. Do not claim clearance or runway overrides without native proof.

Owner direction: Level 4 compiled native plugin is the maximum integration depth for now. Accept native simulator API limitations; no private engine access or binary modification. Keep actual native pilot and physics.

Pseudocode-first: each subsystem passes structure, behaviour, exact contracts, adverse fixtures and implementation-readiness refinement. Owner has approved proceeding to implementation; apply remaining proof gates before playable cutover. Revisit dependent designs when a contract changes.

N02A local design gate complete at paper level: revision 6 consolidated native contract and host safety revision 4. F01–F125, T01–T20 and G01–G76 are unexecuted specifications. No production implementation approval or native runtime proof implied. Downstream obligations N02B/N03/N04/N05/N10 remain explicit; reopen N02A if a later contract exposes a contradiction.

N02B.1 local shared entity design gate complete at paper level. Revision 5 separates verified member retirement from loss. E01–E116 and ET01–ET10 are unexecuted specifications. The 32-member encoding candidate accommodates inspected opening garrison counts (maximum observed source profile 24) without enlarging the existing 32 MiB native arena target. Creation, registration and retirement settlement preserve physical claims and use one N02A invocation path. Full assembled-runtime caller coverage, actual variant sizes, dictionary/cache budget, native identity and occupancy proof, N03 wire/layout and N05 durable transactions remain explicit production gates; reopen the baseline if a downstream contract conflicts.

N02B.2 local aircraft and airfield design gate complete at paper level: revision 4 consolidated. AF01–AF122 and AFT01–AFT12 are unexecuted specifications. Single ordered observation flow, geometry capture/validity fence, reservation transaction, parking verifier and role handoff evidence retained. Actual prepared-runtime coverage, concrete native templates/layout, bounded search and geometry semantics, cache budget, model-specific occupancy and supplier/civilian/recovery role exceptions remain explicit production gates. Native ATC overrides remain unavailable. Reopen this baseline if downstream contracts conflict.

N02B.3 ground and static local paper review complete. GS01–GS84 and eight traces remain unexecuted. Offline arithmetic checked catalogue expansion, survivor mapping, membership masks, placement bounds and cost shares. Native occupancy, placement coverage, field aliases, mass change evidence, member-only removal and service calls require proof.

N02B.4 warehouse local paper review complete. WH01–WH48 and four traces remain unexecuted. Catalogue checks establish unique configured item keys and valid mass fields. Native support, complete inventory coverage, competing native changes, restoration and interruption recovery still require proof. Retain guaranteed orders separately from usable physical stock.

N02B.5 revision 3 completes local terrain design review. Seven operations mapped, TW01–90 and four walkthroughs unexecuted. Offline arithmetic, ordering and reduced decision-table checks only. Native profiles remain unavailable pending proof. N02B.6 revision 3 specifies player adoption, control transfer, verified parking, recovery and interrupted settlement. PL01–90 unexecuted. Offline arithmetic and reduced event models only. Next consolidate capabilities, check effect and evidence storage limits and trace player lifecycles through stop and restart. Then finish cargo and mission-setting operation families and the N02 catalogue audit before N03. Keep Level 4 and pseudocode-first design. No production implementation or playable change until owner design approval and applicable proof gates.

N02B.6 [player management](02b6-player-pseudocode.md) revision 4
consolidated. PL01–102 and six traces pending live proof.

N02B.7 [cargo and field receipts](02b7-cargo-pseudocode.md) local design
complete. CG01–36 and three traces pending. Independent native cargo mass
evidence is unresolved.

N02B.8 [mission settings](02b8-mission-settings-pseudocode.md) local design
complete. MS01–24 and two traces pending. Isolated Python tests reproduced
copy acceptance and nested label issues. No production changes.

N02B.9 [observations and player interfaces](02b9-observations-and-player-io.md)
local design complete. IO01–24 and two traces pending. N02 catalogue NA01–18
pending. The 448,574-byte pre-host intermediate assembled identically twice.
Lua 5.4 compile only. Final MIZ, target runtime, performance and native
behaviour unverified.

N03–N10 have design coverage. Owner approved implementation on main, with Syria only, reuse of working DCS functions, offline checks and bulk live testing. Refine pseudocode when implementation exposes an unresolved contract. The 06a30 source mirror was restored from the checksum-verified archive (0a7c50b0); full release checks still pending. See [N10 release checks](10-migration-and-release-acceptance.md). The isolated [C++ foundation](../../../next/README.md) is under implementation; the existing playable launcher remains unchanged. Keep Level 4; genuinely new native capability verification precedes live deployment. Commander is for the owner only, authenticated over the private LAN; no friend/viewer access or public forwarding. No current web listener has been changed.

### Foundation references

- [N02A native foundation](02a-native-foundation-pseudocode.md)
- [N02B.1 entity lifecycle](02b1-native-entity-lifecycle-pseudocode.md)
- [N02B.2 aircraft and airfields](02b2-aircraft-airfield-pseudocode.md)
- [N02B.3 ground and statics](02b3-ground-static-pseudocode.md)
- [N02B.4 warehouses](02b4-warehouse-pseudocode.md)
- [N02B.5 terrain and world queries](02b5-terrain-world-pseudocode.md)
