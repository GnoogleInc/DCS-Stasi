-- Actual hook: restored packet should not block the independent manifest.
local packet=string.rep("a",32)..";"..string.rep("b",32)..";0;new;none;none;none;0:0/250/none~none;0:0;none;none;0:0;12345678"
local wire=string.rep("b",32).."|none"
local now,restores,manifests=1,0,0
local accept=false
package.loaded.lfs={writedir=function()return "" end}
DCS={isServer=function()return true end,getRealTime=function()return now end,
    setUserCallbacks=function(c)_G.callbacks=c end}
io.open=function(path,mode)
    local value=path=="StasiDebug/restore.txt" and packet or path=="StasiDebug/enemy-aircraft.txt" and wire
    if value then return {read=function()return value end,close=function()end} end
end
StasiDebug={startupStatus=function()return "restore" end,
    restore=function(raw)assert(raw==packet);restores=restores+1;return accept and "loaded" or "invalid" end,
    enemyAircraft=function(session,raw)assert(session==string.rep("b",32) and raw=="none");manifests=manifests+1;return "accepted" end}
net={dostring_in=function(_,code)return assert((loadstring or load)(code))()end,send_chat=function()end}
dofile("rebuild/StasiDebugHook.lua")
callbacks.onSimulationFrame()
assert(restores==1 and manifests==0)
now=2;accept=true;callbacks.onSimulationFrame()
assert(restores==2 and manifests==1)
now=3;callbacks.onSimulationFrame()
assert(restores==2 and manifests==1)
callbacks.onMissionLoadBegin()
now=4;callbacks.onSimulationFrame()
assert(restores==3 and manifests==2)
print("startup bridge checks passed")
