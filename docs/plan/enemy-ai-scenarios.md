# AI acceptance scenarios — living specification

15 December 2026. These are intended DCS game behaviours, not implemented
features or passed tests. See [AI design](enemy-ai-design.md).

## S01 — Opening campaign (owner-approved direction D139)

Initial conditions: Red owns its scenario territory, treasury and opening
ground assets. Its aircraft inventory starts empty; do not grant a free
opening fleet or enforce a fixed first aircraft purchase. The actual
opening treasury and sites come from campaign configuration, not this
test specification. Opponent equipment is unknown unless observed.

Expected behaviour:
- Evaluate own inventory and missing capabilities on the first ready
  checkpoint, even if no player has acted.
- Select its own opening priorities, including collecting information
  when it is insufficient. It may defer expensive commitments while
  waiting for evidence, but must not deadlock waiting for perfect data.
- Derive purchase requirements from justified game assignments and
  current budget. Re-evaluate outstanding plans when evidence changes.
- Red aircraft and ammunition purchases enter owned local inventory
  immediately after a successful paid transaction. There is no artificial
  physical supplier delivery time for these purchases. Native readiness,
  aircraft spawning, registration and mission validation are separate.
- Preserve finite resources, reserve floor, compatible stores and
  duplicate-transaction safeguards. No hidden Blue inventory access.

Acceptance fixtures (not yet automated):
1. Empty fleet, enough funds: produce explainable capability review;
   no mandated first purchase or free airframe.
2. Empty fleet, insufficient funds: defer unaffordable commitment.
3. Missing evidence: retain unknown state and allow information-gathering
   objectives; do not fabricate a contact.
4. Changed evidence: refresh outstanding objective and resource review.
5. Identical verified snapshot: deterministic decision output and no
   duplicate transaction.
6. Successful future procurement receipt: inventory is available without
   simulated delivery delay; does not imply native aircraft readiness.

Existing code buys one aircraft per configured decision interval,
uses fixed role priorities and batches ammunition purchases. Instant
inventory credit is already distinct from the decision interval.
Replacing that fixed sequence with planned requirements is future work;
the owner has not specified an exact transaction throughput or update
interval. This is a design-only update.

## Further scenarios for discussion (not approved in detail)

- S02: Players remain inactive.
- S03: A Red site reports losses.
- S04: Multiple competing incidents.
- S05: Aircraft low fuel or depleted stores.
- S06: Obstructed observation or loss of surveillance.
- S07: Home airfield unavailable.
- S08: Repeated operation failure.
- S09: Treasury near reserve floor.
- S10: Server restart with outstanding assignments.
- S11: Native unit capacity reached.

For each scenario record inputs available to Red, desired game behaviour,
forbidden state changes, and acceptance checks before implementation.
