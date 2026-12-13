"""Portable smoke test. Linux Lua 5.4 shared library required for Lua test."""
from pathlib import Path
import ctypes as c,sys,tempfile,zipfile,os,json
root=Path(__file__).resolve().parents[1];sys.path.insert(0,str(root/'Commander'))
import CommanderServer as C,LaunchCampaign as L
original=b"sanitizeModule('os')\r\n--sanitizeModule('io')\r\n--sanitizeModule('lfs')\r\n"
assert L.configuration(L.configuration(original,True),False)==original.replace(b'--',b'')
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
for name in ['luaL_openlibs','lua_close']:getattr(lib,name).argtypes=[c.c_void_p]
lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
state=lib.luaL_newstate();lib.luaL_openlibs(state)
def run(code,execute=True):
    b=code.encode() if isinstance(code,str) else code
    rc=lib.luaL_loadbufferx(state,b,len(b),b'test',None)
    if not rc and execute:rc=lib.lua_pcallk(state,0,0,0,0,None)
    if rc:raise RuntimeError(lib.lua_tolstring(state,-1,None).decode())
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    assert z.testzip() is None
    script=z.read('l10n/DEFAULT/crossfire_script.lua').decode();run(script,False)
    assert 'function A.definitionPage' not in script
    start=script.index('local function copy(x,seen)',script.index('Anti.quick=true'));end=script.index('local function journal(now)',start);projection=script[start:end]
with tempfile.TemporaryDirectory() as tmp:
    base=Path(tmp);folder=base/'AntistasiCommander031i';folder.mkdir();(folder/'Orders').mkdir();C.SAVES=folder;C.INBOX=folder/'Orders';C.publish_heartbeat()
    run((root/'Tools/SharedRuntime.lua').read_text()+'\n'+'AS_TRACE={call=function(_,f,...)return f(...)end,pcall=function(_,f,...)return pcall(f,...)end,method=function(_,o,m,...)return o[m](o,...)end,schedule=function(_,...)return timer.scheduleFunction(...)end,event=function(_,h)return world.addEventHandler(h)end,mark=function()end}\n'+f'''local base={str(base)!r}
    local dirs={{[base..'/AntistasiCommander031i']=true,[base..'/AntistasiCommander031i/Orders']=true}}
    lfs={{writedir=function()return base end,attributes=function(p)assert(not p:match('/$'));return dirs[p] and 'directory' end,mkdir=function(p)error('Unexpected mkdir')end,dir=function(p)local i=0;return function()i=i+1;return (orderNames or {{}})[i]end end}}
    env={{info=function()end,warning=function(s)error(s)end}};timer={{getTime=function()return now or 0 end,scheduleFunction=function(fn)callback=fn end}}
    Anti={{ready=true,state={{orders={{}},cash=250000,hq='Rayak',commandVersion=11}},liveMap=function()return {{}} end,market=function()return {{}} end,runOrder=function(o,q)o.status='queued' end}}
    zones={{{{name='Rayak',side=2,zone_type='AIRBASE',airbase_name='Rayak'}}}};ctld={{placed_assets={{}}}};coalition={{side={{BLUE=2}}}};scenario={{red_airbase='Other'}}
    do local A=Anti
    {projection}
    end
    local native=io.open
    io.open=function(p,m)local f,e=native(p,m);if not f then return nil,e end;return {{read=function(_,n)return f:read(n)end,write=function(_,s)local r,e=f:write(s);if not r then return r,e end end,close=function()f:close()end}}end
    { (root/'Tools'/'DirectBridge.lua').read_text() }
    now=.1;callback(nil,now)''')
    assert C.read_snapshot()[1]=='offline';C.publish_heartbeat();run('now=2.2;callback(nil,now)');data,err=C.read_snapshot();assert not err and data['units']==[],data
    oid=C.queue_order('truck',1,campaign=data['antistasi']['campaign']);run(f"orderNames={{'{oid}.json'}};now=2.7;callback(nil,now)");data,err=C.read_snapshot();assert not err and data['antistasi']['orders'][oid]['status']=='queued';C.snapshot();assert not (folder/'Orders'/(oid+'.json')).exists()
    C.publish_heartbeat()
    run('Anti.liveMap=function()error("map unavailable")end; now=15;callback(nil,now)')
    data,err=C.read_snapshot()
    assert not err and data['units'] is None and C.snapshot()['feed'] is None
lib.lua_close(state)
print('PASS: sandbox normalization, Lua syntax, no definition exporter, real disk heartbeat, snapshot and order acknowledgement with void write/close returns.')
