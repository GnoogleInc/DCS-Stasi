"""Run real trace code with a simulated timer/event engine and real disk."""
import ctypes as c, tempfile, zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p];lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
L=lib.luaL_newstate();lib.luaL_openlibs(L)
def run(code,execute=True):
    b=code.encode() if isinstance(code,str) else code
    rc=lib.luaL_loadbufferx(L,b,len(b),b'trace-test',None)
    if not rc and execute:rc=lib.lua_pcallk(L,0,0,0,0,None)
    if rc:raise RuntimeError(lib.lua_tolstring(L,-1,None).decode())
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    assert z.testzip() is None
    for name in z.namelist():
        if name.endswith('.lua'):run(z.read(name),False)
with tempfile.TemporaryDirectory() as tmp:
    folder=Path(tmp)/'AntistasiCommander031i';folder.mkdir()
    run(f'''now=132.1
    lfs={{writedir=function()return {tmp!r}end,attributes=function()return 'directory'end}}
    timer={{getTime=function()return now end,scheduleFunction=function(f,a,t)cb=f;arg=a;return 7 end}}
    env={{warning=function(m)error(m)end}}
    world={{addEventHandler=function(h)registered=h end}}
    local native=io.open
    io.open=function(p,m)local f,e=native(p,m);if not f then return nil,e end;return {{write=function(_,s)f:write(s)end,close=function()f:close()end}}end
    '''+(root/'Tools/CrashTrace.lua').read_text()+'''
    local T=AS_TRACE
    local function nested(x) return T.call('inner',function(a)return a,nil,3 end,x) end
    local a,b,c=T.call('outer',nested,42);assert(a==42 and b==nil and c==3)
    local ok,err=T.pcall('expected error',function()error('bad input')end);assert(not ok and err:find('bad input'))
    local handler={onEvent=function(self,e)assert(self==registered);return e.id end};T.event('handler',handler);assert(registered==handler and handler:onEvent({id=4})==4)
    assert(T.schedule('test callback',function(a,t)assert(a=='arg');return t+2 end,'arg',132.1)==7);assert(cb(arg,132.1)==134.1)
    T.mark('MARK','bridge session','test-session')
    ''')
    lines=(folder/'CrashTrace.log').read_text().splitlines();assert len(lines)==12,lines
    assert 'BEGIN | outer' in lines[1] and 'BEGIN | inner' in lines[2] and 'END | inner' in lines[3] and 'END | outer' in lines[4]
    assert any('ERROR | expected error' in x for x in lines)
    assert lines[-1].endswith('bridge session | test-session')
lib.lua_close(L)
print('PASS: both embedded Lua scripts compile; real flushed traces, nested calls, nil return values, errors, original handler identity, timer rescheduling and session marker.')
