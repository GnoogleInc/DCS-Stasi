# Next Stasi mission — staged design programme

15 December 2026. Owner requested comprehensive design in consecutive
finished sections, rather than a rushed whole-system redesign.
This is a design programme, not a playable release. Continue from the
first unfinished stage, never skip a gate. Existing owner decisions,
including D131–D153 and earlier gameplay decisions, remain authoritative.
Existing AI design and module specifications are inputs, not a claim of
working native features.

## Design sequence

| Stage | Design deliverable | Status |
|---|---|---|
| N01 | [Architecture, ownership and process lifetimes](01-architecture.md) | Design baseline complete; prototype choices tracked as open |
| N01B | [Native aircraft and airfield feasibility](01b-airfield-native-feasibility.md) | Public research recorded; live capability tests pending |
| N02 | Native adapter catalogue and capability audit | In design; [N02A native foundation pseudocode](02a-native-foundation-pseudocode.md), revision 6; N02A local design consolidated, downstream proof pending; [built-in host safety](02a-host-safety-pseudocode.md) revision 4, AC-only simulation; [N02B.1 shared entity lifecycle](02b1-native-entity-lifecycle-pseudocode.md) revision 2, exact logical contracts drafted; fault audit pending |
| N03 | Integration protocol, transport evaluation and live handoff | Not started |
| N04 | Mission package, startup/admission and configuration | Not started |
| N05 | Canonical campaign data, receipts and persistence | Not started |
| N06 | Static map export, cache and general game navigation | Not started |
| N07 | Physical lifecycle, warehouse and streaming interfaces | Not started |
| N08 | Player controls, logistics and Commander workflows | Not started |
| N09 | Campaign economy, objective reviews and generic assignment scheduler | Not started |
| N10 | Migration plan, offline/native tests and release acceptance | Not started |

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

N01B records public airfield-control research and pending native tests. Do not claim clearance or runway overrides without native proof.

Owner direction: Level 4 compiled native plugin is the maximum integration depth for now. Accept native simulator API limitations; no private engine access or binary modification. Keep actual native pilot and physics.

Pseudocode-first: each subsystem passes structure, behaviour, exact contracts, adverse fixtures and implementation-readiness refinement. Do not translate to production code until the owner approves the reviewed pseudocode. Revisit dependent designs when a contract changes.

N02A local design gate complete at paper level: revision 6 consolidated native contract and host safety revision 4. F01–F125, T01–T20 and G01–G76 are unexecuted specifications. No production implementation approval or native runtime proof implied. Downstream obligations N02B/N03/N04/N05/N10 remain explicit; reopen N02A if a later contract exposes a contradiction.

Current: N02B.1 shared native entity lifecycle, revision 2. Source review, exact logical identities/namespace, immutable operation classes, provisional bounded schema, partial membership, timing and authority handoff contracts drafted. E01–E70 are unexecuted fixtures. Next: systematic fault/interleaving audit (claim allocation/cancellation, late events, membership revision, cache coverage, identity conflicts and retirement races); verify actual prepared-runtime callers and group sizes as far as tooling allows. Consolidate only after contradictions resolved. Aircraft/ground variant payloads, native proof, N03 wire/layout and N05 durable transactions remain explicit dependencies. Then aircraft/airfield-specific design, followed by remaining native operation families, before N03 transport selection. Keep Level 4, native physical authority, independent AC safety gate and existing shared manager boundaries. No production implementation or playable change until design approval and applicable gates.
