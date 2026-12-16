-- Campaign AI scheduler and sensor fusion logic with mocked game reports.
enemyAir={qrfQueue={},flights={},pendingSpawn={},assignments={},requests={},qrfServed={},qrfCooldown={}}
territoryCapture={byId={
 [1]={id=1,x=0,z=0,owner="red"},
 [2]={id=2,x=200000,z=0,owner="red"},
 [3]={id=3,x=400000,z=0,owner="red"},
 [4]={id=4,x=4000,z=0,owner="red"},
 [5]={id=5,x=600000,z=0,owner="blue"}}}
started=0;campaignOffset=0
function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e9 end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
Unit={Category={AIRPLANE=0,HELICOPTER=1,GROUND_UNIT=2}}
local function contact(id,category,x,at,defence)
    return {position={x=x,z=0},type=true,lastTime=at,object={
        getID=function()return id end,
        getDesc=function()return {category=category,attributes={["Air Defence"]=defence}} end,
        getGroup=function()return nil end}}
end
dofile("rebuild/lua/enemy_recon.lua")
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=f:read("*a");f:close()
local qrf=assert(code:match("(function enemyAir.qrfCandidates.-)%-%- Reuse a spare airborne"))
assert(load(qrf))()
assert(enemyAir.combatLimit(100)==3)
enemyAir.reconGround({contact(1,0,20000,100)},100)
assert(enemyAir.intel[4].air==1 and checkpointRequested)
-- A second source's ground contact doesn't erase the first air contact.
enemyAir.reconGround({contact(2,2,4000,110,true)},110)
assert(enemyAir.intel[4].air==1 and enemyAir.intel[4].airDefence==1)
assert(enemyAir.pickQrf(110).site==4 and enemyAir.combatLimit(110)==5)
enemyAir.reconGround({contact(3,0,200000,120),contact(4,0,400000,120)},120)
assert(enemyAir.combatLimit(120)==6)
enemyAir.flights[10]={qrf=4}
assert(enemyAir.pickQrf(120).site~=4)
assert(enemyAir.combatLimit(1100)==3 and not enemyAir.pickQrf(1100))
-- An unlocated / unknown contact does not create a classified game report.
enemyAir.reconGround({{type=false,position={x=0,z=0}}},1101)
assert(not enemyAir.intel[1])
print("Reactive game scheduler and multi-source intelligence checks passed")
