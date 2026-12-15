"""Exercise real ramp methods and shared native boundary with mocked DCS objects."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
from aircraft_manager import optimize_observation
raw=(ROOT/'rebuild/lua/foundation.lua').read_bytes()
patched=optimize_observation(raw)
manager=(ROOT/'rebuild/lua/aircraft_manager.lua').read_bytes()

def section(source,start,end):
    a=source.index(start);return source[a:source.index(end,a)]

# Compile the actual changed methods, isolated from native mission setup.
geometry=section(patched,b'local radii=',b'local function rows(b)')
lifecycle=section(patched,b'local function retire(r,d,now)',b'local function roster(b)')
try: optimize_observation(patched)
except ValueError: pass
else: raise AssertionError('duplicate patch accepted')
fixture=b'''
local checks=0
local function check(ok) checks=checks+1;assert(ok,"check "..checks) end
local counts={unit=0,group=0,desc=0,destroy=0,clear=0}
local unit,group,record
local available=true
local Parking={}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
local BLUE=2
local Fleet={loss=function(r) r.state="lost" end}
local fleet={records={}}
local losses,retryAt={},{}
local rampDisabled=false
local function log(_) end
local function warn(_) end
local function failDisplay(r,why,isolated) r.fault=true;r.why=why;if not isolated then rampDisabled=true end end
local function clear() counts.clear=counts.clear+1;return true end
local Unit={Category={AIRPLANE=0,HELICOPTER=1},getByName=function(_) counts.unit=counts.unit+1;return unit end,
    getDescByName=function(kind) counts.desc=counts.desc+1;if available then return {category=kind=="AH-64D_BLK_II" and 1 or 0,fuelMassMax=500} end end}
local Group={getByName=function(_) counts.group=counts.group+1;return group end}
'''
assertions=b'''
for _=1,1000 do local s=spec("Su-25T");check(s.mode=="plane" and s.rad==12 and s.desc.fuelMassMax==500) end
check(counts.desc==1)
check(spec("C-130J-30").mode=="large" and spec("AH-64D_BLK_II").mode=="helicopter")
check(counts.desc==3)
available=false;check(spec("missing")==nil and spec("missing")==nil and counts.desc==5)
available=true;check(spec("missing").mode=="plane" and counts.desc==6)
check(spec(nil)==nil and counts.desc==6)
local function reset(phase)
    counts.unit,counts.group,counts.destroy,counts.clear=0,0,0,0
    rampDisabled=false
    record={id="AS-1",kind="Su-25T",state="available",display={name="plane",phase=phase,since=0,stand={id=1,x=0,y=0,z=0},rad=12,unitId=7,groupId=8}}
    fleet.records={record}
    group={isExist=function()return true end,getID=function()return 8 end,getName=function()return "plane-GROUP" end,
        getUnits=function()return {unit} end,destroy=function()check(record.display.phase=="retiring");counts.destroy=counts.destroy+1 end}
    unit={isExist=function()return true end,getID=function()return 7 end,getName=function()return "plane" end,getTypeName=function()return "Su-25T" end,
        getCoalition=function()return BLUE end,getGroup=function()return group end,getPlayerName=function()return nil end,
        getPoint=function()return {x=0,y=0,z=0} end,inAir=function()return false end,getVelocity=function()return {x=0,y=0,z=0} end,getLife=function()return 1 end}
end
reset("creating");check(not updateDisplays(2,{}));check(record.display.phase=="visible" and counts.unit==1 and counts.group==1 and counts.clear==1)
reset("creating");unit=nil;check(updateDisplays(2,{}) and not record.fault);check(counts.unit==1 and counts.group==1);updateDisplays(9,{});check(record.fault)
reset("creating");group=nil;updateDisplays(2,{});check(record.fault and counts.destroy==0)
reset("creating");unit.getCoalition=function()return 1 end;updateDisplays(2,{});check(record.fault and counts.clear==0)
reset("retiring");unit=nil;group=nil;check(not updateDisplays(2,{}) and not record.display);check(counts.unit==1 and counts.group==1)
reset("retiring");unit=nil;check(updateDisplays(2,{}) and record.display~=nil)
reset("visible");check(retire(record,record.display,2) and counts.destroy==1);check(counts.unit==1 and counts.group==1)
for _,mode in ipairs({"occupied","wrong_id","moving","formation","missing_id"}) do
    reset("visible")
    if mode=="occupied" then unit.getPlayerName=function()return "pilot" end
    elseif mode=="wrong_id" then unit.getID=function()return 99 end
    elseif mode=="moving" then unit.getVelocity=function()return {x=5,y=0,z=0} end
    elseif mode=="formation" then group.getUnits=function()return {unit,unit} end
    else record.display.unitId=nil end
    retire(record,record.display,2);check(record.fault and counts.destroy==0)
end
print(string.format("%d aircraft observation assertions passed; 1000 repeated model requests -> 1 descriptor lookup",checks))
'''
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'observation.lua'
    path.write_bytes(fixture+geometry+manager+b'\n'+lifecycle+assertions)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
