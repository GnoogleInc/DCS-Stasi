-- Native game task construction and independent service assignment.
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local src=f:read("*a");f:close()
enemyAir={profiles={},requests={},flights={},pendingSpawn={},serial=0}
local base={getID=function()return 1 end,getPoint=function()return {x=0,y=0,z=0} end}
function spec()return {mode="large",desc={fuelMassMax=10000}} end
enemyAir.home=function()return base end
enemyAir.samHoldActive=function()return false end
enemyAir.routeUrgency=function()return "routine" end
enemyAir.planWaypoints=function(_,role)
    assert(role=="awacs")
    return {role=role,altitude=5000,speed=165,station=165}
end
enemyAir.patrolTasks=function()return {},{},{} end
enemyAir.departure=function()return {x=0,y=0,z=0,id=1,heading=0},{speed=0},"parking" end
enemyAir.sortieRoute=function(_,_,_,_,_,start,work,finish)return {start,work,finish} end
Group={Category={AIRPLANE=1},getByName=function()end}
Unit={getByName=function()end}
AI={Option={Air={id={ROE=0},val={ROE={WEAPON_HOLD=1}}}}}
debugSession="0123456789"
local record,data
enemyAir.beginSpawn=function(_,r,d)record,data=r,d;return true end
assert(load(assert(src:match("(function enemyAir.launch.-)%-%- Combine verified host memory"))))()
local aircraft={id="1",base=1,model="A-50"}
assert(enemyAir.launch(aircraft,100))
assert(data.task=="AWACS" and record.awacs and record.recon and not record.capSite)
assert(data.route.points[1].params.tasks[2].id=="AWACS")
assert(data.route.points[2].params.tasks[2].id=="AWACS")
assert(data.route.points[2].params.tasks[3].id=="ControlledTask")
assert(not next(data.units[1].payload.pylons))
assert(not enemyAir.launch(aircraft,100,{nonce="1"}))
assert(load(assert(src:match("(function enemyAir.tryRecon.-)function enemyAir.poll"))))()
enemyAir.pickAircraft=function(role,_,_,bases)
    assert(role=="awacs")
    if not bases[1] then return aircraft end
end
enemyAir.chooseReconObjective=function()return false end
enemyAir.reuseSurvey=function()return false end
assert(enemyAir.tryRecon(100))
enemyAir.flights["1"]={awacs=true,base=1}
assert(not enemyAir.tryRecon(110))
enemyAir.flights["1"].returning=true
assert(enemyAir.tryRecon(120))
print("Native AWACS game task, unarmed payload and per-base independent dispatch passed")
