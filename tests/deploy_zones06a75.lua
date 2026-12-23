-- Test the native marker polygon and quantity planner with mock game terrain.
ground={hq=131,records={},limit=300,recipes={game={native="test",points=10,airDefence=true}}}
function ground.buildLimit()return ground.limit end
local site={id=131,x=1000,z=0,radius=3000,owner="blue"}
territoryMap={sites={site}};territoryCapture={byId={[131]=site}}
garrison={inside=function(s,p)return (s.x-p.x)^2+(s.z-p.z)^2<s.radius^2 end}
E={S_EVENT_MARK_ADDED=1,S_EVENT_MARK_CHANGE=2,S_EVENT_MARK_REMOVED=3}
local draws,removed={},{}
world={addEventHandler=function(h) world.handler=h end};trigger={action={lineToAll=function(_,id) assert(not draws[id]);draws[id]=true end,removeMark=function(id) removed[id]=true end}}
BLUE=2;ready=true;debugSession="test";terminal=false
function ground.markerBlue(e)return e.coalition==BLUE end
function ground.say()end
function point(p)return p and type(p.x)=="number" and type(p.z)=="number" end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function footprint()return 10 end
function ground.siteAvailable()return 1000 end
function ground.sitePosition(_,p,_,_,s) return s==131 and p.x>2150 end
Unit={Category={GROUND_UNIT=2},getDescByName=function()return {category=2}end}
local report,ack,order
local reports,webMarks={},{}
timer={getTime=function()return 3 end}
trigger.action.markToCoalition=function(id,text,p)webMarks[id]={text=text,p=p} end
function log(s)report=s;reports[#reports+1]=s end
function debugAck(_,r)ack=r end
function ground.manualDeploy(_,q)order=q;return true end
dofile("rebuild/lua/deploy_zones.lua")
local function marker(idx,text,x,z,event,side)
 world.handler:onEvent({id=event or 1,idx=idx,text=text,pos={x=x,z=z},coalition=side or BLUE})
end
marker(11,"zone marker 1",2100,0)
marker(12,"zone marker 2",2500,0)
assert(not ground.zonePolygon(ground.deployZones.marks,1))
marker(13,"zone marker 3",2500,400)
marker(14,"zone marker 4",2100,400)
local v=assert(ground.zonePolygon(ground.deployZones.marks,1))
assert(ground.zoneSource(v)==131 and ground.zoneInside(v,{x=2300,z=200}))
local version=ground.deployZones.revisions[1]
marker(21,"zone 2 marker 1",100,100)
assert(ground.deployZones.revisions[1]==version)
ground.publishZones(1);assert(table.concat(reports,"\n"):find("1 131 "..version.." ",1,true))
assert(ground.zoneDeploy({}, {zone=1,zoneRevision=version,zoneSite=131,zoneItems={"game","game","game"},request="test"}))
assert(order.actualSite==131 and order.deployZone==1 and #order.items==3)
for i,p in ipairs(order.items) do
 assert(ground.zoneInside(v,p) and p.x>2150)
 for j=1,i-1 do assert(distance(p,order.items[j])>=24^2) end
end
marker(13,"zone marker 3",2450,420,2)
ground.publishZones(2);assert(next(removed))
assert(not ground.zoneDeploy({}, {zone=1,zoneRevision=version,zoneSite=131,zoneItems={"game"},request="test"}) and ack=="rejected")
marker(13,"zone marker 3",2450,420,3)
assert(not ground.zonePolygon(ground.deployZones.marks,1))
marker(13,"zone marker 3",2450,420,1,1)
assert(not ground.zonePolygon(ground.deployZones.marks,1))
-- Reorder crossing marker numbers into a clean outside boundary.
local crossing={{zone=1,corner=1,x=0,z=0},{zone=1,corner=2,x=100,z=100},{zone=1,corner=3,x=0,z=100},{zone=1,corner=4,x=100,z=0}}
local hull=assert(ground.zonePolygon(crossing,1));assert(#hull==4 and ground.zoneInside(hull,{x=50,z=50}))
crossing[#crossing+1]={zone=1,corner=5,x=50,z=50}
assert(#ground.zonePolygon(crossing,1)==4)
assert(ground.editDeployZone(128,0,{{x=2100,z=0}}))
local revision=ground.deployZones.revisions[128]
assert(not ground.editDeployZone(128,0,{}))
assert(ground.editDeployZone(128,revision,{{x=2100,z=0},{x=2500,z=0},{x=2500,z=400}}))
assert(ground.zonePolygon(ground.deployZones.marks,128) and next(webMarks))
local current=ground.deployZones.revisions[128]
local draw=trigger.action.markToCoalition
local calls=0
trigger.action.markToCoalition=function() calls=calls+1;return calls<2 end
assert(not ground.editDeployZone(128,current,{{x=10,z=10},{x=20,z=20}}))
assert(calls==2 and ground.deployZones.revisions[128]==current)
assert(ground.zonePolygon(ground.deployZones.marks,128))
trigger.action.markToCoalition=draw
assert(ground.editDeployZone(128,current,{}))
for t=10,30,5 do ground.publishZones(t) end
assert(not next(ground.deployZones.webIds) and not next(ground.deployZones.retired))
assert(not ground.zonePolygon(ground.deployZones.marks,128))
print("Live deploy polygons, edits/deletion, stale requests and quantity placement passed")
