"""Exercise the generated DCS delivery loop and weapons receipt with Lua 5.1."""
import sys,zipfile,tempfile
from pathlib import Path
from lupa import lua51

sys.path.insert(0,'rebuild')
import release,world04

with tempfile.TemporaryDirectory() as folder:
    mission=Path(folder)/release.host_name('A')
    world04.prepare(mission,dict(seconds=0,fleet='new',orders=[]))
    with zipfile.ZipFile(mission) as z:
        source=z.read(release.SCRIPT).decode()
def block(start,end):
    i=source.index(start)
    return source[i:source.index(end,i)]
lua=lua51.LuaRuntime()
lua.globals().homeField=release.HQ
lua.compile(Path('rebuild/StasiDebugHook.lua').read_text())
# The hook can submit the same request three times when its return is blank.
lua.execute('''
local ready=true
local debugSession="live"
local debugSeen,debugTotal={},0
local debugQueue={{action="supplier"}}
local landingTests={}
local lastReport=500
local messages={}
local function log(s)messages[#messages+1]=s end
local function spec(kind)return kind=="F-16C_50" end
''' + block('local Fleet={}','function Fleet.claim')+
block('local outcomes={}', 'local depot={')+
block('StasiDebug={}', 'local supplierTypes=')+'''
local id=string.rep("a",32)
fleet=Fleet.new()
local before=#fleet.records
for i=1,3 do
    local result=StasiDebug.submit("live",id,"add","F-16C_50",2,"")
    assert(result==(i==1 and "applied" or "duplicate"))
end
assert(#messages==1 and messages[1]:find("result=applied detail=debug stock added: 2"))
assert(#fleet.records==before+2 and checkpointRequested and lastReport==-100)
assert(#debugQueue==1 and debugQueue[1].action=="supplier")
assert(StasiDebug.submit("live",string.rep("b",32),"add","unknown",2,"")=="rejected")
assert(#fleet.records==before+2)
while #fleet.records<248 do table.insert(fleet.records,{}) end
aircraftPending.reserved=true
assert(StasiDebug.submit("live",string.rep("c",32),"add","F-16C_50",2,"")=="rejected")
assert(#fleet.records==248)
''')
lua=lua51.LuaRuntime()
lua.globals().homeField=release.HQ
lua.execute('''
debugSession="test";debugQueue={};debugLastReport=0
outcomes={};paid={};aircraftPending={};supplierOptions={}
debugFlights={};timer={getTime=function()return 10 end}
E={S_EVENT_RUNWAY_TOUCH=1,S_EVENT_CRASH=2,S_EVENT_DEAD=3,S_EVENT_LAND=4}
world={addEventHandler=function(cb)handler=cb end}
landingTests={event=function()return false end}
function log()end
function warn(msg)error(msg)end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
land={getHeight=function()return 0 end}
local b={getPoint=function()return {x=0,z=0} end}
function base()return b end
function supplierOptions.observeRunway() end
''' + block('local Fleet={}','function Fleet.claim')+
block('local function flightReport','local function arrivalActive')+
block('function supplierOptions.flightUnit','function supplierOptions.followingArrival')+
block('local function transition(f,state)','local function onArrivalField')+
block('function supplierOptions.handoffWaiting','local function debugPoll')+
block('world.addEventHandler({onEvent=function(_,e)\n    local touch=E.S_EVENT_RUNWAY_TOUCH','-- Data-only transport.')+'''
Fleet.aircraft={}
''' + block('function Fleet.aircraft.gone(', '-- Callers mark retirement')+
block('function Fleet.aircraft.onField(', '    return false\nend')+'''
    return false
end
local atStand=true
function b:getRunways()return {} end
function b:getParking()return atStand and {{Term_Type=104,vTerminalPos={x=2,z=0}}} or {} end
fleet=Fleet.new()
local initial=#fleet.records
local air=true
local active=true
local owner=nil
local unit={getName=function()return "plane" end,getID=function()return 8 end,
    isExist=function()return active end,getLife=function()return 1 end,
    getPlayerName=function()return owner end,getTypeName=function()return "Su-25T" end,
    inAir=function()return air end,getVelocity=function()return {x=64,y=0,z=0}end,
    getPoint=function()return {x=1,y=0,z=0}end}
local group={getID=function()return 9 end,getSize=function()return 1 end,getUnit=function()return unit end,
    isExist=function()return active end,destroy=function()active=false end}
Group={getByName=function()return active and group end}
Unit={getByName=function()return active and unit end}
function onArrivalField(b,p)return Fleet.aircraft.onField(b,p) end
local function flight(id)
    local f={name="delivery",unitName="plane",kind="Su-25T",aircraft=true,
        id=id,started=0,deadline=900,state="inbound",wasAirborne=true}
    debugFlights={f}
    return f
end
local f=flight('a')
local event={id=1,initiator=unit,place={getName=function()return homeField end}}
handler.onEvent(nil,event)
assert(f.touchAtBase and active)
trackFlight(b,11,true,false)
assert(active and #fleet.records==initial)
air=false
trackFlight(b,12,false,false)
assert(active and #fleet.records==initial)
trackFlight(b,13,true,false)
assert(not active and f.state=="retiring" and #fleet.records==initial)
handler.onEvent(nil,event)
trackFlight(b,14,true,false)
trackFlight(b,15,true,false)
assert(f.finished and outcomes.a=="complete" and #fleet.records==initial+1)
assert(fleet.records[initial+1].state=="available" and checkpointRequested)
-- No touchdown event, verified runway geometry and a previously airborne ferry.
active=true;f=flight("b")
trackFlight(b,65,true,false);trackFlight(b,66,true,false)
assert(not active and outcomes.b=="complete" and #fleet.records==initial+2)
active=true;owner="pilot";f=flight("c")
handler.onEvent(nil,event)
trackFlight(b,65,true,false)
assert(active and f.state=="review" and #fleet.records==initial+2)

-- First successful poll at parking, no event or prior air observation.
owner=nil;f=flight("d");f.wasAirborne=nil;f.airStart=true
unit.getVelocity=function()return {x=0,y=0,z=0}end
unit.getTypeName=function()return "F-16C_50" end
f.kind="F-16C_50";aircraftPending.d=true
atStand=false
trackFlight(b,4,true,false)
assert(active and not f.verifiedArrival)
atStand=true
trackFlight(b,5,true,true)
assert(active and f.state=="touchdown" and supplierOptions.handoffWaiting(5))
assert(not supplierOptions.handoffWaiting(6))
atStand=false
local destroy=group.destroy
group.destroy=function()end
trackFlight(b,7,true,false)
assert(active and f.state=="retiring" and #fleet.records==initial+2)
group.destroy=destroy
trackFlight(b,13,true,false)
assert(not active and not outcomes.d)
trackFlight(b,14,false,true);trackFlight(b,15,true,false)
local r=fleet.records[initial+3]
assert(f.finished and outcomes.d=="complete" and not aircraftPending.d)
assert(#fleet.records==initial+3 and r.kind==f.kind and r.state=="available" and r.noDisplay)
active=true;owner="pilot";unit.getTypeName=function()return "Su-25T" end
playerEconomy={balance=10000,committed=0,refundCommitted=0,total=0,refunded=0,debt=0,
    units={},price=function()return 100 end,publish=function()end,available=function()return 10000 end}
function spec()return true end
function key()return "pilot1" end
local notices=0
trigger={action={outTextForUnit=function(id,msg,duration)
    assert(duration==5 and msg:find("Weapons loaded"))
    notices=notices+1
end}}
local ammo=2
unit.getAmmo=function()return {{desc={typeName="test"},count=ammo}} end
''' +block('function playerEconomy.money','function playerEconomy.publish')+
block('function playerEconomy.observe','function playerEconomy.poll')+'''
for t=0,20,2 do playerEconomy.observe(unit,t) end
assert(notices==1 and playerEconomy.total==200)
ammo=1;playerEconomy.observe(unit,22)
assert(notices==1)
ammo=2;playerEconomy.observe(unit,24);playerEconomy.observe(unit,26)
assert(notices==2 and playerEconomy.total==300)
''')
print('Touchdown, rolling runway fallback, single credit, player protection and transient receipts passed')

hook=Path(__file__).resolve().parents[1].joinpath('rebuild/StasiDebugHook.lua').read_text()
shutdown=hook[hook.index('    local shutdownPath='):hook.index('    local save=io.open',hook.index('    local shutdownPath='))]
with tempfile.TemporaryDirectory() as folder:
    path=Path(folder)/'StasiDebug'/'shutdown.txt'
    path.parent.mkdir()
    vm=lua51.LuaRuntime()
    vm.globals().root=folder+'/'
    vm.execute("startupSession=string.rep('a',32); exits=0; lfs={writedir=function() return root end}; DCS={exitProcess=function() exits=exits+1 end}")
    path.write_bytes(b'b'*32)
    vm.execute(shutdown)
    assert vm.globals().exits==0
    path.write_bytes(b'a'*32)
    vm.execute(shutdown)
    vm.execute(shutdown)
    assert vm.globals().exits==1 and not path.exists()
print('Session-specific shutdown passed')
