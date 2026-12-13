import ctypes as c,zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p];lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
L=lib.luaL_newstate();lib.luaL_openlibs(L)
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
 s=z.read('l10n/DEFAULT/crossfire_script.lua').decode(); helper=(root/'Tools/ParkedIdentity.lua').read_text();assert helper in s
 assert 'local callsign,tail=parkedIdentity(r.id)' in s and 'callsign=callsign,onboard_num=tail' in s
code=helper+"""
local seen={}
for i=1,1000 do
 local a,b=parkedIdentity(string.format('AS-%03d',i))
 assert(a[1]>=1 and a[1]<=8 and a[2]>=1 and a[2]<=9 and a[3]==1 and #b==3)
 if i<=72 then assert(not seen[a.name]);seen[a.name]=true end
 local d,e=parkedIdentity(string.format('AS-%03d',i));assert(d.name==a.name and e==b)
end
local a,b=parkedIdentity('AS-001');assert(a.name=='Enfield11' and b=='001')
"""
b=code.encode();rc=lib.luaL_loadbufferx(L,b,len(b),b'park-test',None)
if not rc:rc=lib.lua_pcallk(L,0,0,0,0,None)
if rc:raise RuntimeError(lib.lua_tolstring(L,-1,None).decode())
lib.lua_close(L);print('PASS: embedded parked aircraft identities, valid ranges, deterministic numbering and first 72 unique callsigns.')
