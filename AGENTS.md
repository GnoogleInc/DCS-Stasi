## Current development directive — 15 December 2026

This directive supersedes conflicting earlier development requirements in this file and the associated design documentation.

### Primary objective

Get the complete Stasi game mode working in DCS World as quickly as reasonably possible.

The project has already undergone extensive design, pseudocode refinement, architectural planning and offline testing. Development must now focus on implementing and connecting actual gameplay systems.

### Development priorities

In descending order:

1. Working native DCS integration.
2. Working campaign gameplay.
3. Aircraft ownership, spawning and inventory.
4. Economy, market and deliveries.
5. Territory capture and ground forces.
6. Autonomous enemy AI.
7. Commander functionality.
8. Campaign persistence.
9. Performance optimisation.
10. Additional polish and reliability improvements.

Use the existing roadmap to determine which functionality remains incomplete. Do not implement completed systems again.

### Design and implementation

- Production implementation of previously designed features is authorised.
- Separate owner approval is no longer required for each implementation stage.
- Do not repeat completed pseudocode refinement or architectural design stages.
- Existing designs are implementation references, not reasons to delay development.
- Make reasonable implementation decisions independently.
- Ask the owner only about significant unresolved gameplay decisions or genuine blockers.
- Prefer proven, simple implementations over theoretically perfect architectures.
- Do not introduce new abstraction layers unless they solve a concrete problem.
- Where a previous implementation worked in DCS, prefer adapting it over rewriting it.

### Development velocity

Complete as much meaningful implementation as possible during each session.

Do not stop after completing a minor module, isolated test suite, documentation update or individual infrastructure component.

Continue through related tasks until a substantial playable increment is achieved or a genuine blocker prevents further progress.

Avoid spending entire development sessions on:

- Additional safety fences.
- Transaction frameworks.
- Receipt validation infrastructure.
- Watchdog development.
- Redundant state validation.
- Repeated architectural reviews.
- Excessive documentation.
- Tests that do not materially improve confidence in gameplay.

Existing infrastructure may be retained where it is useful and does not obstruct development. Simplify or remove it where it unnecessarily complicates the game mode.

### Host protection revision

The owner will supervise the laptop during development and live testing.

Remove the requirement for an independent watchdog or supervisor.

Retain straightforward host telemetry within Stasi and Commander, including:

- CPU utilisation.
- RAM utilisation.
- Available memory.
- Temperature readings where supported.
- AC power and battery status.

Significantly restrict campaign workload while running on battery.

Use simple, practical workload management rather than elaborate protective-stop architectures.

Do not change hardware settings, bypass manufacturer safeguards or terminate unrelated processes.

Unavailable optional telemetry must not unnecessarily prevent supervised development or gameplay testing.

### Testing approach

Prioritise integration and bulk live DCS testing over extensive isolated offline testing.

Use proportionate offline checks to detect:

- Syntax errors.
- Obvious regressions.
- Broken interfaces.
- Invalid mission packaging.
- Incorrect campaign state handling.

Do not create excessive new tests for every minor implementation detail.

Existing knowledge of DCS behaviour should be reused through LEARNED.md and previous working mission versions.

The owner will perform bulk in-game testing once the main gameplay systems are connected.

Provide useful Commander debugging controls to make these tests efficient.

Clearly distinguish:

- Implemented.
- Offline verified.
- Live DCS verified.
- Awaiting live testing.

Do not falsely claim native verification.

### Releases

Continue following the existing main-only Git workflow and normal playable release process.

Every substantial playable increment should include a built mission, release hash and updated launcher.

Preserve previous releases and saves.

Do not require the owner to manually assemble or build missions.

### Immediate instruction

Inspect the current repository and determine the shortest route from its present state to a playable campaign.

Review the latest pre-rebuild implementation for existing working gameplay systems.

Connect existing modules to the production mission wherever practical.

Prioritise completing the actual game mode over further development of safety infrastructure.

Begin implementation immediately. Do not respond with another extensive development plan.

Continue working until a substantial gameplay increment is completed or a genuine blocker is encountered.

# DCS Antistasi development rules

- Each new update increments the Foundation release and begins a fresh campaign.
- Push every completed update, including its source, tests, release MIZ and checksum,
  directly to GitHub main. Verify the remote head before reporting completion.
  Do not create new branches or force-push.
- Do not implement backward save migration, cross-release imports, or old
  release telemetry compatibility. Do not delete old save files automatically.
- F10 Blue coalition markers define deploy-zone polygons (at least three numbered
  vertices). Commander remains the host-only authority for purchases and orders.
  Marker creation alone must never spend supplies or spawn equipment.
- Automatically place requested quantities of game objects inside the selected
  deploy zone. Persist one native ground group identity per deployment zone and
  supply location; never silently split an expansion into another group. Preserve
  existing equipment on expansion. Reject unsuitable terrain,
  runway/parking positions and insufficient zone space; do not reject explicit
  individual relocation solely because of overlapping objects.
- Maintain the native mission integration, current-release save integrity and
  local host-only command authentication. Keep live DCS verification separate
  from offline tests.
