# DCS-Stasi development rules

## Git workflow (owner requirement, 13 December 2026)

- Use `main` exclusively for all development, fixes, experiments, tests and releases. Do not create new branches, worktrees on separate branches, or pull requests that require a new branch.
- Commit directly to `main` in small, reviewable increments. Fetch and check the current head before editing; never force-push or overwrite unrelated work.
- Preserve known-working mission releases as separately named files and use commits, hashes and feature switches for rollback and isolation instead of branches.
- If a change cannot safely be committed to `main`, leave it uncommitted and report the blocker rather than creating a branch.
- Existing historical branches are not development targets. Use `main` for all future work unless the owner explicitly changes this rule.

Keep the existing project acceptance gates in `docs/plan/roadmap.md`. Distinguish offline checks from live DCS verification.

## Release workflow (owner requirement)

Every new playable increment is a normal mission release. Commit its built `.miz` under `releases/` with SHA256, retain older versions as fallbacks, and point `Start Stasi.cmd` at the latest release. Do not require a separate launcher testing mode or manual build on the user's PC. Internal offline checks and live verification remain necessary; label limitations honestly.

## Lessons and clean campaign testing (owner requirement)

- Read [LEARNED.md](LEARNED.md) before related implementation or troubleshooting.
- Add or update short entries for meaningful failures, verified fixes, native
  DCS constraints and unsuccessful approaches. Distinguish observed results,
  code/API findings and pending live verification. Link supporting notes.
- Every changed playable development build must start a new campaign by
  default. The launcher fingerprints runtime and Commander sources and stages
  a fresh save slot on change. Preserve old saves; restarting the same build
  resumes normally. Do not reuse old progress unless the owner explicitly
  requests a compatibility, restore or continuation test.
- D153: explicit compatible live engine replacement in an already running
  mission is a continuation, not a new launch. Preserve session, campaign,
  ledger and pending receipts; record engine build revisions. Keep the
  fresh-campaign default for changed playable launches and clean release
  acceptance. See [live integration](docs/plan/ai-implementation/09-live-integration.md).

## Legacy-first development (owner requirement)

Before implementing or changing a feature, inspect the equivalent implementation in the latest pre-rebuild Stasi version and relevant earlier versions. Compare behaviour, native DCS integration, stability, performance and complexity against the current approach. Reuse or adapt proven code where it is better; improve it when a concrete deficiency is found. Do not rewrite blindly or reintroduce known crash paths. Record the reference files, chosen approach and reason in the change notes; validate the result before release.

## Next mission staged design

Follow [the next mission design programme](docs/plan/mission-next/README.md).
Complete and record each design gate before moving to the next. Distinguish
completed specifications from implemented or native-verified features.
Keep existing owner decisions and release rules unless explicitly changed.

Owner direction (15 December 2026): cap native integration at Level 4
(compiled plugin using available DCS interfaces). No private engine access,
binary modification or AI pilot replacement. Use pseudocode-first staged
refinement (structure, behaviour, exact contracts, adverse fixtures,
implementation readiness); no production implementation until the owner
approves the reviewed design. Record unknown native capabilities explicitly
and keep unverified mutations disabled. See [N02A](docs/plan/mission-next/02a-native-foundation-pseudocode.md).

## Built-in host protection (owner requirement)

Stasi must include local host telemetry and workload protection as part of
its standard installation, launcher and Commander. An independent bundled
supervisor must survive worker replacement and fail closed for new load
when telemetry/permissions are unavailable. No hardware tuning, thermal
safeguard bypass or termination of unrelated processes. Validate the
laptop sensor coverage and safety fixtures before unattended laptop tests.
Owner battery requirement: normal live simulation requires confirmed stable
AC power. Battery or unknown AC revokes new workload permissions; safely
checkpoint/stop a live owned session within bounded time and allow only
low-power cached UI/monitoring while on battery. No automatic relaunch
when power returns; require explicit restart and preflight. No hardware
charge-limit changes or global Windows power-plan edits. No worker or
Commander override of the independent power gate.
See [host safety pseudocode](docs/plan/mission-next/02a-host-safety-pseudocode.md).

## Living enemy AI design

Before related work, read [Enemy AI and shared flight planning](docs/plan/enemy-ai-design.md), the [unified pseudocode](docs/plan/enemy-ai-pseudocode.md) the [module implementation specification](docs/plan/ai-implementation/README.md) and the latest owner decisions. Update that document when the owner agrees new AI behaviour. Keep provisional tuning and unverified native capabilities distinct from confirmed features; record actual findings in LEARNED.md. For each AI scenario discussed, maintain readable pseudocode, explicit decision calculations and their inputs, expected outcomes and acceptance checks in [the scenario register](docs/plan/enemy-ai-scenarios.md).

## AI execution constraint (owner requirement)

- Do not introduce LLMs, machine learning, model inference/training, or remote AI services for campaign decisions. Prefer bounded deterministic rules and measurable latency. Do not block native simulation ticks on host planning. Optimise redundant work and scheduling; do not impose arbitrary strategic sortie quotas for performance (D150). Preserve actual native capacity and verification gates.

## Shared mechanics (owner requirement)

- Before adding a system, inspect existing managers and extend shared
  native creation, placement, verification, capture, inventory and accounting
  interfaces instead of creating parallel implementations.
- Keep faction policy, visibility/knowledge, receipts and persistence
  separate from shared mechanics. Do not bypass native verification.

## Mission filesystem access

The owner permits selective MissionScripting.lua changes across the project when they materially simplify a feature. See [the host access decision](docs/plan/decisions.md#host-file-access--13-december-2026). Keep os restricted, preserve the original file and restore it after DCS exits. Compare against the unchanged host path before making direct access the default.

## Runtime source and release tag

Edit the mission script as plain text in `rebuild/lua/foundation.lua`, never inside a MIZ. Name the current release only in `rebuild/release.py`. Build with `python tools/pack_release.py <old> <new>`, then run `python tools/check_release.py`. See the [system map](docs/system-map.md).
