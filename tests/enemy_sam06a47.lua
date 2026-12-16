-- Fictional DCS game sensor and native return task simulator stand-ins.
enemyAir={flights={},states={},reconVisits={},reviewVisits={},manifest={}}
function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e9 end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn(s)error(s)end
started=0;campaignOffset=0
territoryCapture={byId={[1]={id=1,x=0,z=0,owner="red"},[2]={id=2,x=10000,z=0,owner="red"}}}
Unit={Category={GROUND_UNIT=2,AIRPLANE=0,HELICOPTER=1}}
coalition={side={RED=1,BLUE=2}}
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=2}}}}}
local sam={getDesc=function()return {category=2,attributes={["SAM elements"]=true}} end}
local ordinary={getDesc=function()return {category=2,attributes={}} end}
local aaa={getDesc=function()return {category=2,attributes={["Air Defence"]=true,AAA=true}}end}
dofile("rebuild/lua/enemy_recon.lua")
local r={id="1",model="game",capSite=1,base=1,nextReturnCheck=110}
assert(not enemyAir.noteSamContact(r,{type=false,visible=true,object=sam},100))
assert(not enemyAir.noteSamContact(r,{type=true,visible=false,lastTime=1,object=sam},100))
assert(not enemyAir.noteSamContact(r,{type=true,visible=true,object=ordinary},100))
assert(not enemyAir.noteSamContact(r,{type=true,visible=true,object=aaa},100))
-- An identified currently visible game SAM can be remembered even when
-- its location is unavailable. The newer diversion-first rule leaves the
-- aircraft on its existing job until the game has a located report.
assert(enemyAir.noteSamContact(r,{type=true,visible=true,object=sam},100))
assert(r.samSeenAt==100 and not r.samDirty and not enemyAir.samHoldActive(1,100))
local u={getPoint=function()return {x=5000,y=1000,z=0}end}
-- Truck or helicopter game sensor data uses the same observation gate.
local delivery={id="2",delivery=2,base=1}
enemyAir.flights["2"]=delivery;enemyAir.states["2"]="t"
u.inAir=function()return true end;u.getName=function()return "game transport"end
enemyAir.unit=function()return u end
Fleet={intel={detect=function()return {{type=true,visible=true,object=sam}}end,note=function()end}}
enemyAir.reconScan(200)
assert(delivery.samSeenAt==200 and not enemyAir.samHoldActive(2,200))
print("Native SAM detection, stale/unknown rejection, unknown-location and transport sensor passed")
