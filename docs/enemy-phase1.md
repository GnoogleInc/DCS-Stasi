# Enemy commander — phase 1

See [aircraft progression and reserves](enemy-aircraft.md) for the subsequent procurement implementation. The phase-1-only notes below describe the original foundation.

Host-side foundation on the existing mission template. No new MIZ is required.
The Red ledger lives in the same verified campaign checkpoint as the Blue ledger;
older saves initialize Red with the shared starting cash and current income carry,
without granting retroactive earnings. Both sides use the same per-site income
policy and accounting period. The existing persistent garrison loss ledger is
the inventory authority for initial Red defenders.

Debug → Enemy commander displays the Red treasury, rate, remaining defenders,
confirmed casualties and evidence-driven candidate decisions. Recent verified Red
losses suggest reconnaissance, defence review, recapture review and reconnaissance
for nearby opening-neutral sites; old information expires after 30 minutes.
Candidate scores use bounded deterministic jitter. No live player coordinates or
hidden ownership of opening-neutral sites enter the preview.

**Not yet dispatched:** purchases, reserves, QRF, recon units, site upgrades,
physical upgrade deliveries and Red territorial capture. No candidate spends money
or spawns units. Existing garrison streaming is unchanged. The current mission
protocol is still one-way Blue capture; implementing real Red capture requires a
coordinated ownership wire-format change. Enemy spending must be bound to verified
native inventory and the shared catalog before activation.

Offline regression: `python -B tests/enemy06.py`. Also run existing economy,
checkpoint and Commander tests. Live multiplayer validation is still required.
