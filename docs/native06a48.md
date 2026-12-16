# Foundation 06a48 — Diversion-first aircraft routing

Supersedes the automatic withdrawal rule of 06a47. A located, identified
native game SAM/air-defence observation creates a temporary fictional circular
map exclusion. The default is a fixed 5 km gameplay buffer, not an actual DCS
weapon envelope or a claim about engagement range. Unknown locations remain
reports but cannot create a geometric obstruction.

The bounded generic game-map detour search checks the route from the aircraft
to its existing objective and the return leg. An available path preserves the
original native work and landing tasks, rechecking terrain using the existing
role and speed profile. An aircraft already inside a game exclusion can leave
it; a goal inside an exclusion is inaccessible. Up to eight recent per-flight
obstacles are retained for five simulation minutes. Repeated unchanged reports
do not continuously reset the native task.

The controller must accept a diversion before it is displayed as selected.
A refusal leaves it pending for a later check. Only failure to find a valid
game route interrupts the duty and holds the game objective; the return path
also tries the generic detour. If no geometric return path exists the existing
native return fallback remains available. Delivery already completed is not
reissued. Existing fuel, aircraft identity, ground-operation holds, weapons and
capacity rules are unchanged.

This changes mission-script waypoints, not the built-in flight control AI.
DCS may fly curved turns or execute tasks differently; exact separation and
true weapon range are not verified. Reassigning an active native orbit or
work task may restart that task's native timer. An aircraft already explicitly
returning is not repeatedly retasked. Live testing in DCS is required.

Offline fixture checks: clear path, valid detour retaining the original
objective, inability to reach an excluded objective, no return for unlocated
contacts, controller rejection/retry, unchanged-observation deduplication and
verified return decision only after route failure.
