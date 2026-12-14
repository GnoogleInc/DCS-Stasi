-- Execute the actual marker handler in isolation with simulator stubs.
local f=assert(io.open("rebuild/lua/ground_construction.lua","r"))
local source=f:read("*a");f:close()
local a=assert(source:find("function ground.markerBlue(e)",1,true))
local b=assert(source:find("-- Authenticated typed host request.",a,true))
local messages,removed={},{}
ground={seen={},queue={},draftMarks={},build={m113="m113"},limit=300,say=function(s)messages[#messages+1]=s end}
E={S_EVENT_MARK_ADDED=25,S_EVENT_MARK_CHANGE=26}
BLUE=2;ready=true;terminal=false
coalition={side={RED=1},getGroups=function()return {} end}
world={addEventHandler=function(h)handler=h end}
function point(p)return p and p.x and p.z end
function warn(s)error(s)end
trigger={action={removeMark=function(id)removed[#removed+1]=id end}}
assert((loadstring or load)(source:sub(a,b-1)))()
local function mark(idx,text,side,author)
    handler:onEvent({id=25,idx=idx,text=text,coalition=side,initiator=author,pos={x=0,z=0}})
end
mark(1,"deploy m113",-1)
assert(#ground.queue==0 and messages[#messages]:find("Blue coalition"))
mark(2,"deploy m113",2)
assert(#ground.queue==1 and messages[#messages]:find("Queued"))
mark(2,"deploy m113",2)
assert(#ground.queue==1)
mark(3,"deploy m113",-1,{getCoalition=function()return 2 end})
assert(#ground.queue==2)
mark(4,"deploy m113",1)
assert(#ground.queue==2)
mark(5,"deploy bad",2)
assert(messages[#messages]:find("unavailable recipe"))
ready=false
mark(6,"deploy m113",2)
assert(#ground.queue==2 and messages[#messages]:find("not ready"))
assert(#removed==4 and removed[1]==2 and removed[2]==3 and removed[3]==5 and removed[4]==6)
print("marker checks passed")

-- Dispatch against a stubbed game world, using the live queue and route builder.
local start=assert(source:find("function ground.captureOrder",1,true))
local stop=assert(source:find("-- Only coalition markers",start,true))
assert((loadstring or load)(source:sub(start,stop-1)))()
ground.guides={};ground.drafts={};ground.records={};ground.hq=131
ground.packages={m113={"m113"}}
ground.recipes={m113={native="M-113",points=120,parent="m113"}}
ground.queue={};ready=true
ground.observe=function()end
ground.finishRecovery=function()end
ground.addFarpSupport=function()end
ground.available=function()return 120-120*#ground.records end
ground.planPositions=function(b,q,site)
    return {{id=1,site=site,recipe="m113",alive=true,x=q.x,z=q.z}}
end
ground.spawn=function(_,rows)rows[1].spawned=true;return true end
ground.name=function(id)return "Test "..id end
local hq={getPoint=function()return {x=5000,z=0}end}
local site={name="Example",owner="red",id=1,x=0,z=0}
territoryCapture={byId={site}}
garrison={inside=function(s,p)return p.x==0 end}
function distance(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end
function finite(n)return type(n)=="number" end
land={getHeight=function()return 0 end,getSurfaceType=function()return 1 end,
    getClosestPointOnRoads=function(_,x,z)return x,z+40 end}
local routes,player={},nil
local group={getSize=function()return 1 end,getName=function()return "Test 1" end,
    getController=function()return {setTask=function(_,t)routes[#routes+1]=t.params.route.points end}end}
Unit={getByName=function()return {isExist=function()return true end,getLife=function()return 1 end,
    getCoalition=function()return BLUE end,getTypeName=function()return "M-113" end,
    getPlayerName=function()return player end,getGroup=function()return group end,getPoint=hq.getPoint}end}
mark(7,"capture",1);mark(8,"capture notes",2)
assert(not ground.seen[7] and not ground.seen[8] and #ground.queue==0)
mark(9,"capture",2);mark(9,"capture",2)
assert(#ground.queue==1 and removed[#removed]==9)
world.getMarkPanels=function()return {{idx=9},{idx=8}} end
local count=#removed
assert(not ground.poll(hq,1,false) and #ground.queue==1)
assert(#removed==count+1 and removed[#removed]==9)
assert(ground.poll(hq,2,true) and checkpointRequested and #ground.records==1)
assert(#routes==1 and #routes[1]==4 and routes[1][4].x==0 and site.owner=="red")
mark(10,"capture",2);assert(not ground.poll(hq,3,true) and #ground.records==1)
mark(11,"Capture 1",2);assert(ground.poll(hq,4,true) and #routes==2 and #ground.records==1)
player="pilot";mark(12,"capture 1",2);ground.poll(hq,5,true);assert(#routes==2)
player=nil;site.owner="blue";mark(13,"capture 1",2);ground.poll(hq,6,true);assert(#routes==2)
ground.drafts[1]={marks={100,101}}
ground.closeDraft(1)
assert(removed[#removed-1]==100 and removed[#removed]==101)
print("capture and cleanup checks passed")
