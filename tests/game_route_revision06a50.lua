-- Abstract map obstacles, no real world envelopes.
enemyAir={flights={},states={},reconVisits={},reviewVisits={}}
function finite(v)return type(v)=="number" and v==v and math.abs(v)<1e9 end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
function warn(s)error(s)end
started=0;campaignOffset=0;debugSession="test"
Unit={Category={GROUND_UNIT=2,AIRPLANE=0,HELICOPTER=1}}
coalition={side={RED=1,BLUE=2}}
dofile("rebuild/lua/enemy_waypoints.lua")
dofile("rebuild/lua/enemy_recon.lua")
local path={{x=0,y=0},{x=20000,y=0}}
local a={gameRoute=path}
local b={gameRoute={{x=0,y=20000},{x=20000,y=20000}}}
local c={gameRoute=path,gameZonePermissions={[7]=true}}
local d={gameRoute=path,reconReview="explicit-review",dutyTarget={x=10000,z=0}}
enemyAir.gameZoneRecord(7,{x=10000,z=0},100)
for _,r in ipairs({a,b,c,d}) do enemyAir.refreshGameZones(r,100) end
assert(a.samDirty and not b.samDirty and not c.samDirty and not d.samDirty)
local revision=enemyAir.gameZoneRevision
enemyAir.gameZoneRecord(7,{x=10000,z=0},110)
assert(enemyAir.gameZoneRevision==revision)
a.gameRoute={{x=0,y=0},{x=0,y=10000},{x=20000,y=10000},{x=20000,y=0}}
enemyAir.refreshGameZones(a,131)
assert(not a.samDirty)
enemyAir.gameZoneRecord(8,{x=10000,z=40000},140)
enemyAir.refreshGameZones(a,140)
assert(not a.samDirty)
enemyAir.gameZonePrune(450)
assert(next(enemyAir.gameZones)==nil)
enemyAir.refreshGameZones(a,450)
assert(not a.samDirty)
local native={getDesc=function()return {category=2,attributes={SAM=true}} end,getID=function()return 9 end}
assert(enemyAir.noteSamContact(nil,{type=true,visible=true,object=native,position={x=10000,z=0}},460))
assert(enemyAir.gameZones[9])
print("Shared abstract route revisions, permissions, expiry and no redundant retask passed")
