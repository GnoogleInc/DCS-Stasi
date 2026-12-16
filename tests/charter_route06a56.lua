ground={captureJobs={}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function finite(x)return type(x)=="number" and x==x end
land={getHeight=function(p)return p.x>5000 and 900 or 100 end}
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=2}}}}}
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local source=f:read("*a");f:close()
assert(load(assert(source:match("(function ground.charterRoute.-)function ground.captureCharter"))))()
local a={x=0,z=0,y=400};local b={x=50000,z=50000,y=0}
local route,nodes=ground.charterRoute(a,b)
assert(#route==5 and #nodes==#route and route[1].alt==1200)
local task=route[#route].task.params.tasks[2]
assert(task.id=="Land" and task.params.point.x==b.x and task.params.point.y==b.z)
local edited,points=ground.charterRoute(a,b,{{x=1000,z=1000}})
assert(#edited==3 and points[2].x==1000 and points[2].z==1000)
local mission,result
local u={getID=function()return 1 end,inAir=function()return true end,getPoint=function()return a end}
local g={getID=function()return 2 end,getController=function()return {setTask=function(_,m)mission=m end}end}
Fleet={aircraft={lookup=function()return u,nil,nil,g end}}
function debugAck(_,r)result=r end
ground.captureJobs[7]={request="test",air=true,confirmed=true,revision=1,nextPoint=2,unitId=1,groupId=2,dest=b}
local q={routeSite=7,job="test",revision=1,nextPoint=2,waypoints={{x=1000,z=1000}}}
assert(ground.editCharterRoute(q) and result=="applied" and ground.captureJobs[7].revision==2)
assert(mission.params.route.points[1].alt==400 and mission.params.route.points[3].task.params.tasks[2].id=="Land")
assert(not ground.editCharterRoute(q) and result=="rejected")
print("Game route generation and native edit fixture passed")
