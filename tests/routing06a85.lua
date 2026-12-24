-- Run against the generated mission with a small synthetic DCS map.
local f=assert(io.open(arg and arg[1] or "/tmp/stasi-runtime.lua","rb"))
local src=f:read("*a");f:close()
local function section(a,b)
    local i=assert(src:find(a,1,true))
    local j=assert(src:find(b,i+#a,true))
    assert((loadstring or load)(src:sub(i,j-1)))()
end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function finite(n)return type(n)=="number" and n==n and math.abs(n)<math.huge end
function log()end
enemyAir={}
local A=enemyAir
land={getHeight=function()return 0 end}
dofile("rebuild/lua/enemy_waypoints.lua")
dofile("rebuild/lua/enemy_recon.lua")
section("function enemyAir.recoveryRoute","function enemyAir.tryGameDiversion")
local info={mode="plane",desc={Hmax=8000,speedMax=350,speedMin=80}}
function spec()return info end
local a,b={x=0,z=0,y=0},{x=120000,z=0,y=0}
local function plan(role,opts)return A.planWaypoints(info,role,"routine",a,b,a,false,opts or {now=100})end
local wp=assert(plan("cap"))
assert(not wp.detour and wp.length==240000 and wp.out[2].alt<wp.altitude and wp.back[#wp.back-1].alt<wp.altitude)
local first={type="TakeOffParkingHot",x=0,y=0}
local work={id="Orbit",params={altitude=2000}}
local hold={id="ComboTask"}
local function check(p,zones)
    local route=A.sortieRoute(first,b,a,4,p,hold,work,hold)
    assert(route[1]==first and route[#route].airdromeId==4 and #route==p.pointCount)
    local count=0
    for i=2,#route do
        local prev,q=route[i-1],route[i]
        assert(A.gameSegmentClear({x=prev.x,z=prev.y},{x=q.x,z=q.y},zones,i==2))
        if q.task==work then count=count+1;assert(i==p.workIndex) end
    end
    assert(count==1)
    return route
end
local direct=check(wp,{})
assert(direct[#direct-1].speed<wp.returnSpeed)
A.gameZoneRecord(6,{x=60000,z=0},70)
A.gameZoneRecord(7,{x=65500,z=2000},70)
local zones=A.routeZones(100)
local reroute=assert(plan("strike"))
assert(reroute.detour and reroute.length>wp.length)
check(reroute,zones)
assert(not plan("strike",{now=370}).detour)
local r={gameRoute=direct,waypointPlan=wp}
assert(A.gameRouteConflict(r,zones,{x=35000,z=0}) and r.gameRouteIndex==3)
assert(A.gameRouteConflict(r,{{x=15000,z=0,radius=3000}},{x=35000,z=0})) -- return crosses it
local diverted,updated=A.gameDiversionRoute({x=34000,z=0,y=4000},b,a,4,info,wp,{start=hold,work=work,finish=hold},zones,false)
assert(diverted[updated.workIndex].task.params.altitude==updated.altitude and work.params.altitude==2000)
A.gameZoneRecord(8,b,100)
assert(not plan("cap") and plan("strike",{now=100,assignment={seadId=8}}))
A.gameZones={}
land.getHeight=function(p)return math.abs(p.x-60000)<4500 and math.abs(p.y)<6000 and 7500 or 0 end
local ridge=assert(plan("delivery"))
assert(ridge.detour and ridge.length>wp.length)
land.getHeight=function()return 9000 end
assert(not plan("cap"))
land.getHeight=function()return 0 end
local function field(id,x,z)
    return {getCoalition=function()return 1 end,getID=function()return id end,getPoint=function()return {x=x,y=0,z=z}end}
end
local fields={[1]=field(1,120000,0),[2]=field(2,0,40000),[3]=field(3,0,10000)}
coalition={side={RED=1}}
territoryCapture={byId={},nativeReady={},resolveAirbase=function(s)return fields[s.id]end}
for i=1,3 do
    territoryCapture.byId[i]={id=i,kind="airbase",owner=i==3 and "blue" or "red"}
    territoryCapture.nativeReady[i]=true
end
local flight={base=1,id=13}
local function recover(low)return A.recoveryRoute(flight,a,fields[1],low,hold,100)end
assert(recover(false)==fields[1] and recover(true)==fields[2])
A.gameZoneRecord(11,b,99)
local base,id,route,rtb=recover(false)
assert(base==fields[2] and id==2 and route[#route].airdromeId==2 and route[#route].task==hold and rtb.length==40000)
A.gameZoneRecord(12,fields[2]:getPoint(),99)
assert(not recover(false) and recover(true)==fields[2])
print("Generated recovery, terrain alternates, live detours, report expiry and native task continuity passed")
-- A real launch builder must preserve the site landing task exactly once.
dofile("rebuild/lua/enemy_delivery.lua")
debugSession="12345678"
A.serial=0
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=4}}}}}
Group={Category={HELICOPTER=2},getByName=function()end}
Unit={getByName=function()end}
A.gameZones={}
A.gameZoneRecord(13,{x=42000,z=0},99)
info={mode="helicopter",desc={Hmax=3500,speedMax=80}}
function A.home()return field(4,0,0)end
function A.deliveryPoint()return b end
function A.departure()
    return {x=400,y=0,z=200,id=9},{x=400,y=200,speed=0,type="TakeOffParkingHot"},"parking"
end
local spawned=0
function A.beginSpawn(_,record,data)
    spawned=spawned+1
    local points=data.route.points
    assert(record.waypointPlan.detour and points[1].x==400 and points[1].task==record.missionTasks.start)
    assert(points[#points].airdromeId==4)
    local landings=0
    for _,point in ipairs(points) do
        for _,task in ipairs(point.task.params.tasks) do
            if task.id=="Land" then landings=landings+1;assert(point.x==b.x and task.params.duration==120) end
        end
    end
    assert(landings==1)
    return true
end
local kit={site={id=6}}
assert(A.launchDelivery(flight,kit,100))
A.gameZoneRecord(14,b,100)
assert(not A.launchDelivery(flight,kit,101) and spawned==1)
print("Delivery departure, detour, single site landing and blocked launch passed")
