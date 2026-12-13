"""Offline parity checks of build-time data against the original Lua logic."""
import hashlib,json,zipfile
from pathlib import Path
from BuildStaticData import cut,generate,run_lua,START,END
root=Path(__file__).resolve().parents[1];tools=root/'Tools'
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    assert z.testzip() is None
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode();mission=z.read('mission').decode()
data=generate(mission,s)
assert data==s.split(START,1)[1].split(END,1)[0]==(tools/'StaticData.lua').read_text()
manifest=json.loads((tools/'StaticDataManifest.json').read_text())
assert hashlib.sha256(mission.encode()).hexdigest()==manifest['mission_sha256']
assert hashlib.sha256(s.encode()).hexdigest()==manifest['crossfire_sha256']
assert hashlib.sha256(data.encode()).hexdigest()==manifest['embedded_data_sha256']
setup='''coalition={side={NEUTRAL=0,RED=1,BLUE=2}}
country={id={USA=2,UK=4,FRANCE=5,GERMANY=6,ITALY=20,RUSSIA=0}}
env={error=function()end}
utils={tableContains=function(t,v)for _,x in pairs(t)do if x==v then return true end end return false end}
WarehouseManager={}; UnitHandler={}; ZoneHandler={}
MissionLogger={info=function()end,error=function()end}
'''
setup+=cut(s,'Airbases = {','MissionLogger = mist.Logger')+cut(s,'Config = {','--**UTILS**--')+cut(s,'Stocks = {}','--**CTLD**--')+cut(s,'    WarehouseManager.EquipmentNonAircraftStockTypes = {','    function WarehouseManager:addLiquids(')+data
setup+=(tools/'LegacyAircraftRole.lua').read_text()+'\nlocal oldRole=WarehouseManager.classifyAircraftRole\n'+cut(s,'    function WarehouseManager:classifyAircraftRole(dcs_type)','    ---@param stock_type StockTypes')
setup+=cut(s,'    function WarehouseManager:generateStockLegacy(stock_type, side)','    ---@param stock_type StockTypes')
# The legacy function has annotations before the optimized one only in the original source; include through next function.
if 'function WarehouseManager:generateStock(stock_type, side)' not in setup:
    setup+=cut(s,'    function WarehouseManager:generateStock(stock_type, side)','    ---@param stock_type StockTypes')
setup+=cut(s,'    local function getLateActivatedGroupNames()','    ---@param zone ZoneHandler\n    ---@param restock boolean')
setup+=cut(s,'    function ZoneHandler.findZoneInWorld(zone_name)','    ---@param addtional_text')+mission
setup+='''
env.mission=mission
assert(#AS_STATIC_DATA.missing==0)
for _,id in pairs(Stocks.Aircraft)do assert(oldRole(WarehouseManager,id)==WarehouseManager:classifyAircraftRole(id),id)end
assert(WarehouseManager:classifyAircraftRole('unknown-type')==oldRole(WarehouseManager,'unknown-type'))
local calls=0
local function equal(a,b)
 for k,v in pairs(a)do assert(b[k]==v,'missing or unequal '..tostring(k)..' '..tostring(v)..' '..tostring(b[k]))end
 for k,v in pairs(b)do assert(a[k]==v,'unexpected '..tostring(k))end
end
-- Test every stock category, every side and four deterministic points in jitter range,
-- using both default era filtering and a synthetic restrictive filter.
for mode=1,2 do
 if mode==2 then EraSystem.getEnabledWeapons=function(side)local set={};for id in pairs(Stocks.EquipmentData)do if #id%3==side then set[id]=true end end;return set end end
 for _,side in ipairs({0,1,2})do for _,st in pairs(StockTypes)do
  for _,r in ipairs({0,0.25,0.5,0.999999})do
   math.random=function()return r end
   equal(WarehouseManager:generateStockLegacy(st,side),WarehouseManager:generateStock(st,side));calls=calls+1
  end
 end end
end
local messages={};MissionLogger.info=function(_,m)messages[#messages+1]=m end
assert(UnitHandler.validateGroupTemplates());assert(messages[#messages]:find('registry verified'))
-- Reorder a template location; fallback must still validate using the old scan.
local name=next(AS_STATIC_DATA.validated);local p=AS_STATIC_DATA.templates[name];local group=mission.coalition[p[1]].country[p[2]][p[3]].group
local old=group[p[4]];group[p[4]]=nil;group[999999]=old
assert(UnitHandler.validateGroupTemplates());assert(messages[#messages]:find('validation passed'))
group[999999]=nil;assert(not UnitHandler.validateGroupTemplates());group[p[4]]=old
land={getHeight=function(v)return 123 end}
for i,z in ipairs(mission.triggers.zones)do
 local o=ZoneHandler.findZoneInWorld(z.name);assert(o and o.id==AS_STATIC_DATA.zones[z.name]);local first=mission.triggers.zones[o.id]
 assert(o.point.x==first.x and o.point.z==first.y and o.point.y==123 and o.type==first.type and o.radius==first.radius)
end
assert(ZoneHandler.findZoneInWorld('unknown-zone')==nil)
-- Simulated mission edit: move a zone to a different index, check lookup fallback.
local a,b=mission.triggers.zones[1],mission.triggers.zones[2];mission.triggers.zones[1],mission.triggers.zones[2]=b,a
assert(ZoneHandler.findZoneInWorld(a.name).id==2)
local output='PASS: '..calls..' stock parity cases, all aircraft roles, all zones, template validation and stale-index fallback, reproducible build data and manifest.'
if arg then io.write(output)end;return output
'''
print(run_lua(setup))
