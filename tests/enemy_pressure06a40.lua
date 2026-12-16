-- Only own game observer/victim location may create a local sector alert.
enemyAir={next=1000,qrfQueue={},flights={},pendingSpawn={},assignments={},requests={},qrfServed={},qrfCooldown={}}
territoryCapture={byId={
 [1]={id=1,x=0,z=0,owner="red"},
 [2]={id=2,x=200000,z=0,owner="red"},
 [3]={id=3,x=200,z=0,owner="neutral"}}}
Unit={Category={AIRPLANE=0,HELICOPTER=1,GROUND_UNIT=2}}
function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
started=0;campaignOffset=0
local target={getDesc=function()return {category=0}end,getPoint=function()error("must not read target position")end}
dofile("rebuild/lua/enemy_recon.lua")
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=f:read("*a");f:close()
assert(load(assert(code:match("(function enemyAir.qrfCandidates.-)%-%- Reuse a spare airborne"))))()
local function check(n)assert(enemyAir.pickQrf(n).site==1)end
local contact={object=target,type=true,observerPoint={x=200,z=0},lastTime=100}
enemyAir.reconGround({contact},100)
assert(enemyAir.localAlerts[1].reason=="unlocated-air" and not next(enemyAir.intel))
assert(enemyAir.combatLimit(100)==5)
check(100)
enemyAir.requests.a="1";enemyAir.assignments.a={kind="qrf",site=1}
check(100)
enemyAir.requests.b="2";enemyAir.assignments.b={kind="qrf",site=1}
assert(not enemyAir.pickQrf(100))
-- A reserved first launch can be revalidated even with the second pending.
assert(enemyAir.pickQrf(100,"a",1))
enemyAir.requests.a=nil;enemyAir.assignments.a=nil
enemyAir.flights.a={qrf=1}
enemyAir.recordQrf(1,100,110)
assert(enemyAir.pickQrf(110,"b",1))
assert(not enemyAir.pickQrf(110))
enemyAir.requests.b=nil;enemyAir.assignments.b=nil
enemyAir.flights.b={qrf=1}
enemyAir.recordQrf(1,100,120)
assert(not enemyAir.pickQrf(120))
enemyAir.flights={}
assert(not enemyAir.pickQrf(130)) -- cannot buy infinite replacements
-- A second active region remains preferred.
enemyAir.reconGround({},150,{{point={x=200000,z=0},at=150}})
assert(enemyAir.localAlerts[2].reason=="own-hit")
assert(enemyAir.pickQrf(150).site==2 and enemyAir.combatLimit(150)==6)
-- Unknown type, stale detection, and neutral territory cannot invent evidence.
enemyAir.noteUnlocated({object=target,type=false},200,{x=0,z=0})
assert(enemyAir.localAlerts[1].at==100)
enemyAir.noteUnlocated({object=target,type=true,lastTime=1},200,{x=0,z=0})
assert(enemyAir.localAlerts[1].at==100)
enemyAir.noteUnlocated({object=target,type=true},200,{x=100000,z=0})
assert(not enemyAir.localAlerts[3])
assert(enemyAir.combatLimit(1100)==3 and not enemyAir.pickQrf(1100))
-- Fresh alert after cooldown can request a new wave.
enemyAir.reconGround({{object=target,type=true,observerPoint={x=0,z=0},lastTime=1200}},1200)
check(1200)
print("Unlocated own-site evidence, two paid wave reservations, cooldown, new region and expiry passed")
