# 07 — Exact reference acceptance fixtures

All examples are synthetic, not native DCS results. Expected outputs below are specification assertions, not executed tests. Config defaults are reference values only. Implement unit tests before live authority. Use stable lexical ID tie-break, fixed-point rounding from 01. Fixture notation omits unchanged valid fields.

| ID | Input | Expected result |
|---|---|---|
| F01 | cash=100, holds=101 | reject INVALID_SCHEMA/invariant; previous revision unchanged |
| F02 | same event ID and digest twice | one mutation, second DUPLICATE_NOOP |
| F03 | same event ID different digest | CONFLICT; quarantine source, no second mutation |
| F04 | watermark=8; seq=10 arrives before 9 | GAP; no seq10 apply; after verified 9, apply 10 once |
| F05 | reserve airframe with no native telemetry | RESERVE_UNVERIFIED, no available readiness grant |
| F06 | A=1000 F=7000 I=6500 O=8000 | expansion=7750, consolidation=4300, information=4600, recovery=3100 |
| F07 | all four normalized inputs zero | expansion=3000, consolidation=6000, information=8500, recovery=6000; lexical tie |
| F08 | quality=7500, age=900, TTL=1800 | freshness=3750; at age1800 stale=0 |
| F09 | history coverage below minimum, first incident | UNCERTAIN using pre-event snapshot; duplicate no extra count |
| F10 | location economic2000/infrastructure6000/dependency9000/assets3000, activity4000, gap6000 | value=5300, priority=5085 |
| F11 | nodes A B C, edges A->C B->C, none complete | A,B eligible given gates; C DEPENDENCY_PENDING |
| F12 | A complete, B submitted, C pending | C remains blocked |
| F13 | A/B verified complete | C eligible for resource review |
| F14 | A->B B->A | CYCLE, no published operation |
| F15 | one required gate UNKNOWN; higher priority than another eligible task | unknown task blocked; eligible task may proceed |
| F16 | cash=100000; requests A=70000 priority9000, B=40000 priority8000 | A held, B INSUFFICIENT_CASH; actual cash still100000 |
| F17 | stock12 held5, req8 | reject; stock12 held5 unchanged |
| F18 | stock12 held5, req7, then verified issue7 | before receipt held12; after owned5 held5 |
| F19 | previous recurring45000, observed60000 | next rate49500; exclude one-off purchase |
| F20 | cash250000 income100000/hour recurring45000/hour price180000 reserve75000 | ordinary not now; hour1 forecast305000; earliest period1 |
| F21 | cash250000 binding hold100000 price180000 exception=true | reject insufficient actual headroom150000 |
| F22 | request timeout before verified spawn result | UNCERTAIN, identity reservation retained; no duplicate spawn |
| F23 | clock1000, missing fuel5000bp, stores2500bp, minor condition | duration885, ready_at1885; receipt still required |
| F24 | native landing but retirement unverified | no stock/airframe credit; remain pending |
| F25 | saved lost aircraft on restart | no recreation |
| F26 | surviving airborne damaged, saved stores verified | damage omitted permitted; same ID, no new paid issue; if stores unrepresentable hold |
| F27 | grid1000x1000, int32+uint8+validity mask | 5,125,000 raw bytes |
| F28 | origin0 step1000 x=-1 | out of bounds, no clamping |
| F29 | latest revision checksum invalid, previous valid | recover previous complete revision, no partial merge |
| F30 | 257 runnable one-step reviews, budget256 | 256 processed, 1 retained for next cycle; no task deletion |

| F31 | weights2+3 both complete, loss65000 stores12000 service3000 budget100000 | COSTLY_SUCCESS; 5/5; cost80000 variance-20000; no cash mutation |
| F32 | only weight2 complete of5, evidence complete | PARTIAL_SUCCESS; 2/5 |
| F33 | no verified completion, incomplete outcome evidence | UNCONFIRMED, not FAILURE |
| F34 | duplicate same completion or cost receipt | unchanged completion and cost; conflicting duplicate rejected |
| F35 | missing required monetary value | cost and variance UNKNOWN, known subtotal separately labelled |

## Test harness layout proposal

Reference adapter loads synthetic fixtures, validates input schema, calls pure module functions, serializes canonical outputs, compares expected values and reason codes. Test exact duplicate receipt, stale dependency revision, insufficient resource, malformed schema and overflow. For each accepted fixture, mutate one field and confirm failure/no mutation. Use separate integration suite for native DCS task and receipt validation; offline output cannot prove actual native behavior.

Suggested benchmark sets: 201 sites with 100 aircraft; synthetic larger inventories; replay repeated unchanged snapshots; one-record change; large pending queue. Record machine/build, input hash, output hash, time and memory. No arbitrary caps or measured performance claims. Native integration still requires actual tests on the user's DCS installation.

## Traceability

S01 F05 F15 F16; S02 F06 F07; S03 F09; S04 F10 F16 F17; S05 F22 F23 F24; S06 F08 F09; S07 F24 plus native relocation test; S08 F31–F35; S09 F19 F20 F21; S10 F25 F26 F29; S11 F27 F28 F30; S12 F15 F17 F18; S13 F11–F15. Native lifecycle, operational templates and detailed scenario integration remain outstanding. No claim of complete automated coverage.
