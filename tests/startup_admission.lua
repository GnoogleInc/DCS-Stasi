-- Verify blocking, dynamic-slot fallback and same-session admission.
local now=0
local session=string.rep("a",32)
local stage="restore"
local side={[1]=0,[2]=2}
local gate,forced=nil,0
package.loaded.lfs={writedir=function()return "" end}
DCS={isServer=function()return true end,getRealTime=function()return now end,setUserCallbacks=function(c)_G.cb=c end}
net={get_player_list=function()return {1,2} end,get_player_info=function(id,k)assert(k=="side");return side[id]end,
    force_player_slot=function(id,s,slot)assert(s==0 and slot=="");side[id]=0;forced=forced+1;return true end,
    send_chat_to=function()end,dostring_in=function(_,code)return assert((loadstring or load)(code))()end}
StasiDebug={startupReport=function()return session.."|"..stage end}
local open=io.open
io.open=function(path,mode)
    if mode=="wb" then return {write=function(_,value)if path=="StasiDebug/startup.state" then gate=value end end,close=function()end} end
end
dofile("rebuild/StasiDebugHook.lua")
cb.onMissionLoadBegin()
assert(cb.onPlayerTryChangeSlot(1,2,"dynamic")==false)
assert(cb.onPlayerTryChangeSlot(1,0,"")==nil)
cb.onSimulationFrame()
assert(forced==1 and side[2]==0 and gate==session.."|restore")
side[2]=2;cb.onPlayerChangeSlot(2);assert(side[2]==0 and forced==2)
stage="ready";now=3;cb.onSimulationFrame()
assert(gate==session.."|ready" and cb.onPlayerTryChangeSlot(1,2,"dynamic")==nil)
side[1]=2;cb.onPlayerChangeSlot(1);assert(side[1]==2)
cb.onSimulationStop();assert(gate=="none|loading")
assert(cb.onPlayerTryChangeSlot(1,2,"dynamic")==false)
io.open=open
print("startup admission checks passed")
