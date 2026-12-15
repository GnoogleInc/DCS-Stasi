-- Verify blocking, dynamic-slot fallback and same-session admission.
local now=0
local modelTime=0
local bridgeCalls=0
local session=string.rep("a",32)
local stage="restore"
local side={[1]=2,[2]=2}
local slots={[1]="observer_blue_1",[2]="dynamic"}
local gate,forced=nil,0
local relay,challenge=nil,nil
local blank=false
package.loaded.lfs={writedir=function()return "" end}
DCS={isServer=function()return true end,getRealTime=function()return now end,getModelTime=function()return modelTime end,setUserCallbacks=function(c)_G.cb=c end}
net={get_player_list=function()return {1,2} end,get_player_info=function(id,k)
        if k=="side" then return side[id] elseif k=="slot" then return slots[id] end
        return {side=side[id],slot=slots[id]}
    end,
    force_player_slot=function(id,s,slot)assert(s==0 and slot=="");side[id]=0;slots[id]="";forced=forced+1;return true end,
    send_chat_to=function()end,dostring_in=function(_,code)
        bridgeCalls=bridgeCalls+1
        local value=assert((loadstring or load)(code))()
        if blank then return "" end
        return value
    end}
StasiDebug={startupReport=function(c)challenge=c;return session.."|"..stage end}
local open=io.open
io.open=function(path,mode)
    if path=="StasiDebug/startup-report.txt" and mode=="rb" and relay then
        return {read=function()return relay end,close=function()end}
    end
    if mode=="wb" then return {write=function(_,value)if path=="StasiDebug/startup.state" then gate=value end end,close=function()end} end
end
dofile("rebuild/StasiDebugHook.lua")
cb.onMissionLoadBegin()
assert(cb.onPlayerTryChangeSlot(1,2,"dynamic")==false)
assert(cb.onPlayerTryChangeSlot(1,0,"")==nil)
assert(cb.onPlayerTryChangeSlot(1,2,"")==nil)
assert(cb.onPlayerTryChangeSlot(1,2,"observer_blue_1")==nil)
assert(cb.onPlayerTryChangeSlot(1,1,"observer_red_1")==false)
assert(cb.onPlayerTryChangeSlot(1,2,"artillery_commander_blue_1")==false)
assert(cb.onPlayerTryChangeSlot(1,2,"observer_blue_1_extra")==false)
cb.onSimulationStart()
cb.onSimulationFrame()
assert(forced==1 and side[2]==0 and side[1]==2 and gate=="none|loading")
assert(bridgeCalls==0)
modelTime=2;now=3;cb.onSimulationFrame()
assert(gate==session.."|restore" and side[1]==2)
side[2]=2;slots[2]="dynamic";cb.onPlayerChangeSlot(2);assert(side[2]==0 and forced==2)
cb.onPlayerChangeSlot(1);assert(side[1]==2 and forced==2)
stage="ready";blank=true;relay=session.."|ready|deadbeef";now=6;cb.onSimulationFrame()
assert(gate==session.."|restore")
relay=session.."|ready|"..challenge;now=9;cb.onSimulationFrame()
assert(gate==session.."|ready" and cb.onPlayerTryChangeSlot(1,2,"dynamic")==nil)
side[1]=2;cb.onPlayerChangeSlot(1);assert(side[1]==2)
cb.onSimulationStop();assert(gate=="none|loading")
assert(cb.onPlayerTryChangeSlot(1,2,"dynamic")==false)
io.open=open
print("startup admission checks passed")
