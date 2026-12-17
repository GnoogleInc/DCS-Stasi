-- Native simulator stand-ins: verify one paid team, route points and ownership hold.
local groups={}
function finite(x)return type(x)=="number" and x==x and math.abs(x)<math.huge end
function point(p)return p and finite(p.x) and finite(p.z) end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn()end
debugSession="abcd1234";started=0;campaignOffset=0;BLUE=2
Fleet={}
Group={Category={GROUND=2},getByName=function(n)return groups[n]end}
Unit={Category={GROUND_UNIT=2},getByName=function()end,getDescByName=function()return {category=2}end}
country={id={CJTF_RED=1}}
local spawnData
coalition={side={RED=1},addGroup=function(_,_,data)
    spawnData=data
    local units={}
    for i,row in ipairs(data.units) do
        units[i]={getName=function()return row.name end,getTypeName=function()return row.type end,getID=function()return i end,
            isExist=function()return true end,getLife=function()return 1 end,getCoalition=function()return 1 end,
            inAir=function()return false end,getPoint=function()return {x=row.x,z=row.y}end}
    end
    local g={isExist=function()return true end,getUnits=function()return units end}
    groups[data.name]=g;return g
end}
dofile('rebuild/lua/ground_manager.lua')
local origin={id=1,owner="red",kind="outpost",x=0,z=0}
local target={id=2,owner="blue",openingOwner="red",kind="outpost",x=5000,z=0}
territoryCapture={byId={[1]=origin,[2]=target},holdSeconds=20,ground=function()return {}end,
    transfer=function(site,new)site.owner=new;return true end}
garrison={sites={[2]={site=target}},neutral={},airfield=function()return {},{} end,
    position=function(r,i)return {x=r.site.x+i,z=r.site.z,y=0}end,
    inside=function(s,p)return distance(s,p)<250^2 end}
enemyAir={synced=true,flights={},pendingSpawn={},intel={},manifest={},states={},assignments={},requests={}}
dofile('rebuild/lua/enemy_counter.lua')
enemyAir.hasDefence=function()return false end
enemyAir.counterRequests["900"]={site=2,status="p"}
assert(enemyAir.counterGround("900",1000))
assert(#spawnData.route.points==2 and spawnData.route.points[2].x==5060)
assert(#spawnData.units==2 and spawnData.units[1].type=="BTR-80")
assert(spawnData.units[1].x<100 and enemyAir.counterSpent["900"])
assert(not enemyAir.counterGround("900",1001))
assert(not enemyAir.counterCapturePoll({true},1010,true))
assert(target.owner=="blue" and enemyAir.counterGroups["900"].phase=="ground-moving")
-- Mimic native arrival. No ownership receipt is earned until the hold completes.
for _,u in ipairs(spawnData.units) do u.x=target.x;u.y=target.z end
assert(not enemyAir.counterCapturePoll({true},1020,true))
assert(enemyAir.counterGroups["900"].phase=="ground-holding")
for now=1025,1035,5 do assert(not enemyAir.counterCapturePoll({true},now,true)) end
assert(enemyAir.counterCapturePoll({true},1040,true))
assert(target.owner=="red" and enemyAir.counterResults["900"]=="w")
-- Outside the short infantry radius, expansion must defer to normal air delivery.
target.owner="neutral"
enemyAir.counterRequests["1800"]={site=2,status="p",expansion=true}
assert(not enemyAir.counterGround("1800",1900) and not enemyAir.counterSpent["1800"])
origin.x=4000
-- A held helicopter must not block a separate eligible paid ground operation.
enemyAir.counterGroups["900"]=nil
enemyAir.startupPublished=true;enemyAir.upgrades={};enemyAir.upgradeApplied={}
enemyAir.quarantineCount=function()return 0,0,1 end
dofile("rebuild/lua/enemy_objectives.lua")
dofile("rebuild/lua/enemy_delivery.lua")
-- The same operation cannot dispatch ground units while its air transport
-- is registering. A different held transport does not block ground work.
enemyAir.pendingSpawn["55"]={delivery=2,counterId="1800"}
assert(not enemyAir.deliveryPoll({true},1900,true) and not enemyAir.counterSpent["1800"])
enemyAir.pendingSpawn["55"]=nil
enemyAir.nextDelivery=0
assert(enemyAir.deliveryPoll({true},1900,true))
assert(enemyAir.objectiveNotes.logistics[1].reason=="paid-ground-movement")
assert(#spawnData.units==4 and spawnData.units[1].type=="Infantry AK")
assert(spawnData.route.points[1].speed==2 and enemyAir.counterSpent["1800"])
-- A transport reaching its landing point is not by itself a verified delivery.
enemyAir.counterRequests["2700"]={site=2,status="p"}
local transport={counterId="2700",dest={x=target.x,z=target.z},dutyTracked=true}
assert(enemyAir.counterLand(transport,2800) and transport.delivered and not transport.dutyVerified)
assert(not enemyAir.counterCapturePoll({true},2810,true))
assert(transport.dutyVerified)
local nativeSpawn=Fleet.ground.spawn
Fleet.ground.spawn=function()return false,nil end
enemyAir.counterRequests["3600"]={site=2,status="p"}
local ambiguous={counterId="3600",dest={x=target.x,z=target.z},dutyTracked=true}
assert(enemyAir.counterLand(ambiguous,3700) and ambiguous.delivered and not ambiguous.dutyVerified)
Fleet.ground.spawn=nativeSpawn
print("Paid ground route, duplicate prevention and verified capture hold passed")
