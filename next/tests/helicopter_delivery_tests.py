"""Run the actual helicopter ferry module with a mocked DCS environment."""
from pathlib import Path
import sys
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
from aircraft_manager import helicopter_delivery

source=(ROOT/'rebuild/lua/foundation.lua').read_bytes()
patched=helicopter_delivery(source)
assert b'Group.Category.HELICOPTER,data)' in patched
assert b'if not f.helicopter and not f.runwayObserved then' in patched
try: helicopter_delivery(patched)
except ValueError: pass
else: raise AssertionError('duplicate patch accepted')

fixture=b'''local checks=0
local function check(ok) checks=checks+1;assert(ok,'check '..checks) end
local supplierOptions={liveries={['ah-64d_blk_ii']={'civilian'}}}
local debugFlightSerial=0
local debugFlights={}
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<1e9 end
local function supplierSlot()return 3 end
local mode='normal'
function supplierOptions.offshoreOrigin()if mode=='no_origin' then return nil,'no ocean' end;return {x=0,y=3800,z=0} end
function supplierOptions.transitSpeed()return 100 end
local land={getHeight=function(p)if mode=='bad_terrain' then return nil end;return p.x==5000 and 2000 or 0 end}
local function flightPoint(p)return {x=p.x,y=p.z,alt=p.y,alt_type='BARO',task={params={tasks={}}}}end
local events,spawned={},{}
local function flightReport(f,state)f.state=state;events[#events+1]=state end
local country={id={CJTF_BLUE=2}}
local Group={Category={HELICOPTER=1}}
local Fleet={aircraft={spawn=function(n,c,data)spawned[#spawned+1]={n,c,data};if mode=='spawn_fail' then return false,nil end;return true,{} end}}
local base={getPoint=function()return {x=10000,y=100,z=0}end,getID=function()return 31 end}
'''
assertions=b'''local function order(id)return {id=id,kind='AH-64D_BLK_II',action='aircraft',quantity=1}end
local info={desc={fuelMassMax=1000}}
local q=order('a');check(supplierOptions.startHelicopter(base,q,10,info))
check(#spawned==1 and spawned[1][1]==2 and spawned[1][2]==1)
local d=spawned[1][3];check(d.units[1].type==q.kind and d.units[1].alt==2600 and d.units[1].speed==65)
check(d.units[1].livery_id=='civilian' and d.units[1].payload.fuel==1000)
check(#d.route.points==2 and d.route.points[2].type=='Land' and d.route.points[2].airdromeId==31)
check(#d.route.points[1].task.params.tasks==3)
local f=debugFlights[d.name];check(f.id=='a' and f.aircraft and f.helicopter and f.slot==3 and f.state=='inbound')
check(f.deadline>10 and f.handoff==nil and not f.finished)
check(q.dispatchedOrders[1]==q and #events==2 and events[1]=='spawning' and events[2]=='inbound')
mode='bad_terrain';check(not supplierOptions.startHelicopter(base,order('b'),20,info) and #spawned==1)
mode='no_origin';check(not supplierOptions.startHelicopter(base,order('c'),20,info) and #spawned==1)
mode='spawn_fail';check(not supplierOptions.startHelicopter(base,order('d'),20,info) and #spawned==2)
check(events[#events]=='uncertain_spawn' and debugFlights[spawned[2][3].name].id=='d')
print(checks..' helicopter ferry assertions passed')
'''
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'helicopter.lua'
    path.write_bytes(fixture+(ROOT/'rebuild/lua/helicopter_delivery.lua').read_bytes()+assertions)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
