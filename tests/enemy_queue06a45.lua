-- Native scheduler stand-ins: paid queue priority, final-slot reservation and coverage.
enemyAir={synced=true,startupPublished=true,states={},manifest={},grants={},assignments={},requests={},requestStarted={},
    flights={},pendingSpawn={},lastSortie={},drones={},next=0,qrfQueue={}}
territoryCapture={byId={
    [1]={id=1,x=0,z=0,owner="red"},[2]={id=2,x=20000,z=0,owner="red"},[3]={id=3,x=200000,z=0,owner="red"}}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn(s)error(s)end
local file=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=file:read("*a");file:close()
assert(load(assert(code:match("(function enemyAir.coverage.-)function enemyAir.planRequest"))))()
assert(load(assert(code:match("(function enemyAir.regionKey.-)function enemyAir.combatLimit"))))()
assert(load(assert(code:match("(function enemyAir.poll.-)world.addEventHandler"))))()
dofile("rebuild/lua/enemy_objectives.lua")
enemyAir.modelRole=function()return "fighter" end
enemyAir.readyAircraft=function(r)return r~=nil end
for i=1,3 do
    local id=tostring(i);enemyAir.manifest[id]={id=id,base=i,model="MiG-21Bis"}
end
-- CAP bases in the same region should not all count as distinct coverage.
assert(enemyAir.pickAircraft("fighter",100,nil,{[1]=true}).id=="3")
-- Recon allocation uses the actual game review point, not the UI reference.
enemyAir.drones={UAV=true}
for _,r in pairs(enemyAir.manifest) do r.model="UAV" end
assert(enemyAir.pickAircraft("recon",100,1,nil,nil,{x=195000,z=0}).id=="3")
-- Set up two paid requests with opposite purchase and objective order.
enemyAir.requests={["1"]="q",["2"]="c"}
enemyAir.grants={["1"]={nonce="q"},["2"]={nonce="c"}}
enemyAir.assignments={["1"]={kind="qrf",site=3},["2"]={kind="cap",site=2}}
enemyAir.requestStarted={["1"]=90,["2"]=95}
assert(enemyAir.coverage()==1 and enemyAir.coverage(nil,true)==0)
local queue=enemyAir.paidQueue({"1","2"},100)
assert(queue[1].id=="2" and queue[1].score==100)
enemyAir.pendingSpawn["3"]={base=3,capSite=3}
assert(enemyAir.coverage(nil,true)==1)
queue=enemyAir.paidQueue({"1","2"},100)
assert(queue[1].id=="1")
enemyAir.pendingSpawn={}
-- Exercise the actual poll: when CAP is unpaid, the last slot is reserved.
enemyAir.reportPresence=function()end
enemyAir.observeSpawn=function()return false end
enemyAir.observe=function()return false end
enemyAir.reconScan=function()end
enemyAir.retaskQrf=function()return false end
enemyAir.quarantineCount=function()return 2,2 end
enemyAir.combatLimit=function()return 3 end
enemyAir.pickQrf=function()return {site=3,at=100}end
enemyAir.tryRecon=function()return false end
enemyAir.planRequest=function()return nil end
local launched
enemyAir.launch=function(r)launched=r.id;return true end
enemyAir.grants["2"]=nil
assert(not enemyAir.poll({},100,true) and not launched)
assert(enemyAir.objectiveNotes.queue[2].status=="reserved-baseline")
enemyAir.grants["2"]={nonce="c"}
assert(enemyAir.poll({},115,true) and launched=="2")
assert(enemyAir.objectiveNotes.queue[1].status=="selected")
-- If the only queued fighter was for QRF, reuse that paid request for CAP.
enemyAir.assignments["2"]=nil;enemyAir.requests["2"]=nil;enemyAir.grants["2"]=nil
launched=nil
assert(enemyAir.poll({},130,true) and launched=="1")
assert(enemyAir.assignments["1"].kind=="cap")
print("Game aircraft queue priorities, native coverage, reserve and regional selection passed")

-- Ready grant breaks an equal-priority tie, not the purchase serial.
enemyAir.assignments["2"]={kind="cap",site=2}
enemyAir.requests["2"]="c";enemyAir.grants["1"]=nil;enemyAir.grants["2"]={nonce="c"}
assert(enemyAir.paidQueue({"1","2"},140)[1].id=="2")
-- Grounded and returning records still consume native capacity, not patrol coverage.
enemyAir.flights["3"]={base=3,onGroundAfterFlight=true}
assert(enemyAir.coverage(nil,true)==0)
enemyAir.flights["3"]={base=3,returning=true}
assert(enemyAir.coverage(nil,true)==0)
enemyAir.flights["3"]={base=3}
assert(enemyAir.coverage(nil,true)==1)
-- A stale response must be reclassified BEFORE priority sorting.
enemyAir.assignments["1"]={kind="qrf",site=3};enemyAir.grants["1"]={nonce="q"}
enemyAir.pickQrf=function()return nil end
enemyAir.quarantineCount=function()return 0,2 end
enemyAir.requestStarted["1"]=150;enemyAir.requestStarted["2"]=140
assert(enemyAir.poll({},150,true) and launched=="2")
assert(enemyAir.objectiveNotes.queue[2].kind=="cap")
-- Independent game survey gets a turn after a paid dispatch.
local surveys=0
enemyAir.quarantineCount=function()return 0,0 end
enemyAir.tryRecon=function()surveys=surveys+1;return true end
assert(enemyAir.poll({},165,true) and surveys==1)
print("Ready ties, stale assignment re-ranking, landed coverage and survey fairness passed")
