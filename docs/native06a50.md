# Foundation 06a50 — AI aircraft

## Game route revalidation
- Existing fictional game exclusion circles from located air/ground reports are shared among active Red
  aircraft. Updates and expiry increment a revision, while identical
  observations refresh their lifetime without a new revision.
- Red route checks run with the existing ten-second reconnaissance scan;
  unchanged geometry receives a fallback check every thirty seconds.
  Routes that remain clear are not rewritten. Newly spawned or retasked
  aircraft are included, as are returning flights.
- Explicit per-zone mission permissions and a designated review objective
  can exempt its own game zone, not the entire aircraft route. The current
  mission catalogue has no separate dedicated SEAD job. Player aircraft
  and civilian traffic do not consume the Red waypoint planner.
- These are abstract scripted game restrictions, not actual weapon
  envelopes. The registry is bounded to 16 zones and remains session-local.
  Waypoint progress is estimated from native position; live DCS mission
  controller behaviour still needs testing.

## Weapons and skill
- New AI ammunition procurement occurs on actual loadout authorisation,
  rather than periodic stockpiling. Previously purchased quantities are
  used first. The same request nonce cannot charge twice, and the host
  saves the ledger before publishing grants. A new sortie can buy its
  compatible loadout if funds permit; protected reserves remain protected.
- Existing native payload profiles remain unchanged. Failed or unused
  authorised loads are conservatively considered spent; in-flight retasking
  does not purchase another load. No new weapon/pylon combinations are
  asserted without native validation.
- Campaign-generated Red military airplanes and helicopters, Blue military
  helicopter deliveries and aircraft recovery use DCS Excellent skill.
  Civilian traffic and the protected supplier/test aircraft are unchanged.

## Live checks
Verify new aircraft spawn with Excellent skill and their compatible paid
loadout, repeat a grant and verify no extra charge, rehost and check the
weapon cost persists, and confirm that only intersecting unpermitted game
routes are changed after a simulated restriction update.
