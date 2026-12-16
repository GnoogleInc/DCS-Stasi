Fleet={}
function log()end
function warn(s)error(s)end
local handler
world={event={S_EVENT_HIT=2,S_EVENT_SHOT=1},addEventHandler=function(h)handler=h end}
coalition={side={BLUE=2,RED=1}}
Object={Category={UNIT=1}}
timer={getTime=function()return 10 end}
local function object(id,side)
 return {getID=function()return id end,getCoalition=function()return side end,getCategory=function()return 1 end,isExist=function()return true end}
end
local red,blue=object(1,1),object(2,2)
local c={getDetectedTargets=function()return {{object=red,visible=false,distance=false,type=false},{object=blue,visible=true,distance=true,type=true}} end}
local observer={getController=function()return c end}
dofile("rebuild/lua/intelligence_manager.lua")
local intel=Fleet.intel
local rows=intel.detect(observer,1)
assert(#rows==1 and rows[1].object==red)
intel.note(2,rows[1],10)
local total,located,identified=intel.summary(2,10)
assert(total==1 and located==0 and identified==0)
assert(intel.summary(1,10)==0)
handler:onEvent({id=2,initiator=red,target=blue})
assert(intel.incoming[2].hits==1 and not intel.incoming[1])
assert(intel.summary(2,71)==0)
print("intelligence isolation checks passed")


-- Radar-range contact without visual contact must use controller location.
c.getDetectedTargets=function()return {{object=red,visible=false,distance=true,type=true}} end
c.isTargetDetected=function()return true,false,72,true,true,{x=123,z=456} end
red.getTypeName=function()return "Mock radar contact" end
red.getPoint=function()error("ground truth must not be read")end
local sensed=intel.detect(observer,1)
assert(#sensed==1 and sensed[1].position.x==123 and not sensed[1].visible)
intel.note(2,sensed[1],73,"Red observer")
local n,l,i=intel.summary(2,73)
assert(n==1 and l==1 and i==1)
c.isTargetDetected=function()return false,false,72,true,true,{x=123,z=456} end
assert(#intel.detect(observer,1)==0)
c.isTargetDetected=function() return true,false,74,false,false,{x=999,z=999} end
sensed=intel.detect(observer,1)
assert(#sensed==1 and not sensed[1].position and not sensed[1].label)
print("radar-only, stale detection and unknown range checks passed")
