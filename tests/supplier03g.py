"""Run the packaged supplier tracker with simulated DCS events and handles."""
from pathlib import Path
import subprocess, tempfile, zipfile

mission=Path(__file__).resolve().parents[1]/'releases/DCS_Stasi_Foundation_05b.miz'
with zipfile.ZipFile(mission) as z:
    src=z.read('l10n/DEFAULT/foundation.lua').decode()
lua="""
assert(loadfile('full.lua'))
local E={S_EVENT_LAND=1,S_EVENT_RUNWAY_TOUCH=2,S_EVENT_CRASH=3,S_EVENT_DEAD=4}
local callback
world={addEventHandler=function(c) callback=c end}
local function log() end
local function warn(e) error(e) end
local function distance(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end
""" +src[src.index('-- Host debug controls'):src.index('-- Data-only transport.')]+"""
local x,terminal,runway=1,6,500
local absent,life,speed,removed=false,100,40,false
local u={getName=function()return 'test_1' end,getID=function()return 1 end,
 isExist=function()return true end,getLife=function()return life end,
 getPlayerName=function()return nil end,inAir=function()return false end,
 getPoint=function()return {x=x,z=2} end,getVelocity=function()return {x=speed,z=0} end}
local g={isExist=u.isExist,getUnit=function()return u end,getID=function()return 8 end,
 destroy=function() removed=true end}
Group={getByName=function() if not absent and not removed then return g end end}
local b={getName=function()return "Rayak" end,getRunways=function()
 if not runway then return {} end
 return {{position={x=runway,z=2},course=-math.pi/2,length=3000,width=45}} end,getParking=function()
 return {{Term_Type=104,Term_Index=terminal,vTerminalPos={x=1,z=2}}} end}
local f
local function reset()
 f={name='test',kind='C-130J-30',id='id',started=0,deadline=1800,state='inbound'}
 debugFlights.test=f
 absent=false;life=100;removed=false;speed=40
end
local function event(id)callback:onEvent({id=id,initiator=u,place=b}) end
local function check(t,state)
 debugPoll(b,t,true,false)
 assert(f.state==state,t..' '..f.state..' expected '..state)
end
reset()
event(2);check(60,'touchdown')
absent=true;check(62,'touchdown_rechecking')
event(1);check(64,'landed_rechecking');check(120,'landed_rechecking')
assert(not removed and not f.finished)
absent=false;check(126,'taxiing')
life=0;check(128,'checking_condition')
life=100;speed=0;check(130,'parked')
absent=true;check(148,'landed_rechecking')
absent=false;check(150,'parked');check(168,'parked')
assert(not removed)
check(170,'retiring');assert(removed);event(4);check(172,'complete')
reset();event(3);check(60,'lost')
reset();life=0;check(60,'checking_condition');check(66,'lost')
reset();absent=true;check(60,'rechecking');check(120,'tracking_unconfirmed')
reset();event(2);speed=0;check(60,'touchdown');check(100,'touchdown');assert(not removed)
reset();event(2);check(60,'touchdown');event(1);check(76,'taxiing')
absent=true;check(82,'landed_rechecking');check(142,'review')
assert(f.finished and not removed and not arrivalActive() and outcomes.id=='review')
reset();event(1);event(4);check(60,'review')
reset();event(1);speed=0;runway=nil;check(60,'taxiing');check(90,'taxiing')
runway=1;check(92,'taxiing');check(116,'taxiing');assert(not removed)
x=55;check(118,'taxiing');check(140,'taxiing');assert(not removed)
reset();event(1);speed=0;runway=500;x=1;check(60,'parked')
terminal=7;check(78,'parked');x=5;check(96,'parked');check(114,'parked')
assert(not removed);check(116,'retiring');check(118,'complete')
print('Supplier tracking checks passed')
"""
with tempfile.TemporaryDirectory() as d:
    Path(d,'full.lua').write_text(src,encoding='utf8')
    Path(d,'test.lua').write_text(lua,encoding='utf8')
    subprocess.run(['texlua','test.lua'],cwd=d,check=True)
