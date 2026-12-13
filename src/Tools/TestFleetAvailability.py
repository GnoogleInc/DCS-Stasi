"""Exercise the exact embedded fleet list function using mock network APIs."""
import ctypes as c, zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p];lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
L=lib.luaL_newstate();lib.luaL_openlibs(L)
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    source=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
    module=(root/'Tools/FleetAvailability.lua').read_text();assert module in source
    assert 'AS_TRACE.pcall("fleet availability refresh",fleetAvailability,now)' in source
code='''AS_TRACE={pcall=function(_,f,...)return pcall(f,...)end}
'''+module+'''
local records={a={type='Su-25T',base='Rayak',status='parked',available=true},b={type='Su-25T',base='Rayak',status='parked',available=true},c={type='F-16C_50',base='Rayak',status='occupied',available=true},d={type='AH-64D_BLK_II',base='Other',status='parked',available=false},e={type='C-130J-30',base='Second',status='parked',available=true}}
local ids={1,2,3,4,5};local players={{side=0,name='host',slot=''},{side=2,name='blue',slot='123'},{side=1,name='red',slot=''},{side=2,name='waiting',slot=0},{side=2,name='observer',slot='observer_blue_1'}}
local received={};local fail=false
net={get_player_list=function()return ids end,get_player_info=function(id)return players[id]end,send_chat_to=function(s,id)if fail then error('network fail')end;received[id]=received[id] or {};table.insert(received[id],s)end}
local update=makeFleetAvailability(function()return records end)
local function joined(id)return table.concat(received[id] or {},'\\n')end
update(0);assert(joined(1):find('Su%-25T x2'));assert(joined(1):find('C%-130J%-30 x1'));assert(not joined(1):find('F%-16'));assert(not joined(1):find('AH%-64'));assert(not received[2] and not received[3]);assert(received[4] and received[5]);local n=#received[1]
update(4);assert(#received[1]==n)
records.b.available=false;update(8);assert(#received[1]>n and joined(1):find('Su%-25T x1'))
players[1].side=2;players[1].slot='123';n=#received[1];update(12);update(60);assert(#received[1]==n)
players[1].side=0;update(64);assert(#received[1]>n)
ids={2,3};update(68);ids={1,2,3};records={};update(72);assert(joined(1):find('No aircraft currently available'))
local n=#received[1];fail=true;update(120);assert(#received[1]==n);fail=false;update(124);assert(#received[1]==n);update(152);assert(#received[1]>n)
net=nil;update(156)
'''
b=code.encode();rc=lib.luaL_loadbufferx(L,b,len(b),b'fleet-test',None)
if not rc:rc=lib.lua_pcallk(L,0,0,0,0,None)
if rc:raise RuntimeError(lib.lua_tolstring(L,-1,None).decode())
lib.lua_close(L)
print('PASS: exact embedded module; fleet counts, occupied/inaccessible exclusion, spectators, BLUE observers, RED exclusion, refresh, checkout, rejoin, empty stock, network failure/backoff.')
