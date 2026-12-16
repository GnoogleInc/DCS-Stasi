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

-- Current visible/ranged observations have undefined historical fields.
local reads=0
red.getPoint=function()reads=reads+1;return {x=234,z=567} end
c.isTargetDetected=function() return true,true,0,true,true,nil end
sensed=intel.detect(observer,1)
assert(#sensed==1 and sensed[1].position.x==234 and sensed[1].position.z==567)
assert(sensed[1].lastTime==nil and reads==1)
intel.note(2,sensed[1],100,"Drone")
assert(intel.contacts[2][1].at==100 and intel.contacts[2][1].located)
-- A simultaneous poorer report must not replace the located contact.
c.isTargetDetected=function()return true,true,0,true,false,{x=999,z=999}end
local poorer=intel.detect(observer,1)
assert(#poorer==1 and not poorer[1].position and reads==1)
intel.note(2,poorer[1],100,"Other sensor")
assert(intel.contacts[2][1].located and intel.contacts[2][1].observer=="Drone")
-- Hidden contacts can use the reported historical position, never getPoint.
c.isTargetDetected=function()return true,false,99,true,true,{x=123,z=456}end
sensed=intel.detect(observer,1)
assert(sensed[1].position.x==123 and reads==1)
-- Invalid/unavailable current positions remain unlocated without dropping the contact.
red.getPoint=function()error("native unit unavailable")end
c.isTargetDetected=function()return true,true,0,true,true,nil end
sensed=intel.detect(observer,1)
assert(#sensed==1 and not sensed[1].position)
print("Visible ranged drone contacts, undefined history, simultaneous report and fog-of-war checks passed")

-- End-to-end mock of a registered recon drone passing a fresh ground
-- observation into the same site ledger the campaign scheduler consumes.
red.getPoint=function()return {x=234,z=567}end
red.getDesc=function()return {category=2,attributes={}}end
red.getGroup=function()return {isExist=function()return true end,getName=function()return "game-group"end,getID=function()return 99 end}end
c.isTargetDetected=function()return true,true,0,true,true,nil end
observer.inAir=function()return true end
observer.getName=function()return "Drone"end
observer.getPoint=function()return {x=0,z=0}end
-- Reverse the observed side for a Red drone.
c.getDetectedTargets=function()return {{object=blue,visible=true,distance=true,type=true}}end
blue.getPoint=red.getPoint;blue.getDesc=red.getDesc;blue.getGroup=red.getGroup
Unit={Category={AIRPLANE=0,HELICOPTER=1,GROUND_UNIT=2}}
territoryCapture={byId={[1]={id=1,x=234,z=567,owner="blue"}}}
started=0;campaignOffset=0
function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e9 end
enemyAir={flights={['42']={}},states={['42']='r'},unit=function()return observer end}
dofile('rebuild/lua/enemy_recon.lua')
enemyAir.reconScan(120)
assert(enemyAir.intel[1].ground==1 and enemyAir.intel[1].airframe=='42')
assert(enemyAir.reconWire()=='1:42:120:0:1:0' and checkpointRequested)
print('Drone-to-campaign site observation passed')
