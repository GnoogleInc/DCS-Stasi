enemyAir={}
local function assertEqual(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
campaignOffset=0;started=0
local terrain=0
land={getHeight=function(p) return terrain end}
dofile("rebuild/lua/enemy_waypoints.lua")
local info={mode="plane",desc={speedMin=80,speedMax=350,Hmax=12000}}
local origin={x=0,y=100,z=0}
local target={x=100000,z=10000}
local home=origin
local cap=assert(enemyAir.planWaypoints(info,"cap","routine",origin,target,home))
local qrf=assert(enemyAir.planWaypoints(info,"qrf",enemyAir.routeUrgency({at=100},200),origin,target,home))
local old=assert(enemyAir.planWaypoints(info,"qrf",enemyAir.routeUrgency({at=100},500),origin,target,home))
local strike=assert(enemyAir.planWaypoints(info,"strike","routine",origin,target,home))
local bomber=assert(enemyAir.planWaypoints(info,"bomber","routine",origin,target,home))
assert(qrf.speed>old.speed and old.speed>cap.speed and qrf.station==old.station)
assert(strike.altitude<cap.altitude and bomber.altitude>cap.altitude)
terrain=3800
local raised=assert(enemyAir.planWaypoints(info,"strike","routine",origin,target,home))
assert(raised.altitude>=terrain+1500)
terrain=12000
assert(not enemyAir.planWaypoints(info,"cap","routine",origin,target,home))
terrain=0
local slow={mode="plane",desc={speedMin=30,speedMax=65,Hmax=8000}}
local recon=assert(enemyAir.planWaypoints(slow,"recon","routine",origin,target,home))
assert(recon.speed<=65 and recon.speed>=30)
local heli={mode="helicopter",desc={speedMax=90,Hmax=6000}}
local delivery=assert(enemyAir.planWaypoints(heli,"delivery","routine",origin,target,home))
assert(delivery.speed<=90 and delivery.landing==30)
local missing=assert(enemyAir.planWaypoints({mode="plane",desc={}},"qrf","priority",origin,target,home))
assertEqual(missing.speed,130)
local incompatible={mode="plane",desc={speedMin=200,speedMax=100}}
assert(not enemyAir.planWaypoints(incompatible,"cap","routine",origin,target,home))
local start,work,finish={id="start"},{id="work"},{id="finish"}
local departure={x=0,y=0,alt=100,type="TakeOffParking",speed=0,task=start}
local route=enemyAir.sortieRoute(departure,target,home,17,qrf,start,work,finish)
assertEqual(#route,5);assert(route[1]==departure and route[3].task==work)
assert(route[2].speed_locked and route[2].alt_type=="BARO" and not route[2].ETA_locked)
assertEqual(route[3].speed,qrf.speed);assertEqual(route[4].task,finish)
assertEqual(route[5].airdromeId,17);assertEqual(route[5].type,"Land")
assertEqual(route[5].task,finish);assert(not route[5].speed_locked)
local short=enemyAir.sortieRoute(departure,{x=2000,z=2000},home,17,qrf,start,work,finish)
assertEqual(#short,3);assertEqual(short[2].speed,qrf.speed)
local returning=enemyAir.returnRoute({x=100000,y=3000,z=10000},home,17,cap,finish)
assertEqual(returning[1].alt,3000);assertEqual(returning[3].type,"Land")
land.getHeight=function()return nil end
assert(not enemyAir.planWaypoints(info,"cap","routine",origin,target,home))
print("Game route role, urgency, aircraft bounds, terrain, task preservation and safe rejection passed")
