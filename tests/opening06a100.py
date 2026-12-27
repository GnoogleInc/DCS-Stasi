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
def block(begin,end):
    start=source.index(begin)
    return source[start:source.index(end,start)]

lua=lua51.LuaRuntime()
lua.execute('''
StasiDebug={};ready=true;campaignOffset=0;started=0;now=10;timer={getTime=function()return now end}
territoryCapture={byId={},nativeReady={}}
function log(s) output=s end
function warn(s) error(s) end
country={id={CJTF_RED=1}}
AI={Option={Air={id={ROE=1},val={ROE={WEAPON_HOLD=0,OPEN_FIRE=1}}}}}
Weapon={Category={MISSILE=1},flag={CruiseMissile=123}}
E={S_EVENT_SHOT=1}
Object={Category={UNIT=1,STATIC=2}}
world={VolumeType={SPHERE=1},searchObjects=function()end,addEventHandler=function(h) handler=h end}
land={getHeight=function()return 100 end,getSurfaceType=function()return 1 end}
Fleet={};garrison={};groups={};units={};spawns=0;tasks=0
Group={Category={GROUND=2,AIRPLANE=0},getByName=function(n)return groups[n] end}
Unit={Category={GROUND_UNIT=2,AIRPLANE=0},getByName=function(n)return units[n] end,
    getDescByName=function(t)return {category=t=="Scud_B" and 2 or 0}end}
local c={pushTask=function(_,t)
    local h=red.openingHQ()
    assert(t.id=="FireAtPoint" and t.params.point.x==h.x and t.params.point.y==h.z)
    tasks=tasks+1
    if tasks==1 then return false end
end}
coalition={side={RED=1,BLUE=2},addGroup=function(side,category,data)
    spawns=spawns+1
    local id=spawns
    local spec=data.units[1]
    local group={getName=function()return data.name end,getID=function()return id end,
        isExist=function()return true end,getController=function()if now>=12 then return c end end}
    local u={isExist=group.isExist,getID=group.getID,getName=function()return spec.name end,
        getTypeName=function()return spec.type end,getCoalition=function()return side end,
        getGroup=function()return group end,getPlayerName=function()end,inAir=function()return false end,
        getAmmo=function()return {{desc={category=1},count=6}}end}
    group.getUnits=function()return {u}end
    units[spec.name]=u;groups[data.name]=group
    if category==0 then plane=data else launcher=u end
    return group
end}
function territoryCapture.resolveAirbase(s)
    local p={x=s.x,z=s.z,y=100}
    return {getID=function()return s.id end,getPoint=function()return p end,getCoalition=function()return 1 end,
        getWarehouse=function()return {getItemCount=function()return 1 end}end,
        getParking=function()return {{vTerminalPos=p,Term_Index=1,Term_Type=104}}end}
end
''' +block('local Parking={}','local fleet=Fleet.new()')+
block('local radii={','local function blocks()')+
block('Fleet.aircraft={serial=0}','Fleet.territory={}')+
block('function garrison.inside(', 'function garrison.siteRoll(')+
block('local enemyAir={','-- Approximate ownership boundaries')+'\nred=enemyAir')
g=lua.globals()
g.debugSession=session
for s in territory06.SITES:
    g.territoryCapture.byId[s['id']]=lua.table_from(dict(s,openingOwner=s['owner'],vertices=[]),recursive=True)
    g.territoryCapture.nativeReady[s['id']]=True
assert g.StasiDebug.enemyAircraft(session,wire.decode().split('|',1)[1])=='accepted'
lua.execute('''
red.startupPublished=true
assert(red.dispatchTurn(10) and not red.dispatchTurn(12))
assert(red.poll({},10,true) and spawns==1)
now=11;assert(not red.openingOrders(now) and tasks==0)
now=12;assert(red.openingOrders(now) and tasks==1)
now=13;assert(not red.openingOrders(now))
now=18;assert(red.openingOrders(now) and tasks==2)
assert(not red.openingOrders(19) and spawns==1 and tasks==2)
assert(red.opening.ballistic=="tasked")
red.reportPresence(22)
''')
presence=debug_bridge.DebugBridge.enemy_presence(None,session,22,[release.prefix()+g.output.encode()])
assert presence['ballistic']=='tasked' and presence['cruise']=='requested'
key=g.red.opening.id
requests=enemy_loadout09.split('~'.join(g.red.snapshot().split('~')[:2]))[1]
paid,grant=enemy_loadout09.authorize(red,requests,{},owners,config,
    commitment=enemy06.progression(owners,seconds=0)['commitment'],seconds=22)
assert key in grant and paid['cash']<red['cash']
wire=enemy07.manifest(session,paid,owners,grant,seconds=22,commitment=enemy06.progression(owners,seconds=22)['commitment'])
assert g.StasiDebug.enemyAircraft(session,wire.decode().split('|',1)[1])=='accepted'
lua.execute('''
local id=red.opening.id
now=24
assert(red.poll({},now,true) and plane,output)
local record=red.pendingSpawn[id]
assert(record.expectedMissiles==6 and spawns==2)
local route=plane.route.points
local task=route[record.waypointPlan.workIndex].task.params.tasks[2]
assert(task.id=="Bombing" and task.params.point.y==red.openingHQ().z and task.params.weaponType==123)
assert(route[#route].type=="Land")
assert(red.dispatchTurn(36))
now=36;assert(red.poll({},now,true) and red.flights[id],output)
red.openingProgress(40)
assert(red.opening.cruise=="departing")
red.openingProgress(1300)
assert(red.opening.cruise=="unconfirmed" and red.opening.ballistic=="unconfirmed")
local function shot(unit,category)
    handler:onEvent({id=1,initiator=unit,weapon={getDesc=function()return {category=category}end}})
end
now=1301
shot(launcher,0)
shot({getName=launcher.getName,getID=function()return 99 end},1)
assert(red.opening.ballistic=="unconfirmed")
shot(launcher,1)
shot(units[record.name],1);shot(units[record.name],1)
assert(red.opening.ballistic=="fired" and red.opening.cruise=="fired")
red.reportPresence(now)
''')
lines=native_campaign.read_log(release.prefix()+g.output.encode()+b'\n')
presence=debug_bridge.DebugBridge.enemy_presence(None,session,1301,native_campaign.select(lines,b'red presence'))
assert presence['ballisticCount']==1 and presence['cruiseCount']==2 and presence['cruiseAt']==1301
lua.execute('''
-- After the opener the normal CAP, radar and reconnaissance queues remain usable.
local row,job=red.planRequest(1302,false)
assert(row and job.kind=="cap")
red.reserveJob(row,job,1302)
assert(red.coverage()==1 and red.pickAircraft("awacs",1302))
assert(red.pickAircraft("recon",1302))
-- An absent launcher is never treated as a receipt. A different group with
-- the expected name but the wrong unit must not be tasked.
local previous=red.opening
local original=groups[previous.name]
groups[previous.name]=nil
red.opening={cruise="unavailable",ballistic="registering",site=previous.site,name=previous.name,spawn=100}
assert(not red.openingOrders(161) and red.opening.ballistic=="unavailable")
red.opening.ballistic="registering"
groups[previous.name]={isExist=function()return true end,getUnits=function()return {units[plane.units[1].name]} end}
assert(not red.openingOrders(162) and red.opening.ballistic=="unavailable" and tasks==2)
groups[previous.name]=original
campaignOffset=60;red.opening={ballistic="waiting",cruise="waiting"}
assert(not red.openingOrders(1) and red.openingHQ()==nil)
campaignOffset=0;red.assignments={};red.requests={};red.commander=nil
territoryCapture.byId={}
for i,x in ipairs({0,99000,101000,250000,400000,600000,800000}) do
    territoryCapture.byId[i]={id=i,owner="red",x=x,z=0}
end
red.regionOrigin=nil;red.flights={};red.qrfQueue={{site=2,at=1}}
local function airReport(at)
    return {seconds=at,air=0,ground=0,airDefence=0,seen={[77]={air=true,at=at,source="1"}}}
end
red.commitRecon({[2]=airReport(1)},1)
assert(red.pickQrf(1).site==2)
red.commitRecon({[4]=airReport(2)},2)
assert(not red.pickQrf(2,nil,2) and red.pickQrf(2).site==4)
red.commitRecon({[2]=airReport(3)},3)
assert(red.pickQrf(3).site==2)
red.intel={};red.reconMemory={};red.vacatedAir={}
red.qrfQueue={{site=2,at=10},{site=3,at=10},{site=4,at=10}}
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
