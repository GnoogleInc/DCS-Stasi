# Foundation 06a65 — native AWACS game service and independent dispatch

The opening Red game fleet has 25 airframes including one A-50. A separate
AWACS inventory role is configurable in Commander with a default target of
one. The opening airframe costs nothing; the replacement game price is
180,000. The A-50 uses native DCS ground departure, an unarmed AWACS mission
task, timed orbit and landing. It is counted and recovered by the existing
airframe ledger and its native sensor contacts enter the existing shared game
report path. Commander and the sortie receipt parser recognise AWACS separately.
This does not manufacture detection results or assume the native task works.

Removed global concurrent combat sortie, drone, paid-request, transport and
counter-team caps. Existing game objective eligibility and per-objective
duplicate reservations still apply. A routine patrol is requested only for a
home base that does not already have a patrol assignment; the existing
least-recently-used airframe selection rotates available aircraft. Independent
survey, transport and paid orders can coexist. The native mutation/registration
pacing, airframe stock, cooldowns, paid purchases, per-field registration
serialization and host workload guards remain. A new paid request is paced
to one per scheduler cycle. Different paid game operations can coexist,
and recon reviews consider every outstanding operation.

Native DCS is still responsible for aircraft and group behavior. Existing
weapon engagement and mission criteria are unchanged. No live DCS session
was available; actual task acceptance, contact sharing, ground departure,
landing and performance must be tested in game. Fresh campaign only.
