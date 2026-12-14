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
