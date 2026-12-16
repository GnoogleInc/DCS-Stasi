-- Game objective coordination with mocked native report and flight state.
local file=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=file:read("*a");file:close()
enemyAir={manifest={},states={},relocated={},profiles={},upgrades={},upgradeApplied={},grants={},next=300,requests={},assignments={},flights={},pendingSpawn={},drones={UAV=true},qrfQueue={}}
ready=true;terminal=false;debugSession="session";started=0;campaignOffset=0
local clock=1100
timer={getTime=function()return clock end}
StasiDebug={};garrison={sites={}}
territoryCapture={byId={[1]={id=1,owner="red",openingOwner="red",kind="airbase",x=0,z=0},[2]={id=2,owner="blue",openingOwner="red",kind="outpost",x=1000,z=0}}}
function log()end
dofile("rebuild/lua/enemy_recon.lua")
dofile("rebuild/lua/enemy_counter.lua")
local parser=assert(code:match("(function StasiDebug.enemyAircraft.-)function enemyAir.change"))
assert(load(parser))()
assert(StasiDebug.enemyAircraft("session","100:1:UAV:a~none~none~none~none~900:2:p:g~25:none")=="accepted")
local id,r=enemyAir.counterObjective()
assert(id=="900" and r.ground and enemyAir.counterStage(id,r,1100)=="needs-support")
enemyAir.requests[7]="1";enemyAir.assignments[7]={kind="strike",site=2}
assert(enemyAir.counterStage(id,r,1100)=="support-active")
assert(enemyAir.counterStage(id,r,1100,7)=="needs-support") -- revalidation of own request
enemyAir.requests={};enemyAir.assignments={}
enemyAir.counterFlightOutcome({operationId=id},"l")
assert(enemyAir.counterStage(id,r,1100)=="support-cooldown")
clock=1400
assert(enemyAir.counterStage(id,r,1400)=="needs-support")
enemyAir.counterFlightOutcome({operationId=id},nil)
assert(enemyAir.counterStage(id,r,1400)=="ready")
enemyAir.hostDefence[2]=1400
assert(enemyAir.counterStage(id,r,1400)=="held-threat")
enemyAir.hostDefence={}
enemyAir.flights[8]={counterId=id}
assert(enemyAir.counterStage(id,r,1400)=="transport")
enemyAir.counterFlightOutcome({counterId=id,delivered=false},"l")
assert(enemyAir.counterSpent[id] and enemyAir.counterResults[id]=="u")
assert(enemyAir.counterWire()=="900:u")
-- Separate pending objective requires a real visit when reconnaissance exists.
enemyAir.counterRequests["1000"]={site=2,status="p",expansion=false}
enemyAir.flights={}
assert(enemyAir.counterStage("1000",enemyAir.counterRequests["1000"],1500)=="awaiting-recon")
enemyAir.reconObservedVisit[2]=1490
assert(enemyAir.counterStage("1000",enemyAir.counterRequests["1000"],1500)=="ready")
assert(StasiDebug.enemyAircraft("session","100:1:UAV:a~none~none~none~none~900:2:p:g|1000:2:p~25:none~30000:15000:100:g")=="accepted")
assert(#enemyAir.hostReviews==1 and enemyAir.hostReviews[1].x==30000 and enemyAir.hostReviews[1].site==0)
assert(StasiDebug.enemyAircraft("session","100:1:UAV:a~none~none~none~none~900:2:p:g|1000:2:p~25:none~bad")=="invalid")
print("Shared game objective stages, transport abort receipts and hold policy passed")
