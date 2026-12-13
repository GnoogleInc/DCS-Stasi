"""Exercise actual concurrent diagnostics and ground timeouts with mocked DCS APIs."""
from pathlib import Path
import ctypes as c, zipfile
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
a=s.index('local certified={}',s.index('-- A single sealed shipment per supplier'))
b=s.index('\nfunction A.awaitingInbound()',a)
mock=(root/'Tools/SharedRuntime.lua').read_text()+'\n'+'AS_TRACE={call=function(_,f,...)return f(...)end,pcall=function(_,f,...)return pcall(f,...)end,method=function(_,o,m,...)return o[m](o,...)end,schedule=function(_,...)return timer.scheduleFunction(...)end,event=function(_,h)return world.addEventHandler(h)end,mark=function()end}\n'+r'''
local now=0
local groups,spawned,logs,scheduled,handlers,commands={},{},{},{},{},{}
local A={ready=true,flights={},state={orders={}},directBridgeActive=true,directSession=string.rep('a',32),requestSave=function()end}
local credits=0
A.applyDelivery=function()credits=credits+1;return true end
local function vec(x,y,z)return{x=x,y=y,z=z}end
local base={getName=function()return 'HQ'end,getPoint=function()return vec(0,0,0)end,getID=function()return 1 end,getCoalition=function()return 2 end,getParking=function()return{{Term_Type=104,vTerminalPos=vec(100,0,100)}}end}
Airbase={getByName=function()return base end};blue_airbase={airbase_name='HQ',side=2}
scenario={resupply={blue_point=vec(-30000,3000,0)}}
land={getHeight=function()return 0 end};Unit={getDescByName=function()return{}end}
local ctrl={setCommand=function()end}
Group={Category={AIRPLANE=0},getByName=function(n)return groups[n]end}
country={id={CJTF_BLUE=1}}
coalition={side={BLUE=2},addGroup=function(_,_,data)
    local u={air=true,p=vec(data.units[1].x,data.units[1].alt,data.units[1].y),v=vec(155,0,0),isExist=function(self)return self.live~=false end,getLife=function()return 100 end,getPoint=function(self)return self.p end,inAir=function(self)return self.air end,getVelocity=function(self)return self.v end,getName=function()return data.units[1].name end}
    local g={u=u,live=true,data=data,isExist=function(self)return self.live end,getUnit=function(self)return self.u end,getController=function()return ctrl end,destroy=function(self)self.live=false;self.u.live=false end}
    groups[data.name]=g;spawned[#spawned+1]=g;return g
end}
world={event={S_EVENT_LAND=1,S_EVENT_CRASH=2,S_EVENT_DEAD=3,S_EVENT_UNIT_LOST=4},addEventHandler=function(h)handlers[#handlers+1]=h end,removeEventHandler=function(h)for i,x in ipairs(handlers)do if x==h then table.remove(handlers,i);return end end end}
trigger={action={outTextForCoalition=function()end}}
missionCommands={addSubMenuForCoalition=function()return{}end,addCommandForCoalition=function(_,name,_,f)commands[name]=f end}
timer={getTime=function()return now end,scheduleFunction=function(f)scheduled[#scheduled+1]=f end}
env={info=function(s)logs[#logs+1]=s end,error=function(s)error(s)end}
lfs={writedir=function()return '/mock/'end}
io={open=function()return{read=function()return A.directSession end,write=function()end,close=function()end}end}
'''
checks=r'''
local function tick(n)now=n;step(nil,n)end
local function landed(t)
    local g=groups[t.name];g.u.air=false;g.u.p=vec(100,0,100);g.u.v=vec(0,0,0)
    for _,h in ipairs(handlers)do h:onEvent({id=1,initiator=g.u,place=base})end
end
-- Production startup: only the menu installer, no periodic test work or event handler.
assert(not suite.running and not A.flightTestActive and #scheduled==1 and #handlers==0)
now=5;scheduled[1](nil,now)
assert(#scheduled==1 and #handlers==0 and #spawned==0 and not A.flightTestActive)
assert(commands['Manual diagnostics status'] and not commands['Cancel automatic suite'])
-- Ordinary purchase is dispatched without certification; no automatic test aircraft.
local order={id='normal',destination='HQ',transport='C-130',sku='truck',quantity=1,status='queued',remaining=7200}
A.state.orders[order.id]=order;A.dispatchImports(false)
assert(order.status=='in_transit' and A.flights.normal and #spawned==1 and #handlers==0)
commands['2 - Spawn only']();assert(#spawned==1 and #handlers==0,'supplier active must prevent test')
A.flights={};A.state.orders={};groups={};spawned={}
-- Explicit manual flight schedules only its own observation/cleanup work.
now=10;commands['2 - Spawn only']()
assert(A.flightTestActive and #spawned==1 and #scheduled==2 and #handlers==1 and not suite.running)
now=70;assert(scheduled[2](nil,now)==72);assert(not next(tests) and next(retired))
now=90;assert(scheduled[2](nil,now)==nil);assert(not A.flightTestActive and #handlers==0 and not diagnosticScheduled)
-- Historical parallel suite is exercised explicitly offline, never enabled by production startup.
groups={};spawned={};seq=0;suite={running=true,phase='waiting',index=0,results={},pass=0,fail=0};A.flightTestActive=true
 diagnosticHandler={onEvent=diagnosticEvent};world.addEventHandler(diagnosticHandler);diagnosticScheduled=true
print('PASS: startup has no automatic test aircraft, diagnostic scheduler or event handler; supplier dispatch unblocked; manual flight lazy activation and cleanup')
tick(0);assert(suite.phase=='baseline');assert(#spawned==0)
for n=300,328,4 do tick(n)end
assert(count(tests)==8 and #spawned==8 and suite.index==8,'all eight tests must overlap')
local locations={}
for _,g in ipairs(spawned)do local k=tostring(g.u.p.x)..','..tostring(g.u.p.z);assert(not locations[k]);locations[k]=true end
for n=330,400,2 do tick(n)end
assert(count(tests)==4,'spawn/controller should complete independently')
for _,t in pairs(tests)do landed(t)end
tick(402);tick(422)
assert(count(tests)==2,'land tests require 20s confirmed stand')
for _,t in pairs(tests)do local g=groups[t.name];g.u.air=true;g.u.p=t.exit;g.u.v=vec(155,0,0)end
tick(424);tick(446)
assert(not suite.running and not A.flightTestActive and suite.pass==10 and suite.fail==0)
assert(certified[key('C-130','HQ')] and certified[key('IL-76MD','HQ')])
assert(credits==0,'test flights must not credit cargo')
local function ordinary(id)
    local o={id=id,destination='HQ',transport='C-130',sku='truck',quantity=1,remaining=7200}
    A.state.orders[id]=o;assert(spawn(o,0));local f=A.flights[id];local g=groups[f.name];return o,f,g
end
-- Park timeout: no cargo credited, stand not reached, group retired.
local o,f,g=ordinary('parking-fail');now=510;g.u.air=false;g.u.p=vec(500,0,500);g.u.v=vec(0,0,0)
A.importEvent({id=1,initiator=g.u,place=base});observe(o,f,now);now=1111;observe(o,f,now)
assert(o.status=='lost' and credits==0 and not g.live and not A.flights[o.id])
-- Unload once, then fail to depart; delivered cargo remains credited.
local o2,f2,g2=ordinary('departure-fail');now=1180;g2.u.air=false;g2.u.p=vec(100,0,100);g2.u.v=vec(0,0,0)
A.importEvent({id=1,initiator=g2.u,place=base});observe(o2,f2,now);now=1200;observe(o2,f2,now)
assert(o2.credited and credits==1 and o2.status=='departing');now=1801;observe(o2,f2,now)
assert(o2.status=='delivered' and credits==1 and not g2.live and not A.flights[o2.id])
print('PASS: all eight concurrent flights, unique spawn positions, 10 results, stand verification, no test cargo, parking timeout, departure timeout and credited cargo retained')
-- Restore a native parked supplier without a replayed landing event.
local o3,f3,g3=ordinary('restore-park');now=1900;g3.u.air=false;g3.u.p=vec(100,0,100);g3.u.v=vec(0,0,0);o3.status='unloading';A.flights={};A.restoreImports();f3=A.flights[o3.id]
assert(f3.restored and not f3.landed);now=1960;observe(o3,f3,now);assert(f3.landed and not o3.credited);now=1980;observe(o3,f3,now);assert(o3.credited and credits==2 and o3.status=='departing')
now=2581;observe(o3,f3,now);assert(o3.status=='delivered' and credits==2)
-- Uncertain receipt is not reported as delivered or lost, including after aircraft departure.
local o4,f4,g4=ordinary('review');now=2650;g4.u.air=false;g4.u.p=vec(100,0,100);g4.u.v=vec(0,0,0)
A.applyDelivery=function()return nil,'review'end;A.importEvent({id=1,initiator=g4.u,place=base});observe(o4,f4,now);now=2670;observe(o4,f4,now);assert(o4.deliveryReview and not o4.credited and o4.status=='departing')
now=3271;observe(o4,f4,now);assert(o4.status=='review' and not A.flights[o4.id])
print('PASS: native parked-supplier restore without landing event; uncertain receipt remains review after aircraft retirement.')

'''
lib=c.CDLL('liblua5.4.so.0');lib.luaL_newstate.restype=c.c_void_p
lib.luaL_openlibs.argtypes=[c.c_void_p];lib.lua_close.argtypes=[c.c_void_p];lib.luaL_loadbufferx.argtypes=[c.c_void_p,c.c_char_p,c.c_size_t,c.c_char_p,c.c_char_p];lib.lua_pcallk.argtypes=[c.c_void_p,c.c_int,c.c_int,c.c_int,c.c_longlong,c.c_void_p];lib.lua_tolstring.argtypes=[c.c_void_p,c.c_int,c.c_void_p];lib.lua_tolstring.restype=c.c_char_p
L=lib.luaL_newstate();lib.luaL_openlibs(L);raw=(mock+s[a:b]+checks).encode();rc=lib.luaL_loadbufferx(L,raw,len(raw),b'parallel',None) or lib.lua_pcallk(L,0,0,0,0,None)
if rc:raise RuntimeError(lib.lua_tolstring(L,-1,None).decode())
lib.lua_close(L)
