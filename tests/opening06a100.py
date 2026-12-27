"""Run against the prepared mission, with DCS group/controller calls simulated."""
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch
from zipfile import ZipFile
from lupa import lua51

sys.path.insert(0,'rebuild')
import commander03, debug_bridge, economy05, enemy06, enemy07, enemy_loadout09
import native_campaign, release, territory06, world04

owners=territory06.opening()
config=commander03.CONFIG
red=enemy06.initial(dict(fleet='new',seconds=0),config)
expected=sum(config['territory_rate']*(1+(s['kind']=='oil')) for s in territory06.SITES if s['owner']=='red')
native_campaign.prepare(print)
assert native_campaign.lib
for engine in (native_campaign.lib,None):
    with patch.object(native_campaign,'lib',engine):
        for n in (1,8,9,57,201):
            assert economy05.territory_yield(['oil']+['outpost']*(n-1),5000)['rate']==5000*(n+1)
        assert enemy06.policy(config,owners)['rate']==expected
        assert economy05.policy(config,owners)['rate']==5000
        for t in (599,600,1201):
            result=enemy06.advance(red,0,t,owners,[],[],config)
            assert (result['earned'],result['carry'])==(expected*(t//600),t%600)
print(release.THEATRE,expected)
session='a'*32
wire=enemy07.manifest(session,red,owners,seconds=0,commitment=enemy06.progression(owners,seconds=0)['commitment'])
with TemporaryDirectory() as folder:
    mission=Path(folder)/release.host_name('A')
    world04.prepare(mission,dict(seconds=0,fleet='new',orders=[]))
    with ZipFile(mission) as f:
        source=f.read(release.SCRIPT).decode()
if release.CAUCASUS:
    assert all(term not in source for term in ('Rayak','RAYAK','Syria','"04","22"','pref=="04"'))
    assert 'ipairs({"31","13"})' in source
lua=lua51.LuaRuntime()
start=source.index('local enemyAir={')
end=source.index('world.addEventHandler',source.index('function enemyAir.poll(',start))
lua.execute('''
StasiDebug={};ready=true;campaignOffset=0;started=0;timer={getTime=function()return 1 end}
territoryCapture={byId={}}
function finite(n) return type(n)=="number" and n==n end
function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function point(a) return a and finite(a.x) and finite(a.z) end
function log(s) output=s end
function warn(s) error(s) end
''' +source[start:end]+'\nred=enemyAir')
g=lua.globals()
g.debugSession=session
for s in territory06.SITES:
    g.territoryCapture.byId[s['id']]=lua.table_from(dict(s,openingOwner=s['owner']))
assert g.StasiDebug.enemyAircraft(session,wire.decode().split('|',1)[1])=='accepted'
lua.execute('''
red.home=function() return true end
country={id={CJTF_RED=1}}
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=0,OPEN_FIRE=1}}}}}
garrison={position=function(r) return r.site end}
local spawns,tasks=0,0
local h=red.openingHQ()
local c={pushTask=function(_,t)
    assert(t.id=="FireAtPoint" and t.params.point.x==h.x and t.params.point.y==h.z)
    tasks=tasks+1
end}
Group={getByName=function()return {isExist=function() return true end,getController=function()return c end}end}
Fleet={ground={spawn=function(side,name,units,p)
    assert(units[1].type=="Scud_B" and p.owner=="red")
    spawns=spawns+1;return true,{}
end}}
assert(red.openingOrders(10) and red.openingOrders(11))
assert(not red.openingOrders(12) and spawns==1 and tasks==1)
local id=red.opening.id
assert(red.assignments[id].opening and red.modelRole(red.manifest[id].model)=="bomber")
local _,work=red.openingTasks(h)
assert(work.params.tasks[2].id=="Bombing" and work.params.tasks[2].params.point.y==h.z)
assert(red.opening.ballistic=="tasked")
red.openingShot("unrelated");assert(red.opening.ballistic=="tasked")
red.openingShot(red.opening.name.."-1");assert(red.opening.ballistic=="fired")
red.reportPresence(12)
''')
presence=debug_bridge.DebugBridge.enemy_presence(None,session,12,[release.prefix()+g.output.encode()])
assert presence['ballistic']=='fired' and presence['cruise']=='requested'
key=g.red.opening.id
paid,grant=enemy_loadout09.authorize(red,{key:g.red.requests[key]},{},owners,config,
    commitment=enemy06.progression(owners,seconds=0)['commitment'],seconds=12)
assert key in grant and paid['cash']<red['cash']
g.grant=lua.table_from(grant[key])
lua.execute('''
local id=red.opening.id
local home=territoryCapture.byId[red.manifest[id].base]
local p={x=home.x,z=home.z,y=100}
red.home=function()return {getID=function()return 1 end,getPoint=function()return p end}end
red.departure=function()return p,{speed=0,x=p.x,y=p.z},"parking" end
Group={getByName=function()end,Category={AIRPLANE=0}};Unit={getByName=function()end}
function spec(model)return {mode="large",desc={}} end
land={getHeight=function()return 100 end}
red.grants[id]=grant
local called=false
red.beginSpawn=function(row,record,data)
    assert(row.id==id and record.expectedMissiles==6)
    local route=data.route.points
    local task=route[record.waypointPlan.workIndex].task.params.tasks[2]
    assert(task.id=="Bombing" and task.params.point.y==red.openingHQ().z)
    assert(route[#route].type=="Land")
    called=true
    return true
end
red.reportPresence=function()end
red.startupPublished=true
red.observeSpawn=function()return false end
red.reconScan=function()end
red.observe=function()return false end
red.assignEscort=function()return false end
red.retireEscort=function()return false end
red.retaskQrf=function()return false end
assert(red.poll({},20,true) and called,output)
red.flights[id]={name="opening"}
red.openingShot("opening");assert(red.opening.cruise=="fired")
campaignOffset=60;red.opening={ballistic="waiting",cruise="waiting"}
assert(not red.openingOrders(1) and red.openingHQ()==nil)
campaignOffset=0;red.assignments={};red.requests={};red.commander=nil
territoryCapture.byId={}
for i,x in ipairs({0,99000,101000,250000,400000,600000,800000}) do
    territoryCapture.byId[i]={id=i,owner="red",x=x,z=0}
end
red.regionOrigin=nil;red.qrfQueue={{site=2,at=10},{site=3,at=10},{site=4,at=10}}
assert(red.pickQrf(11).site==2)
red.flights={a={qrf=2},b={qrf=2}}
assert(red.pickQrf(11).site==4)
red.pendingSpawn={c={qrf=5}}
assert(red.pickQrf(11).room==1)
red.assignments.d={kind="qrf",site=6};red.requests.d="4"
assert(not red.pickQrf(11))
red.flights.a.returning=true
assert(not red.pickQrf(11))
red.flights={};red.pendingSpawn={};red.assignments={};red.requests={}
red.qrfLosses[2]=910;red.localDefence[4]=10
assert(not red.pickQrf(11))
assert(not red.pickQrf(311))
red.qrfQueue={{site=3,at=911}};assert(red.pickQrf(911).site==3)
red.gameZoneRecord(19,territoryCapture.byId[3],911)
assert(not red.pickQrf(912))
''')
print('Opening orders, receipts, rehost, QRF reservations, losses and alert expiry passed')
