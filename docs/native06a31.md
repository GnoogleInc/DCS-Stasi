# Foundation 06a31 - neutral country, unarmed Red sorties, prompt Red departures

Three defects observed in the live 06a30 session (15 December, 69 minute
campaign, mission end at 4139.6 s with no crash) are addressed. None of them
changed the release archive; all changes are applied when the launcher prepares
the mission from the template.

## Neutral country for ambient traffic

`civilian_traffic.lua` resolved a Neutral-side country from
`coalition.getCountries(NEUTRAL)` and `env.mission.coalition.neutrals.country`.
The trusted template leaves `coalition.neutrals.country` empty, so the subsystem
logged `civilian traffic disabled: no native neutral country available` on every
poll and never ran.

`rebuild/neutral07.py` now assigns exactly one neutral country to the `mission`
member at prepare time: `UN_PEACEKEEPERS` (id 82). That id is the one the
installed DCS database assigns in `Scripts/Database/db_countries.lua`, and it
matches the ids the mission file already uses for CJTF Blue (80) and CJTF Red
(81). The runtime already prefers `UN_PEACEKEEPERS` when resolving the ambient
speaker. The template archive stays byte identical, so previous releases and
saves are untouched, and the neutral fingerprint is part of the checkpoint stamp
so a mission prepared before this change is never reused.

## Unarmed Red sorties no longer held

`enemyAir.verifySpawn` refused every spawn whose native ammunition readback was
not a table. DCS returns no ammunition table at all for an airframe that carries
no weapons, so every clean sortie was held and the airframe left the campaign:
`Red airframe held 601 ammunition not ready` for RQ-1A Predator, MQ-9 Reaper and
the Mi-8MT delivery flights (all logged `expected missiles=0 bombs=0`).

A sortie that bought no stores now registers without an ammunition readback. A
paid loadout still requires an exact missile/bomb count; there is no change to
the receipt, refund or duplication rules.

## Red departures start airborne

Every ground departure at every Red airfield returned an accepted `addGroup` and
then no native group or unit at all: parking stands 0, 1, 2, 6 and 20, and the
cleared runway, at airfields 120, 129, 736 and 1279. The airborne start above the
same field verified on every attempt. Each sortie therefore wasted two failed
modes and about 100 seconds before flying, and the log carried a repeated
`Red spawn absent; fallback ... next mode 2/3` trail.

Red flights now begin with the airborne start. If that is absent, the existing
bounded retry still offers one ground attempt (parking, then runway) before the
airframe is held, and the ladder no longer cycles between modes. The preference
can be reverted to parking first once the native ground-start cause is
identified; that cause is still unverified.

## Verification status

- Offline: `tests/neutral07.py` (patch anchor, one neutral country, unchanged
  belligerents, idempotence refusal, stable fingerprint), `tests/enemy06.py`,
  `tests/enemy07.py`, `tests/enemy_delayed_spawn.py`, `tests/enemy_ammo08.py`,
  `tests/enemy_departure.py`, `tests/enemy_native_roles.py`,
  `tests/enemy_presence.py`, `tests/enemy_uav14.py` and
  `tests/garrison06a25.py` pass. `tools/check_release.py` and
  `tools/check_playable.py` pass and the prepared mission still compiles under
  Lua 5.1.
- Live DCS: **awaiting testing.** Expect ambient civilian flights once the
  mission is unpaused, no `no native neutral country` message, Red aircraft
  airborne within roughly 15 seconds of a launch decision, and no
  `ammunition not ready` hold for unarmed types.
