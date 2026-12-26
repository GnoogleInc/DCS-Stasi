"""Exercise the real host plan and generated Lua controller with simulated DCS reports."""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
import zipfile
from lupa import lua51

sys.path.insert(0,'rebuild')
import commander03, enemy06, enemy07, enemy_counter18, enemy_loadout09
import territory06, strategy, world04, release, debug_bridge

config=commander03.CONFIG
owners=territory06.opening()
session='a'*32
state=enemy06.initial(dict(fleet='new',seconds=0),config)
policy=enemy06.progression(owners,seconds=0)['commitment']
assert min(policy.values())==100 and territory06.modernization_percent(0)==100
assert {'A-50','Su-25T','Tu-160','Su-27','MiG-29S','J-11A'}<={r['model'] for r in state['airframes']}
state['commander']=strategy.decide(state,owners,0,62500)
state=enemy_counter18.procure(state,1,owners,config,25)
target=state['counterattacks']['1']['site']
assert target==state['commander']['site']
assert enemy_counter18.procure(state,2,owners,config,25)==state
assert enemy_counter18.procure(state,301,owners,config,25)['cash']==state['cash']-10000
awacs=next(str(r['at']) for r in state['airframes'] if r['role']=='awacs')
state['intel']={target:dict(airframe=awacs,air=2,ground=0,airDefence=0,seconds=1)}
enemy06.validate(state,config,1,[])
for aircraft in state['airframes']:
    if aircraft['role'] in ('fighter','strike','bomber'):
        key=str(aircraft['at'])
        for suffix in (['','s'] if aircraft['model']=='Su-25T' else ['']):
            ledger,grant=enemy_loadout09.authorize(state,{key:'1'+suffix},{},owners,config,
                                                    commitment=policy,seconds=1)
            assert key in grant and ledger['cash']<=state['cash']
            enemy06.validate(ledger,config,1,[])
wire=enemy07.manifest(session,state,owners,seconds=1,commitment=policy)
lua=lua51.LuaRuntime()
with TemporaryDirectory() as tmp:
    mission=Path(tmp)/release.host_name('A')
    world04.prepare(mission,dict(seconds=0,fleet='new',orders=[]))
    with zipfile.ZipFile(mission) as f:
        source=f.read(release.SCRIPT).decode()
    start=source.index('local enemyAir={')
    end=source.index('world.addEventHandler',source.index('function enemyAir.poll(',start))
    lua.execute('''
StasiDebug={};ready=true;campaignOffset=0;started=0
timer={getTime=function()return 1 end}
territoryCapture={byId={}}
function finite(n) return type(n)=="number" and n==n end
function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function point(a) return a and finite(a.x) and finite(a.z) end
land={getHeight=function()return 0 end}
function log(s) output=s end
function warn(s) error(s) end
'''+source[start:end]+'\nred=enemyAir')
g=lua.globals()
g.debugSession=session
for site in territory06.SITES:
    g.territoryCapture.byId[site['id']]=lua.table_from(dict(site,openingOwner=site['owner']))
result=g.StasiDebug.enemyAircraft(session,wire.decode().split('|',1)[1])
assert result=='accepted',result
g.target=int(target)
lua.execute('''
assert(red.currentPlan(1).site==target and red.advancedPercent==100)
assert(red.counterStage("1",red.counterRequests["1"],1)=="ready")
red.intel[target]={seconds=2,air=0,airDefence=1,ground=1,radar={at=2}}
assert(red.counterStage("1",red.counterRequests["1"],2)=="held-threat")
assert(red.rateObjective({site=target,kind="sead",score=78},2).reason=="unblock-operation")
assert(red.operationUrgency(target,2)=="priority")
assert(red.rateObjective({site=target,kind="recon",score=30},123).reason=="refresh-defence-report")
assert(red.picture(902).site(target).confidence==0)
assert(red.currentPlan(902)==nil)
local a,b={x=0,z=0},{x=40000,z=0}
local obstacle={x=20000,z=0,radius=5000,at=1}
red.gameZones={[9]=obstacle}
assert(red.travelCost(a,b,2)>40000)
local route=red.routeCorridor(a,b,{obstacle},2200,500,5000,false)
assert(route and route.detour and route.length>40000)
for i=2,#route.points do
    assert(red.gameSegmentClear(route.points[i-1],route.points[i],{obstacle},false))
end
assert(not red.routeCorridor(a,obstacle,{obstacle},2200,500,5000,false))
local edge=red.surveyPoint(obstacle,{obstacle})
assert(edge and distance(edge,obstacle)>5000^2 and distance(edge,obstacle)<6000^2)
local near={x=20000,z=5100,radius=5000}
local wide=red.routeCorridor(a,b,{near},2200,500,5000,false)
assert(wide.detour and wide.margin<red.routeMargin(a,b,{near}))
assert(#red.routeZones(302)==0)
red.intel={};red.gameZones={}
local function report(id,when)
    return {airframe="1",seconds=when,air=0,ground=0,airDefence=0,
        seen={[7]={at=when,group="group",groupId=id,source="1"}}}
end
red.commitRecon({[target]=report(10,2)},2)
assert(red.intel[target].groundGroupId==10)
red.commitRecon({[target]=report(10,2),[131]=report(10,3)},3)
assert(not red.intel[target].groundGroupId and red.intel[131].groundGroupId==10)
red.objectiveNote("combat",{{kind="sead",site=target,score=99,reason="unblock-operation"}})
red.reportObjectives(3)
''')
notes=debug_bridge.DebugBridge.enemy_objectives(None,session,3,[release.prefix()+g.output.encode()])
assert notes and notes[0]['reason']=='unblock-operation'
print('Opening forces, host ledger, live manifest, shared priorities, sensor movement, routing and UI telemetry passed')

# A known defended objective changes spending immediately without losing the paid team.
state['intel'][target].update(seconds=2,ground=3,airDefence=1)
plan=strategy.decide(state,owners,2,62500)
assert (plan['site'],plan['reason'],plan['priority'])==(target,'paid','air')
for now in range(2,4000,30):
    state['commander']=strategy.decide(state,owners,now,62500)
    strategy.validate(state['commander'],now)
assert state['commander']['priority']=='ground'
lua.execute('''
-- Actual scheduler with simulated airfield readiness and a reported radar.
red.home=function() return true end
red.pickQrf=function() return nil end
red.startupPublished=true
red.reportPresence=function() end
red.observeSpawn=function() return false end
red.reconScan=function() end
red.observe=function() return false end
red.retireEscort=function() return false end
red.retaskQrf=function() return false end
red.assignEscort=function() return false end
red.tryRecon=function() return false end
red.pictureCache=nil
red.intel={[target]={seconds=10,ground=2,air=0,airDefence=1,
   radar={id=19,at=10,position={x=1,z=1},group="radar",groupId=9}}}
Fleet={services={closed=function()return false end,resting=function()return false end,state={sead={}}}}
BLUE=2;coalition={side={BLUE=2,RED=1}}
local unit={isExist=function()return true end,getID=function()return 19 end,getLife=function()return 1 end}
Group={getByName=function()return {isExist=function()return true end,getID=function()return 9 end,
    getCoalition=function() return 2 end,getUnits=function()return {unit} end} end}
assert(not red.poll({},10,true))
local caps,sead=0,0
for id,job in pairs(red.assignments) do
    if job.kind=="cap" then caps=caps+1 end
    if job.kind=="sead" then
        assert(job.site==target and job.radar==19)
        sead=sead+1
    end
end
assert(caps==2 and sead==1,"Unexpected package count "..caps.."/"..sead)
assert(not red.seadTarget(11))
assert(red.counterStage("1",red.counterRequests["1"],11)=="held-threat")
''')
print('Paid support, memory expiry, concurrent patrol and suppression reservations passed')
