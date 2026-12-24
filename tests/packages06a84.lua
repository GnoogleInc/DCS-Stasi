-- Exercise host-generated code with native simulator stand-ins.
local file=assert(io.open(arg and arg[1] or "/tmp/stasi-runtime.lua","rb"))
local src=file:read("*a");file:close()
local function section(a,b)
    local i=assert(src:find(a,1,true))
    local j=assert(src:find(b,i+#a,true))
    assert((loadstring or load)(src:sub(i,j-1)))()
end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function finite(n)return type(n)=="number" end
function point(p)return p and finite(p.x) and finite(p.z) end
function log()end
BLUE=2;coalition={side={RED=1,BLUE=2}};campaignOffset=0;started=0;debugSession="aaaaaaaa"
Unit={Category={GROUND_UNIT=2},getByName=function()end}
Weapon={Category={MISSILE=1}}
local target={x=1000,z=0,id=131,owner="blue"}
territoryCapture={byId={[131]=target}}
Fleet={ground={},services={state={sead={}}}}
enemyAir={requests={},pendingSpawn={},assignments={},flights={},states={},strikeCooldown={},strikeServed={},serial=0}
section("function Fleet.ground.movementRoute","function Fleet.ground.spawn")
dofile("rebuild/lua/enemy_recon.lua")
dofile("rebuild/lua/enemy_counter.lua")
dofile("rebuild/lua/enemy_packages.lua")
local A=enemyAir
function A.currentPlan()end
function A.counterObjectives()return {}end
function A.trackRows()return {}end
function A.noteTrack()end
local radar={getID=function()return 12 end,isExist=function()return true end,getLife=function()return 1 end,
    getDesc=function()return {category=2,attributes={["SAM TR"]=true}}end}
local group={getID=function()return 98 end,getName=function()return "test" end,getUnits=function()return {radar}end,
    isExist=function()return true end,getCoalition=function()return 2 end}
function radar:getGroup()return group end
Group={Category={AIRPLANE=0},getByName=function(n)if n=="test" then return group end end}
local agg={}
A.aggregateRecon(agg,{{type=true,object=radar,position={x=998,z=3},lastTime=100}},"1",100)
A.commitRecon(agg,100)
local task=A.seadTarget(102)
assert(task and task.seadId==12 and task.groupId==98 and task.position.x==998)
assert(not A.seadTarget(221))
Fleet.services.state.sead[131]=500;assert(not A.seadTarget(102));Fleet.services.state.sead[131]=nil
A.assignments["120"]={site=131,kind="sead",radar=12};A.requests["120"]="7"
assert(not A.seadTarget(102) and A.seadTarget(102,"120",131,12))
assert(not A.seadTarget(102,"120",131,13))
assert(A.gameZonePermitted(task,12,{}) and not A.gameZonePermitted(task,14,{}))
section("function enemyAir.launch(r,now","-- Combine verified host memory")
local profiles=assert(src:match("requestSerial=0,profiles=(.-),reconTargets="))
A.profiles=assert((loadstring or load)("return "..profiles))()
function spec()return {mode="plane",desc={}}end
function A.serviceHold()return false end
function A.home()return {getPoint=function()return {x=0,z=0}end,getID=function()return 1 end}end
function A.planWaypoints()return {altitude=1000,station=120,speed=140} end
function A.routeUrgency()end
function A.patrolTasks()end
function A.strikeTasks(id)assert(id==98) end
function A.departure()return {x=1,z=1,y=1},{speed=0},"parking" end
function A.sortieRoute()return {}end
function A.beginSpawn(_,r,data)
    local stores=data.units[1].payload.pylons
    assert(data.task=="SEAD" and r.seadId==12 and r.expectedMissiles==2)
    assert(stores[4].CLSID=="{Kh-25MP}" and stores[8].CLSID==stores[4].CLSID and stores[6])
    return true
end
local row={id="120",base=120,model="Su-25T"}
assert(A.launch(row,102,{profile="su25t_sead",nonce="7"},nil,nil,task))
assert(not A.launch(row,102,{profile="su25t_bomb",nonce="7"},nil,nil,task))
local assigned={}
local function aircraft(id,x,kind)
    local unit={getLife=function()return 1 end,inAir=function()return true end,getPlayerName=function()end,
        getCoalition=function()return 1 end,getPoint=function()return {x=x,z=0}end,getFuel=function()return 1 end,
        getAmmo=function()return {{count=1,desc={category=1}}}end}
    local g={getName=function()return "group"..id end,getID=function()return id end,isExist=function()return true end,
        getUnits=function()return {unit}end,getController=function()return {setTask=function(_,t)assigned[id]=t end}end}
    function unit:getGroup()return g end
    local f={started=0,id=tostring(id),group=g:getName(),unit=unit}
    A.flights[f.id]=f;A.states[f.id]=kind
    return f
end
function A.unit(r)return r.unit end
local lead=aircraft(1,0,"f");lead.strikeSite=131
lead.gameRoute={{x=0,y=0},{x=2000,y=0}}
local fighter=aircraft(2,200,"p")
assert(not A.assignEscort(10))
local spare=aircraft(3,9000,"p")
assert(A.assignEscort(30) and assigned[2].id=="Escort" and assigned[2].params.groupId==1 and not spare.escort)
assert(fighter.gameRoute==lead.gameRoute)
A.retireEscort(40);assert(fighter.dutyVerified)
lead.returning=true;A.retireEscort(50)
assert(fighter.escortFinished and not fighter.escort)
local moves={}
land={getHeight=function()return 0 end,getClosestPointOnRoads=function(_,x,z)return x+10,z end}
garrison={inside=function(s,p)return distance(s,p)<100 end,airfield=function()return {},{}end,position=function()return target end}
local g={getID=function()return 19 end,getUnits=function()return {} end,
    getController=function()return {setTask=function(_,m)moves[#moves+1]=m.params.route.points end} end}
local team={destination=target,speed=10,groupId=19}
local function tick(t,p)return A.counterProgress(team,target,g,{p or {x=-1200,z=0}},false,t,true) end
assert(not tick(0) and not tick(115) and tick(120) and #moves[1]==4)
assert(not tick(130) and tick(240) and #moves[2]==2)
assert(not tick(360) and team.phase=="ground-stalled")
assert(not tick(400,target) and team.phase=="ground-contested")
print("Radar identification, mission payload, escort allocation, formation release and stalled orders passed")
