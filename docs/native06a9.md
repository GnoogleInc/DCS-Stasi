# Foundation 06a9 — experimental direct AI speed

Retain the full-speed route of 06a8. Add an opt-in F10 switch for newly dispatched supplier and ferry flights to call the DCS group controller's setSpeed(target,false) directly. The existing observer waits at least 60 seconds and verifies the group and unit identities, airborne state and absence of a player. Only a fresh planned arrival on the early first leg is eligible; at most one command per aircraft. Never persist the override into later waypoints or landing. No retries, no fresh-controller access, no forced velocity/teleportation. Switching off disables pending experimental calls. Default off each mission because earlier native controller access caused simulator crashes; pcall cannot prevent a native process crash.

Reference: DCS Controller:setSpeed docs (sse.snowflake.sh), MOOSE CONTROLLABLE:SetSpeed documentation; legacy src/mission/campaign/suppliers.lua avoids live controller calls and uses native Land. Keep that proven route as the default. The API commands an AI speed but does not guarantee actual speed.

Includes the host-only request sharing fix from the preceding commit. Archive identity and static checks; isolated helper tests added. Full Lua/Python suite and live DCS remain unverified.
