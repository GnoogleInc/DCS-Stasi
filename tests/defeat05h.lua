-- Real mission and host hook exercised with simulator API stubs.
local header=[[
local clock=0
local messages={}
timer={getTime=function()return clock end,scheduleFunction=function()end}
coalition={side={BLUE=2},getPlayers=function()return {}end}
world={event={},addEventHandler=function()end}
env={info=function(s)messages[#messages+1]=s end,warning=error}
missionCommands={addCommandForCoalition=function()end}
trigger={action={outText=function()end}}
]]
local body=[[
local session=string.rep('a',32)
local wire=boot..';'..session..';599;new;none;none;none;16:16:12:24;0:0:0:0;599:0'
assert(StasiDebug.restore(wire..';'..checksum(wire))=='loaded')
assert(nextIncome==1 and not terminal and campaignOffset==599)
checkpoint(0);assert(sequenceNo==0)
clock=1;checkpoint(clock);assert(sequenceNo==1 and nextIncome==601)
checkpoint(clock);assert(sequenceNo==1)
assert(StasiDebug.defeat(string.rep('b',32),600)=='invalid')
assert(StasiDebug.defeat(session,600)=='defeated')
assert(terminal and terminalTime==600)
assert(StasiDebug.submit(session,string.rep('c',32),'add','Su-25T',1,'')=='invalid')
clock=3601;checkpoint(clock);assert(sequenceNo==1)
assert(tick(nil,clock)==clock+2)
assert(terminalTime==600)
-- Restore terminal save without queuing previously pending aircraft.
ready=false;terminal=false;debugQueue={}
wire=boot..';'..session..';600;new;'..string.rep('d',32)..':F-16C_50;none;none;16:16:12:24;aircraft;0:1'
assert(StasiDebug.restore(wire..';'..checksum(wire))=='loaded')
assert(terminal and #debugQueue==0 and terminalTime==600)
print('PASS: income checkpoint after rehost, session-bound defeat, terminal tick and restore')
]]
local f=assert(io.open('rebuild/lua/foundation.lua','r'));local src=f:read('*a');f:close()
assert((loadstring or load)(header..'\n'..src..'\n'..body))()
