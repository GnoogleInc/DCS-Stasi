# Shared aircraft manager
One native creation boundary for all game aircraft: Blue ramp, ferry and
supplier, landing tests and runway blocker, Red fighter/recon/bomber and
transport, civilian, and disconnected-player replacements. There are
seven actual native creation call sites before consolidation (Red transports
already called Red's beginSpawn). They now all call Fleet.aircraft.spawn.
The common implementation normalises missing unit fields, checks names,
validates coordinates, and calls the native API once. It never reads a newly
returned native handle. Existing callers retain their queue and settlement
semantics, so a ramp proxy cannot turn into a new airframe and a civilian
flight cannot credit stock. Red and ramp use shared native identity checks;
civilian and replacement use the common delayed registration window. Red
departure and landing geometry use the shared implementation; supplier
arrival uses the same geometry. Existing supplier route planner, formation
handoff and diagnostic controllers are retained; this is not a replacement
of all role-specific monitoring or retirement code. The legacy fleet.lua
layout and parkedIdentity are references, not a second running system.
The world build asserts there are no remaining direct aircraft pcall
addGroup calls and fingerprints the manager. Native DCS verification pending.

Single-aircraft retirement identity checks are now shared by ramp, Red, civilian and player recovery. Red, civilian and player recovery confirm delayed disappearance through the same helper; ramp retains its existing short settling window. Multi-aircraft supplier and test formation handoff stays role-specific.
