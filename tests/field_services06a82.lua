-- Use the host's actual transport codec, with deterministic native stand-ins.
local file=assert(io.open(arg and arg[1] or "/tmp/stasi-runtime.lua","rb"))
local src=file:read("*a");file:close()
local now,handler,sample=10
timer={getTime=function()return now end,scheduleFunction=function(fn)sample=fn end}
world={addEventHandler=function(h)handler=h end}
ready=true;E={S_EVENT_EJECTION=1,S_EVENT_SHOT=2,S_EVENT_HIT=3}
campaignOffset=0;started=0;BLUE=2;debugSession="abcdef"
trigger={action={outTextForCoalition=function()end,markToCoalition=function()end,removeMark=function()end}}
land={getHeight=function()return 0 end}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function point(p)return p and p.x and p.z end
function log()end
function warn(s)error(s)end
local hq={id=131,owner="blue",kind="airbase",x=0,z=0,name="Rayak"}
territoryMap={sites={hq}};territoryCapture={byId={[131]=hq}}
garrison={inside=function(s,p)return distance(s,p)<100 end,
    airfield=function()return {{position=hq,course=0,width=50,length=2000}},{} end,
    position=function()return hq end,sceneCountry=function()return 2 end}
function clear()return true end
local store={isExist=function()return true end}
StaticObject={getByName=function()return store end}
coalition={addStaticObject=function()return store end}
Fleet={aircraft={}}
ground={hq=131,recipes={farp={staticFarp=true}},records={{id=1,recipe="farp",alive=true,x=3000,z=0}},
    cost=function()return 0 end,localSpent=function()return 0 end,available=function()return 1000 end}
function ground.liveFarp(i)return ground.records[i] end
-- Export the transport local for the independent field services module.
local a=assert(src:find("local transport={records=",1,true))
local b=assert(src:find("function transport.message",a,true))
assert((loadstring or load)(src:sub(a,b-1).."\n_G.transport=transport"))()
dofile("rebuild/lua/field_services.lua")
local S=Fleet.services
S.state.sead[131]=600
local _,checkpoint=S.split("none~"..S.snapshot())
assert(checkpoint.sead[131]==600)
S.indexFields()
assert(S.runwayAt({x=998,z=24})==hq and not S.runwayAt({x=0,z=26}))
Weapon={Category={BOMB=3}}
local bomb={getDesc=function()return {category=3} end,isExist=function()return true end,getPoint=function()return {x=5,z=5,y=10}end}
handler:onEvent({id=2,weapon=bomb});sample(nil,now)
bomb.isExist=function()return false end;sample(nil,now+0.05)
S.damage(hq,"r");assert(S.state.blue==20000 and S.closed(131,"r"))
S.depots({one={point=hq}},now,true)
local original=store
store=nil;S.depots({},now,true)
store=original;S.depots({},now+2,true);assert(not S.closed(131,"w"))
store=nil;S.depots({},now+4,true);S.depots({},now+14,true)
assert(S.state.blue==30000 and S.closed(131,"w"))
S.redLoss();S.redLoss();S.redLoss()
assert(S.resting("strike") and not S.resting("fighter"))
now=1211;S.tick({},false)
assert(not S.resting("strike") and not next(S.state.repairs))
local pos={x=1500,y=5,z=0}
local u={getPoint=function()return pos end,getLife=function()return 1 end,getID=function()return 2 end}
function key()return "pilot#2" end
active={["pilot#2"]={state="occupied"}}
function spec()return {mode="helicopter"} end
Unit={getByName=function()return u end,getDescByName=function()return {} end}
function transport.stationary()return true end
handler:onEvent({id=1,initiator=u});handler:onEvent({id=1,initiator=u})
assert(S.state.serial==1)
local roster={["pilot#2"]={point=pos,kind="UH-1H",airborne=true}}
S.rescue(roster,now);S.rescue(roster,now+14);assert(not S.state.pilots[1].carrier)
S.rescue(roster,now+15);assert(S.state.pilots[1].carrier)
local _,saved=S.split("none~"..S.snapshot())
assert(not saved.pilots[1].carrier)
pos.x=0;roster["pilot#2"].airborne=false;S.rescue(roster,now+16);S.rescue(roster,now+17)
assert(S.state.saved==1)
country={id={CJTF_BLUE=2}};Group={Category={HELICOPTER=1}}
function base()return u end
function ground.remoteFarpPosition()return true end
function ground.charterRoute()return {{alt=300}} end
function Fleet.aircraft.spawn()return true,{} end
local group={getID=function()return 3 end,getUnits=function()return {u}end,destroy=function()end}
function Fleet.aircraft.lookup()return u,nil,false,group end
assert(S.setAuto(1,true));assert(S.freight(now))
local _,restore=S.split("none~"..S.snapshot())
local rows=transport.parse("1:250:l:0|2:250:l:0",ground.records,1000)
assert(S.restoreFlight(restore,rows,ground.records))
assert(rows[1].state=="l" and rows[2].state=="x")
transport.records=rows;S.state=restore
assert(S.freight(now+2));assert(#rows==2)
pos.x=3000;assert(S.freight(now+8));assert(transport.stock(1)==250 and not S.state.flight)
assert(not S.freight(now+9));assert(S.freight(now+601))
function Fleet.aircraft.lookup()return nil end
S.freight(now+607);S.freight(now+638)
assert(rows[3].state=="x" and transport.stock(1)==250 and not S.state.flight)
print("Runway impact, warehouse loss, regroup, rescue, restored delivery and cargo loss passed")
