-- Game-only geometry and DCS controller stand-ins; no real weapon envelopes.
enemyAir={flights={},states={},reconVisits={},reviewVisits={}}
function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e9 end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn(s)error(s)end
started=0;campaignOffset=0;debugSession="test"
Unit={Category={GROUND_UNIT=2,AIRPLANE=0,HELICOPTER=1}}
coalition={side={RED=1,BLUE=2}}
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=2}}}}}
land={getHeight=function()return 0 end}
territoryCapture={byId={[1]={id=1,x=0,z=0,owner="red"}}}
dofile("rebuild/lua/enemy_waypoints.lua")
dofile("rebuild/lua/enemy_recon.lua")
local info={mode="plane",desc={speedMin=50,speedMax=300,Hmax=12000}}
function spec()return info end
local origin={x=0,y=1000,z=0}
local target={x=20000,z=0}
local obstacle={x=10000,z=0,radius=5000}
local direct,changed=enemyAir.gameDetour(origin,target,{{x=10000,z=20000,radius=5000}})
assert(#direct==2 and not changed)
local detour,changed=enemyAir.gameDetour(origin,target,{obstacle})
assert(changed and #detour>2)
for i=2,#detour do assert(enemyAir.gameSegmentClear(detour[i-1],detour[i],{obstacle},i==2)) end
assert(not enemyAir.gameDetour(origin,{x=10000,z=0},{obstacle}))
-- A simulated aircraft already in a blocked game cell may exit.
local exit=assert(enemyAir.gameDetour({x=10000,z=0},target,{obstacle}))
assert(#exit>=2)
local sam={getDesc=function()return {category=2,attributes={["SAM elements"]=true}}end,getID=function()return 7 end}
local tasks={start={id="start"},work={id="work"},finish={id="finish"}}
local plan=assert(enemyAir.planWaypoints(info,"cap","routine",origin,target,origin))
local r={id="1",model="game",base=1,capSite=1,dutyTarget=target,missionTasks=tasks,waypointPlan=plan}
assert(enemyAir.noteSamContact(r,{type=true,visible=true,object=sam},100))
assert(not r.samDirty and not enemyAir.samHoldActive(1,100))
assert(not enemyAir.noteSamContact(r,{type=false,visible=true,object=sam,position=obstacle},100))
assert(enemyAir.noteSamContact(r,{type=true,visible=true,object=sam,position=obstacle},100))
assert(r.samDirty and not enemyAir.samHoldActive(1,100))
local file=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=file:read("*a");file:close()
assert(load(assert(code:match("(function enemyAir.tryGameDiversion.-)function enemyAir.observe"))))()
local home={getPoint=function()return origin end,getID=function()return 1 end}
enemyAir.home=function()return home end
enemyAir.returnField=function()return home,1 end
local accepted,calls,last=false,0,nil
local controller={setTask=function(_,task)calls=calls+1;last=task;return accepted end}
local group={getController=function()return controller end}
local u={getFuel=function()return .9 end,getPoint=function()return origin end,getGroup=function()return group end}
-- First controller rejection: don't call it a diversion or abort.
assert(not enemyAir.checkReturn(r,u,100,true) and r.samDirty and not r.returning and calls==1)
accepted=true
assert(enemyAir.checkReturn(r,u,115,true) and r.samDiverted and not r.returning and calls==2)
assert(r.returnReason=="sam-diverted" and not enemyAir.samHoldActive(1,115))
local work=false
for _,point in ipairs(last.params.route.points) do if point.task.id=="work" then work=true;assert(point.x==target.x and point.y==target.z)end end
assert(work and last.params.route.points[#last.params.route.points].type=="Land")
-- Repeated unchanged detection does not reissue the original duty task.
assert(enemyAir.noteSamContact(r,{type=true,visible=true,object=sam,position=obstacle},120))
assert(not enemyAir.checkReturn(r,u,130,true) and calls==2)
-- A new located game obstruction makes the objective itself inaccessible.
assert(enemyAir.noteSamContact(r,{type=true,visible=true,object=sam,position=target},140))
assert(enemyAir.checkReturn(r,u,145,true) and r.returning and r.earlyReturn and calls==3)
assert(r.returnReason=="sam-avoidance" and enemyAir.samHoldActive(1,145))
print("Game diversion, original task, unknown contact, no repeated retask, blocked objective return passed")
