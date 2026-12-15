# Single startup admission gate

Legacy src/mission/startup.lua announces successful startup after its coroutine
completes but has no authoritative slot admission check. The rebuild previously
called the campaign ready when the save was restored, then separately announced
mission readiness after warehouse publication. The hook only sent chat advice.

The normal launcher-installed hook now owns the READY announcement and gate.
Stages: mission/host connection, restore, native ammo verification, enemy
manifest and Red airfield ownership, player slot inventory verification and
clearance of premature aircraft/command slots. Startup native work runs before ordinary reconciliation
so an early player is not claimed against the ledger. A successful native
warehouse publication uses existing readback. Decorative ramp displays and
near-player garrisons continue streaming after admission. A failing required
airfield or warehouse leaves admission closed and logs the reason.

Startup ownership pacing: the old one-airfield-per-two-second tick required
about 86 simulation seconds for 43 non-HQ bases. Before admission only,
advance at 0.25 simulation seconds after each native ownership operation
(roughly 10.75 seconds for 43 successful operations); retain the existing
one-operation rule and two-second cadence when waiting or on retry backoff.
All airfields receive a first verification attempt. Unresolved hostile bases
are deferred and cannot host native flights or be captured until verified.
Captured friendly airfields and warehouses remain required. The resolver
uses native names and unambiguous local airdrome geometry; never treats a
failed lookup as verified. The hook can receive READY through Commander
relaying a challenge-bound mission log report when a_do_script drops its
scalar result. The captured-airbase warehouse pass runs
immediately after ownership verification. Normal gameplay retains its two
second cadence. The READY verification tick returns before cosmetic spawn
and normal mission updates. Log progress every eight verified airfields
and at completion. Actual DCS load times depend on native API and host work.

Permit spectators and the existing Blue Observer role (observer_blue_N).
The host must enter Blue Observer and unpause on listen servers that do not
start the model clock at role selection. Do not call mission Lua until the
model clock exceeds one second. Reject all other slot attempts via
onPlayerTryChangeSlot; dynamic slots
may bypass that callback, so onPlayerChangeSlot and a periodic player census
use net.force_player_slot(id,0,"") to return players (including the host)
to spectators. Never eject the permitted observer. Do not disconnect clients.
nil on permitted attempts leaves
normal slot rules unchanged. Once open, the gate is latched for the session;
mission stop/load resets it. Only the hook sends READY after a census with only spectators or permitted observers.
The hook is installed for the Stasi launcher session; do not host unrelated
missions in that process with this hook installed.

Commander uses the same session-bound startup.state with a fresh hook pulse.
Restore status is no longer called ready; normal orders require open admission.
No fake percentage or fixed countdown. Enter Blue Observer, unpause the server and wait for READY.
References: https://wiki.hoggitworld.com/view/DCS_func_force_player_slot ,
https://forum.dcs.world/topic/353411-hookonplayertrychangeslotnumber-playerid-number-side-string-slotid-does-not-support-dynamic-slots/

Mock tests added, not executed; live dynamic-slot and listen-server host
enforcement must be verified. Rehost with a fully restarted DCS/hook.
