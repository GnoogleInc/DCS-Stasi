-- Exercise actual mission code without calling DCS native operations.
local header=[[
timer={getTime=function()return 0 end,scheduleFunction=function()end}
coalition={side={BLUE=2},getPlayers=function()return {}end}
world={event={},addEventHandler=function()end}
env={info=function()end,warning=error}
missionCommands={addCommandForCoalition=function()end}
trigger={action={}}
]]
local test=[[
local id=string.rep('a',32)
local session=string.rep('b',32)
local packet=table.concat({boot,session,'60','new',id..':C-130','none','none','16:16:12:24','1:0:0:0','0:0'},';')
assert(StasiDebug.restore(packet..';'..checksum(packet))=='loaded')
assert(#debugQueue==0)
assert(paid[id] and paid[id].reason=='restored paid cargo')
assert(outcomes[id]=='restart')
local applied=0
depot.ready=true;depot.stock={16,16,12,24}
depot.deliver=function(b,o,now) applied=applied+1;depot.stock={17,16,12,24};return true end
assert(debugPoll({},2,true,false))
assert(outcomes[id]=='complete' and paid[id].done and applied==1)
debugPoll({},4,true,false)
assert(applied==1 and #debugQueue==0)
-- Keep the parked fleet when there is already an arrival reserve.
local r=fleet.records[1]
r.display={phase='visible',stand={id=7,kind=104,x=0,y=0,z=0},name='proxy'}
local retired=0
spec=function()return {mode='large',rad=28}end
reserve=function()return {},{},{large={id=6}}end
retire=function()retired=retired+1;return true end
assert(prepareArrival({},6,{kind='C-130'}))
assert(retired==0 and r.display)
reserve=function()return {},{},{} end
clear=function()return true end
assert(prepareArrival({},8,{kind='C-130'})==nil)
assert(retired==1)
local field={getRunways=function()return {{position={x=0,z=0},course=0,length=3000,width=40}} end,
getParking=function()return {} end}
assert(onArrivalField(field,{x=100,z=10}))
assert(not onArrivalField(field,{x=100,z=200}))
print('PASS: restored cargo, parking preservation and arrival geometry')
]]
local f=assert(io.open('rebuild/lua/foundation.lua','r'));local src=f:read('*a');f:close()
assert((loadstring or load)(header..'\n'..src..'\n'..test))()
