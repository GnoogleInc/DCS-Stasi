"""Check each map in a fresh host process and compare native, Lua and fallback ledgers."""
import math
import os
import random
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch
import zipfile
from lupa import lua51

if len(sys.argv)==1:
    for theatre in ('Caucasus','Syria'):
        subprocess.run([sys.executable,__file__,theatre],check=True,
                       env=dict(os.environ,STASI_THEATRE=theatre))
    sys.exit()

sys.path.insert(0,'rebuild')
import campaign04, commander03, debug_bridge, desktop, dedicated_host, frontline21, ground06
import native_campaign as native
import release, supply06, territory06 as territory, world04

assert release.THEATRE==sys.argv[1]
native.prepare(print)
assert native.lib
home=next(s for s in territory.SITES if s['owner']=='blue')
assert home['airbase']==release.HQ and str(home['id'])==ground06.HQ==supply06.HQ
other='Syria' if release.CAUCASUS else 'Caucasus'
assert other not in commander03.commander_page(commander03.HTML)
assert {n for edge in frontline21.EDGES for n in edge[:2]}=={s['id'] for s in territory.SITES}


def reject(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return
    raise AssertionError(args)


reject(campaign04.validate,dict(release=release.CURRENT,version=5,theatre=other))
with tempfile.TemporaryDirectory() as folder:
    root=Path(folder)
    mission=root/release.host_name('A')
    world04.prepare(mission,dict(fleet='new',seconds=0,orders=[]))
    settings=dedicated_host.server_settings(mission,'127.0.0.1','test')
    assert release.THEATRE in settings and other not in settings
    with zipfile.ZipFile(mission) as z:
        assert z.read('theatre').decode()==release.THEATRE
        assert ('["theatre"] = "'+release.THEATRE+'"').encode() in z.read('mission')
        lua=lua51.LuaRuntime()
        source=z.read(release.SCRIPT).decode()
        lua.compile(source)
        lua.execute('landingTests={}\n'+source[source.index('function landingTests.runwayLabel('):source.index('function landingTests.detectDirection(')])
        for runway in release.RUNWAYS:
            bearing=math.radians(int(runway)*10)
            assert lua.globals().landingTests.runwayLabel(math.cos(bearing),math.sin(bearing))==runway
            assert 'Runway'+runway in commander03.commander_page(commander03.HTML)
            assert 'Runway'+runway in source
        assert ('roundtrip=false,runway="'+release.RUNWAYS[1]+'"') in source
        session='a'*32
        report=release.prefix()+f'runway manifest {session} {release.RUNWAYS[1]} off 0 1 0 -'.encode()
        assert debug_bridge.runway_manifest([report],session)['counts'][release.RUNWAYS[1]]==1
        # Exercise the actual generated HQ lookup, startup gate and stock readback.
        def block(first,last):
            start=source.index(first)
            return source[start:source.index(last,start)]
        gate=lua51.LuaRuntime()
        gate.globals().homeName=release.HQ
        gate.globals().homeId=22 if release.CAUCASUS else 32
        gate.execute("""
BLUE=2; ready=true; debugSession=string.rep('a',32)
StasiDebug={}; enemyAir={}; pauseSyncUntil=0
depot={last=-10,items={'ammo'},desired={0}}
territoryMap={sites={}}; territoryCapture={captured={},nativeReady={}}
function log() end
function roster() return {} end
Fleet={counts=function() return {['Su-25T']=4} end}
local stock=0
local warehouse={getInventory=function() return {aircraft={}} end,
    getItemCount=function() return stock end,
    setItem=function(_,model,n) if writable then stock=n end end}
local b={getID=function() return id end,getCoalition=function() return side end,
         getWarehouse=function() return warehouse end}
Airbase={getByName=function(name) if name==homeName then return b end end}
"""+block('local function base()', 'local function key(u)')+
            block('local function publish(b,stock,allowCredit)','local function status(event)')+
            block('function depot.sync(b,now,force)','function depot.deliver(')+
            block('function StasiDebug.startupStatus()', 'function enemyAir.supports(')+"""
local function tick(now)
"""+block('        local b=assert(base()', '        local streamPlayers={}')+"""
end
side=BLUE; id=homeId==22 and 32 or 22
assert(not pcall(tick,10) and StasiDebug.startupStatus()=='hq')
id=homeId; side=1
assert(not pcall(tick,12) and StasiDebug.startupStatus()=='hq')
side=BLUE
assert(StasiDebug.startupStatus()=='warehouse')
tick(14)
assert(StasiDebug.startupStatus()=='budget')
StasiDebug.playerBudgetReady=true
assert(StasiDebug.startupStatus()=='enemy')
enemyAir.synced=true
assert(not pcall(tick,16) and StasiDebug.startupStatus()=='slots')
writable=true; tick(18)
assert(stock==4 and StasiDebug.startupStatus()=='ready')
""")
        if release.CAUCASUS:
            assert 'Rayak' not in source and 'Black Sea' in source
            # Batumi is coastal. Verify both ends have room for the approach.
            lua.execute("""
function point(p) return p and p.x and p.z end
function finite(n)return type(n)=='number' end
function distance(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end
function log()end
"""+source[source.index('local supplierOptions={'):source.index('supplierOptions.liveries={}')]+"""
coord={LLtoLO=function()return {x=12000,z=-26000} end}
land={getSurfaceType=function(p) return p.y < -1100 and 3 or 1 end}
local b={getPoint=function() return {x=0,y=10,z=0} end,
getRunways=function()return {{position={x=0,y=10,z=0},course=math.rad(-130),width=50,length=2400}}end}
"""+source[source.index('local M={schema=2'):source.index('function M.onRunway')]+source[source.index('function supplierOptions.offshoreOrigin'):source.index('-- Purchased ferries')]+"""
local slots={}
for i=1,12 do
    local origin=assert(supplierOptions.offshoreOrigin(b,i))
    for _,other in ipairs(slots) do assert(distance(origin,other)>=2000^2) end
    slots[i]=origin
    for _,pref in ipairs({"automatic","31"}) do
        local plan=assert(M.plan(b,origin,false,false,nil,pref,nil,
            function()return 10 end,function()return {x=0,z=0}end))
        assert(plan.runway==(pref=="automatic" and "13" or "31"))
    end
end
""")
            lua.execute(z.read('warehouses'))
            airports=lua.globals().warehouses.airports
            assert sorted(airports)==list(range(12,33))
            for key,airport in airports.items():
                assert airport.coalition==('BLUE' if key==22 else 'RED')
                assert airport.dynamicSpawn==(key==22) and not airport.unlimitedAircrafts
                assert airport.unlimitedFuel and airport.unlimitedMunitions
        lua.execute(source[source.index('local territoryMap={sites='):source.index('function territoryMap.mark(')]+
                    source[source.index('local territoryCapture={byId='):source.index('function territoryCapture.restore(')]+
                    'parse=territoryCapture.parse')
    events=[]
    app=desktop.Desktop(events.append,root)
    (root/'Stasi.exe').touch()
    with patch.object(desktop,'ROOT',root):
        app.control('switch-theatre')
        assert events==['T'] and app.phase=='closing'

stock=release.prefix()+b'elapsed=12.0 heartbeat %s | stock=Su-25T:2 | occupied=0 | parked=1 | held=0 | lost=0\n'
red=next(str(s['id']) for s in territory.SITES if s['owner']=='red')
rng=random.Random(98)
records=[]
for _ in range(40):
    owners={k:rng.choice(territory.OWNERS) if v!='blue' else v for k,v in territory.opening().items()}
    paid={k:dict(kind='expand',site=k,status='spent') for k in territory.NEUTRAL_FIELDS if rng.randrange(2)}
    records.append((owners,paid))
results=[]
for engine in (native.lib,None):
    with patch.object(native,'lib',engine):
        assert commander03.parse_tail(stock%release.HQ.encode())[1]['available']==2
        assert commander03.parse_tail(stock%(b'Rayak' if release.CAUCASUS else b'Batumi')) is None
        wires=[]
        for owners,paid in records:
            wire=territory.capture_wire(owners,paid)
            assert territory.from_capture_wire(wire,[red+':1'])==owners
            assert lua.globals().parse(wire) is not None
            wires.append(wire)
        results.append(wires)
        for wire in ('',str(home['id']),red+'|'+red,'b:'+red,'r:'+red,'99999',red+'|'):
            reject(territory.from_capture_wire,wire,[])
        field=next(iter(territory.NEUTRAL_FIELDS))
        territory.validate_losses(sorted(territory.GARRISON_SLOTS))
        reject(territory.validate_losses,[field+':5'])
        for losses in ([''],[red+':0'],[red+':257'],[red+':2',red+':1'],[red+':1|'+red+':2'],[ground06.HQ+':1']):
            reject(territory.validate_losses,losses)
assert results[0]==results[1]
print(release.THEATRE,'mission, desktop, warehouse and ownership checks passed')
