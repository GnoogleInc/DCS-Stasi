-- Exercise the same native functions used in the prepared mission.
local file=assert(io.open(arg and arg[1] or "/tmp/stasi-runtime.lua","rb"))
local src=file:read("*a");file:close()
local function section(a,b)
 local i=assert(src:find(a,1,true))
 local j=assert(src:find(b,i+#a,true))
 assert((loadstring or load)(src:sub(i,j-1)))()
end
ground={limit=2400,hq=131,records={}}
garrison={scenery={records={}}}
transport={}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
local base={id=131,x=0,z=0,owner="blue",kind="airbase"}
local field={id=1440,x=700,z=0,owner="blue",kind="outpost"}
local dest={id=2020,x=900,z=0,owner="neutral",kind="oil",name="Test"}
territoryMap={sites={base,field,dest}}
territoryCapture={byId={[131]=base,[1440]=field,[2020]=dest}}
section("ground.captureJobs={}","function ground.charterRoute")
section("function ground.charterSource","function ground.poll(b,now")
section("function transport.split","function transport.debit")
section("garrison.outages={}","function garrison.sceneAdd")
assert(ground.charterSource(dest,true)==base and ground.charterSource(dest,false)==field)
field.owner="red";assert(ground.charterSource(dest,false)==base)
local key=string.rep("a",32)
local job=key..":2020:air:60:-2100:3000:800:900"
local first,cargo=transport.split("none~none~"..job.."~2020:1860")
local restored
cargo,restored=garrison.parseOutages(cargo,60,territoryCapture.byId)
cargo,ground.resumeJobs=ground.splitCharters(cargo)
assert(first=="none" and cargo=="none" and ground.charterSnapshot(20)==job)
assert(ground.buildLimit()==2396 and restored[2020]==1860)
assert(ground.resumeJobs[2020].via[1].x==800)
local paid=false
function debugAck() paid=true end
function ground.say()end
function garrison.airfield()return {},{} end
function garrison.position()return {x=900,z=0,y=10} end
function ground.charterRoute(start,finish,via)
 assert(start.x==-2100 and via[1].z==900)
 return {{alt=900}},{start,via[1],finish}
end
Unit={getDescByName=function()return {}end}
Group={Category={HELICOPTER=1}}
country={id={CJTF_BLUE=1}}
land={getHeight=function()return 0 end}
math.atan2=math.atan2 or math.atan
Fleet={aircraft={spawn=function() return {} end,lookup=function()
 return {getID=function()return 1 end,getPoint=function()return {x=-2000,z=3200} end},nil,false,
 {getID=function()return 2 end}
end}}
assert(ground.capturePoll({},30))
assert(ground.capturePoll({},36))
assert(not paid and ground.captureJobs[2020].confirmed)
assert(ground.charterSnapshot(36)==key..":2020:air:66:-2000:3200:800:900")
campaignOffset=0;started=0
timer={getTime=function() return 60 end}
local slot={production=true,confirmed=true,spawned=true,name="workshop"}
local r={site=dest,props={slot}}
garrison.scenery.records[2020]=r
function garrison.sceneObject()return nil end
garrison.sceneObserve(r)
assert(garrison.outageSnapshot(61)=="2020:1860" and checkpointRequested)
garrison.repairProduction(1859);assert(slot.dead)
garrison.repairProduction(1860);assert(not slot.dead and not slot.spawned and not garrison.outages[2020])
print("Charter reservation, restored waypoints, dispatch, production damage and repair passed")
