"""Development only: derive immutable indexes from trusted packaged mission Lua.
Requires Lua 5.4 shared library on Linux, or lua5.4/lua on PATH. Never run at host startup.
The generated data is embedded in crossfire_script.lua; no DCS access required.
"""
import argparse, ctypes as c, ctypes.util, hashlib, json, shutil, subprocess, tempfile, zipfile
from pathlib import Path

START='-- AS_STATIC_DATA_BEGIN\n'; END='-- AS_STATIC_DATA_END\n'
def cut(s,a,b):
    return s[s.index(a):s.index(b,s.index(a)+len(a))]
def run_lua(code):
    exe=shutil.which('lua5.4') or shutil.which('lua')
    if exe:
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'build.lua';p.write_text(code,encoding='utf-8')
            return subprocess.check_output([exe,str(p)],text=True,encoding='utf-8')
    lib=c.CDLL(ctypes.util.find_library('lua5.4') or 'liblua5.4.so.0')
    lib.luaL_newstate.restype=c.c_void_p;lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p]
    lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
    L=lib.luaL_newstate();lib.luaL_openlibs(L)
    try:
        b=code.encode();rc=lib.luaL_loadbufferx(L,b,len(b),b'build',None)
        if not rc:rc=lib.lua_pcallk(L,0,1,0,0,None)
        result=lib.lua_tolstring(L,-1,None)
        if rc:raise RuntimeError(result.decode() if result else 'Lua failure')
        return result.decode()
    finally:lib.lua_close(L)

def generate(mission,script):
    if START in script:script=script[:script.index(START)]+script[script.index(END)+len(END):]
    # Evaluate only declarative definitions and pure helpers, not mission startup.
    enums=cut(script,'Airbases = {','MissionLogger = mist.Logger')
    config=cut(script,'Config = {','--**UTILS**--')
    stocks=cut(script,'Stocks = {}','--**CTLD**--')
    warehouse=cut(script,'    WarehouseManager.EquipmentNonAircraftStockTypes = {','    function WarehouseManager:addLiquids(')
    role=cut(script,'    function WarehouseManager:classifyAircraftRole(dcs_type)','    ---@param stock_type StockTypes')
    # Preserve the original role classifier as build input after runtime replacement.
    if 'AS_STATIC_DATA.roles' in role:
        role=(Path(__file__).with_name('LegacyAircraftRole.lua')).read_text(encoding='utf-8')
    validate=cut(script,'    local function isLogisticsAssetUsed(asset_key)','    ---@return boolean ok true when every referenced group was found')
    body='''coalition={side={NEUTRAL=0,RED=1,BLUE=2}}
env={error=function() end}
country={id={USA=2,UK=4,FRANCE=5,GERMANY=6,ITALY=20,RUSSIA=0}}
utils={tableContains=function(t,v)for _,x in pairs(t) do if x==v then return true end end return false end}
WarehouseManager={}
'''+enums+config+stocks+warehouse+role+validate+'\n'+mission+'''
local result={roles={},stock={},zones={},templates={},validated={},stats={}}
for _,name in pairs(Stocks.Aircraft) do result.roles[name]=WarehouseManager:classifyAircraftRole(name) end
for _,st in pairs(StockTypes) do
    local allowed={};for _,v in ipairs(weaponStockTypesFor(st)) do allowed[v]=true end
    local rows={}
    for id,rec in pairs(Stocks.EquipmentData) do
        local types=rec.stock_types or (type(rec.stock_type)=='table' and rec.stock_type or {rec.stock_type})
        for _,kind in ipairs(types) do
            if allowed[kind] and isWarehouseTrackable(id) then
                local qty=type(rec.base_qty)=='number' and rec.base_qty or (type(rec.base_qty)=='table' and (rec.base_qty[kind] or 0) or Stocks.EquipmentDataDefault.base_qty or 6)
                rows[#rows+1]={id,qty};break
            end
        end
    end
    table.sort(rows,function(a,b)return a[1]<b[1]end)
    result.stock[st]=rows
end
for i,z in ipairs(mission.triggers.zones) do if not result.zones[z.name] then result.zones[z.name]=i end end
for coalitionKey,coal in pairs(mission.coalition) do
 if type(coal)=='table' and coal.country then
  for ci,country in pairs(coal.country) do
   if type(country)=='table' then for catKey,cat in pairs(country) do
    if type(cat)=='table' and cat.group then for gi,g in pairs(cat.group) do
     if g.lateActivation and g.name then
      assert(not result.templates[g.name], 'Duplicate late template '..g.name)
      result.templates[g.name]={coalitionKey,ci,catKey,gi,g.units and g.units[1] and g.units[1].type or false}
     end
    end end
   end end
  end
 end
end
local missing={}
for _,ref in ipairs(collectCommonAssetTemplateRefs()) do
 if result.templates[ref.name] then result.validated[ref.name]=true else missing[#missing+1]=ref.name end
end
table.sort(missing)
result.missing=missing
local function count(t)local n=0;for _ in pairs(t)do n=n+1 end;return n end
result.stats={roles=count(result.roles),zones=count(result.zones),templates=count(result.templates),validated=count(result.validated),stockRows=0,stockTypes=count(result.stock)}
for _,rows in pairs(result.stock) do result.stats.stockRows=result.stats.stockRows+#rows end
local function serialize(v)
 local k=type(v)
 if k=='string' then return string.format('%q',v) elseif k=='number' or k=='boolean' then return tostring(v) end
 assert(k=='table',k);local keys={};for key in pairs(v)do keys[#keys+1]=key end
 table.sort(keys,function(a,b) if type(a)==type(b)then return a<b end return type(a)<type(b)end)
 local out={'{'};for _,key in ipairs(keys)do out[#out+1]='['..serialize(key)..']='..serialize(v[key])..',' end;out[#out+1]='}';return table.concat(out)
end
local output='AS_STATIC_DATA = '..serialize(result)..'\\n'
'''
    # Executable Lua prints; shared library returns. Both supported.
    body += "if arg then io.write(output) end\nreturn output\n"
    return run_lua(body)

def main():
    p=argparse.ArgumentParser();p.add_argument('miz',type=Path);p.add_argument('--output',type=Path,required=True);p.add_argument('--rebuilt-miz',type=Path,help='Write a new archive with refreshed embedded data');a=p.parse_args()
    with zipfile.ZipFile(a.miz) as z:
        script=z.read('l10n/DEFAULT/crossfire_script.lua').decode();mission=z.read('mission').decode()
    data=generate(mission,script)
    a.output.write_text(data,encoding='utf-8')
    print('Generated static data:',a.output, 'bytes:',len(data.encode()))
    if a.rebuilt_miz:
        if a.rebuilt_miz.resolve()==a.miz.resolve():raise ValueError('Use a different output mission; original is never overwritten')
        if '["missing"]={}' not in data:raise ValueError('Missing default template(s); fix mission before packaging')
        if START not in script or END not in script:raise ValueError('Input mission lacks static-data integration')
        updated=script[:script.index(START)]+START+data+END+script[script.index(END)+len(END):]
        with zipfile.ZipFile(a.miz) as original,zipfile.ZipFile(a.rebuilt_miz,'x',compression=zipfile.ZIP_DEFLATED) as out:
            for member in original.infolist():
                out.writestr(member,updated.encode() if member.filename=='l10n/DEFAULT/crossfire_script.lua' else original.read(member.filename))
        print('Rebuilt mission:',a.rebuilt_miz)
        print('Refresh StaticDataManifest.json and run offline regression tests before release.')
if __name__=='__main__':main()
