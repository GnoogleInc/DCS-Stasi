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
