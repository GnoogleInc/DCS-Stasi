"""Offline verification of the actual supplier spawn and monitor code. Uses Lua 5.4."""
from pathlib import Path
import ctypes as c, zipfile
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    script=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
start=script.index('local certified={}',script.index('-- A single sealed shipment per supplier'))
end=script.index('function A.dispatchImports',start)
source=script[start:end]
mock=(root/'Tools/SharedRuntime.lua').read_text()+'\n'+'AS_TRACE={call=function(_,f,...)return f(...)end,pcall=function(_,f,...)return pcall(f,...)end,method=function(_,o,m,...)return o[m](o,...)end,schedule=function(_,...)return timer.scheduleFunction(...)end,event=function(_,h)return world.addEventHandler(h)end,mark=function()end}\n'+r'''
local A={flights={},state={orders={}},requestSave=function()end}
local time=0
local calls,spawns={},{}
local controller={setCommand=function(_,v) assert(time>=60); calls[#calls+1]=v end}
local unit={isExist=function()return true end,getLife=function()return 100 end,getPoint=function()return {x=30000,y=3000,z=0} end,inAir=function()return true end,getVelocity=function()return {x=1,z=1}end}
local g={isExist=function()return true end,getUnit=function()return unit end,getController=function()assert(time>=60,'premature controller access');return controller end}
local b={getPoint=function()return {x=0,y=0,z=0}end,getID=function()return 1 end,getCoalition=function()return 2 end}
Airbase={getByName=function()return b end}; blue_airbase={airbase_name='HQ'}
scenario={resupply={blue_point={x=30000,y=3000,z=0}}}
timer={getTime=function()return time end};env={info=function()end,error=function(s)error(s)end};lfs=nil
country={id={CJTF_BLUE=1}};Group={Category={AIRPLANE=0},getByName=function()return g end}
coalition={side={BLUE=2},addGroup=function(_,_,data)spawns[#spawns+1]=data;return g end}
'''
checks=r'''
local function checkRoute(data,typ)
    assert(data.units[1].type==typ)
    local tasks=data.route.points[1].task.params.tasks
    assert(#tasks==2)
    for i,id in ipairs({'SetImmortal','SetInvisible'}) do
        assert(tasks[i].enabled and tasks[i].id=='WrappedAction' and tasks[i].number==i)
        assert(tasks[i].params.action.id==id and tasks[i].params.action.params.value==true)
    end
end
for _,typ in ipairs({'C-130','IL-76MD'}) do
    for _,mode in ipairs({'spawn','controller','land','roundtrip'}) do
        assert(spawn({id='DIAG_'..typ..mode,destination='HQ',transport=typ},0,{mode=mode,source=scenario.resupply.blue_point}))
        checkRoute(spawns[#spawns],typ)
    end
    local o={id=typ,destination='HQ',transport=typ,remaining=7200};A.state.orders[o.id]=o
    assert(spawn(o,0));checkRoute(spawns[#spawns],typ)
end
assert(#calls==0)
time=59;A.monitorImports(time);assert(#calls==0)
time=60;A.monitorImports(time);assert(#calls==4)
for _,v in ipairs(calls)do assert(v.params.value==true) end
time=70;A.monitorImports(time);assert(#calls==4)
print('PASS: both models, all diagnostic routes, normal spawn, delayed reinforcement, no premature controller access')
'''
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p];lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
L=lib.luaL_newstate();lib.luaL_openlibs(L);raw=(mock+source+checks).encode();rc=lib.luaL_loadbufferx(L,raw,len(raw),b'protection',None) or lib.lua_pcallk(L,0,0,0,0,None)
if rc:raise RuntimeError(lib.lua_tolstring(L,-1,None).decode())
lib.lua_close(L)
