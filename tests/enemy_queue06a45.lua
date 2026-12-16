-- Red aircraft are grouped when compatible paid airframes share a base and mission.
enemyAir={manifest={},requests={},assignments={},requestStarted={},requestSerial=0,grants={},flights={},pendingSpawn={},
    states={},memberSize=function(r)return r.memberCount or 1 end}
territoryCapture={byId={}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn(s)error(s)end
checkpointRequested=false
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=f:read("*a");f:close()
local planning=assert(code:match("(function enemyAir.coverage.-)function enemyAir.releaseRequest"))
assert(load(planning))()
local limit=assert(code:match("(function enemyAir.combatLimit.-)function enemyAir.recordQrf"))
assert(load(limit))()
enemyAir.modelRole=function()return "fighter" end
enemyAir.readyAircraft=function(r)return r~=nil end
for i=1,6 do
    local id=tostring(i)
    enemyAir.manifest[id]={id=id,base=4,model="MiG-21Bis",status="a"}
end
enemyAir.requests["1"]="lead"
enemyAir.assignments["1"]={kind="cap",site=4}
local size=enemyAir.queueFormation(enemyAir.manifest["1"],enemyAir.assignments["1"],100)
assert(size==4,"formation should queue four compatible aircraft")
assert(enemyAir.coverage()==4,"coverage must count every aircraft in a formation request")
for i=1,4 do
    local id=tostring(i)
    assert(enemyAir.requests[id],"formation request missing for member "..id)
    assert(enemyAir.assignments[id].kind=="cap" and enemyAir.assignments[id].site==4)
end
assert(not enemyAir.requests["5"] and not enemyAir.requests["6"],"formation exceeded four aircraft")
assert(enemyAir.combatLimit(100)==math.huge,"AI has an artificial combat-sortie ceiling")
print("Red formations, per-aircraft coverage and uncapped sortie ceiling passed")
