-- Offline exercise of the actual source; no DCS native APIs are executed.
local header=[[
timer={getTime=function()return 0 end,scheduleFunction=function()end}
coalition={side={BLUE=2},getPlayers=function()return {}end}
world={event={},addEventHandler=function()end}
env={info=function()end,warning=error}
missionCommands={addCommandForCoalition=function()end}
trigger={action={}}
]]
local test=[[
local initial=#fleet.records
local b={getID=function()return 32 end,getPoint=function()return {x=0,y=0,z=0}end}
Unit={Category={AIRPLANE=0,HELICOPTER=1},getDescByName=function(kind)return {category=kind=="AH-64D_BLK_II" and 1 or 0,speedMax=300,fuelMassMax=4000}end}
country={id={CJTF_BLUE=1}}
Group={Category={AIRPLANE=0}}
coord={LLtoLO=function(lat,lon,alt)return {x=0,y=alt,z=-64000}end}
land={getSurfaceType=function()return 3 end,getHeight=function()return 800 end}
reserve=function()return {},{},{plane={id=7},large={id=6}}end
local created={}
coalition.addGroup=function(_,_,data)created[#created+1]=data;return {}end
local id=string.rep('a',32)
assert(StasiDebug.submit(debugSession,id,'aircraft','F-16C_50',1,'')=='queued')
assert(StasiDebug.submit(debugSession,id,'aircraft','F-16C_50',1,'')=='duplicate')
assert(StasiDebug.submit(debugSession,string.rep('b',32),'aircraft','AH-64D_BLK_II',1,'')=='limit')
assert(#fleet.records==initial and outcomes[id]=='restart')
assert(debugPoll(b,2,true,false))
assert(#created==1 and #fleet.records==initial and outcomes[id]=='applied')
local route=created[1].route.points
assert(route[#route].type=='Land' and route[#route].airdromeId==32)
assert(created[1].units[1].payload.fuel==4000)
local f=debugFlights[created[1].name];assert(f.aircraft and not f.cargo)
local exists=true
local plane={isExist=function()return true end,getID=function()return 11 end,getPlayerName=function()end,
getLife=function()return 100 end,inAir=function()return not f.landed end,
getPoint=function()return {x=10,y=0,z=10}end,getVelocity=function()return {x=0,z=0}end}
local group={isExist=function()return exists end,getID=function()return 10 end,getUnit=function()return plane end,destroy=function()exists=false end}
Group.getByName=function()if exists then return group end end
arrivalStand=function()return 7,{x=10,y=0,z=10},'stand 7'end
for t=62,84,2 do debugPoll(b,t,true,false) end
assert(#fleet.records==initial and exists)
f.landed=true
for t=86,106,2 do debugPoll(b,t,true,false) end
assert(not exists and #fleet.records==initial and f.state=='retiring')
debugPoll(b,108,true,false)
assert(#fleet.records==initial+1 and outcomes[id]=='complete' and not aircraftPending[id])
for t=110,120,2 do debugPoll(b,t,true,false) end
assert(#fleet.records==initial+1)
-- A missing inbound aircraft is not credited.
local id2=string.rep('c',32)
assert(StasiDebug.submit(debugSession,id2,'aircraft','Su-25T',1,'')=='queued')
assert(debugPoll(b,122,true,false))
local second=debugFlights[created[2].name];second.destroyed=true
debugPoll(b,124,true,false)
assert(outcomes[id2]=='lost' and #fleet.records==initial+1)
-- Cargo and debug transports request fast transit without locking final speed.
local ok=startSupplier(b,{id=string.rep('d',32),quantity=1,kind='C-130',cargo={1,0,0,0},action='supplier'},126)
assert(ok)
local fast=created[#created]
assert(#fast.route.points==2 and fast.route.points[2].type=='Land')
assert(fast.route.points[1].speed==285 and fast.route.points[1].speed_locked==true)
assert(fast.units[1].speed==285 and fast.route.points[2].speed==85)
assert(not debugFlights[fast.name].origin)
debugFlights[fast.name].finished=true
supplierOptions.roundtrip=true
assert(startSupplier(b,{id=string.rep('e',32),quantity=1,kind='C-130',cargo={1,0,0,0},action='supplier'},128))
local rt=created[#created]
assert(#rt.route.points==3 and rt.route.points[2].type=='LandReFuAr')
assert(debugFlights[rt.name].origin)
print('PASS: aircraft handoff and loss, fast cargo route, optional round trip')
]]
local f=assert(io.open('rebuild/lua/foundation.lua','r'));local src=f:read('*a');f:close()
assert((loadstring or load)(header..'\n'..src..'\n'..test))()
