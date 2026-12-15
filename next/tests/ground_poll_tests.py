"""Compare the existing and optimised capture/garrison polls with Lua fixtures."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
from ground_manager import optimize_poll
raw=(ROOT/'rebuild/lua/foundation.lua').read_bytes()
patched=optimize_poll(raw)


def section(source,start,end):
    a=source.index(start)
    return source[a:source.index(end,a)]


def module(source):
    return (section(source,b'function garrison.observe(r,now)',b'function garrison.poll(')+
            section(source,b'function territoryCapture.eligible(',b'function territoryCapture.claim(')+
            section(source,b'function territoryCapture.poll(',b'local outcomes={}'))

try: optimize_poll(patched)
except ValueError: pass
else: raise AssertionError('duplicate patch accepted')

fixture=b'''
local BLUE=2
local coalition={side={RED=1}}
local calls={blue=0,red=0,group=0}
local state={blue={},red={},failBlue=false,failRed=false}
local territoryMap={sites={{id=1,owner="red",kind="outpost"},{id=2,owner="neutral",kind="oil"},{id=3,owner="blue",kind="airbase"},{id=4,owner="red",kind="airbase"}}}
local territoryCapture={hold={},nextPoll=0,holdSeconds=20,nativeReady={}}
local garrison={sites={},lost={}}
function garrison.remaining(r) return #r.units end
function garrison.inside(s,p) return s.id==p.site end
function territoryCapture.ground(side)
    local k=side==BLUE and "blue" or "red"
    calls[k]=calls[k]+1
    if (side==BLUE and state.failBlue) or (side~=BLUE and state.failRed) then error("census failed") end
    return state[k]
end
function territoryCapture.claim(s) s.owner="blue";territoryCapture.hold[s.id]=nil;return true end
local Group={getByName=function(_) calls.group=calls.group+1;return nil end}
local function warn(_) end
local function log(_) end
'''
exports=b'''
return {poll=territoryCapture.poll,observe=garrison.observe,state=state,sites=territoryMap.sites,capture=territoryCapture,garrison=garrison,calls=calls}
'''
assertions=b'''
local checks=0
local function check(ok) checks=checks+1;assert(ok,"check "..checks) end
local function compare(now,players,mutate,blue,red,failBlue,failRed)
    for _,m in ipairs({old,new}) do
        m.state.blue=blue;m.state.red=red;m.state.failBlue=failBlue;m.state.failRed=failRed
    end
    local a,b=old.poll(players,now,mutate),new.poll(players,now,mutate)
    check(a==b)
    for i,s in ipairs(old.sites) do
        check(s.owner==new.sites[i].owner)
        local x,y=old.capture.hold[s.id],new.capture.hold[s.id]
        check((x==nil)==(y==nil))
        if x then check(x.since==y.since and x.last==y.last) end
    end
end
local players={pilot=true}
-- Empty census, friendly-held site, airbase not native-ready, defended site.
compare(0,players,true,{},{});check(new.calls.red==0)
compare(5,players,true,{{site=3}},{});check(new.calls.red==0)
compare(10,players,true,{{site=4}},{});check(new.calls.red==0)
for _,m in ipairs({old,new}) do m.garrison.sites[1]={phase="active",units={1}} end
compare(15,players,true,{{site=1}},{});check(new.calls.red==0)
for _,m in ipairs({old,new}) do m.garrison.sites[1]=nil end
compare(20,players,true,{{site=1}},{{site=1}});check(new.calls.red==1)
compare(25,players,true,{{site=1}},{})
compare(30,players,true,{{site=1}},{},false,true)
compare(35,players,true,{{site=1}},{})
compare(40,players,true,{{site=1}},{},true,false)
for t=45,65,5 do compare(t,players,false,{{site=1}},{});end
check(new.sites[1].owner=="red")
compare(70,players,true,{{site=1}},{});check(new.sites[1].owner=="blue")
compare(75,{},true,{{site=2}},{})
compare(80,players,true,{{site=2}},{});compare(81,players,true,{},{});compare(90,players,true,{{site=2}},{})
-- Randomised sequences, including failed reads, contested sites and empty pilots.
math.randomseed(26)
for i=1,300 do
    local blue,red={},{}
    for j=1,4 do
        if math.random(3)==1 then blue[#blue+1]={site=j} end
        if math.random(3)==1 then red[#red+1]={site=j} end
    end
    compare(100+i*5,math.random(5)==1 and {} or players,math.random(3)~=1,blue,red,math.random(20)==1,math.random(20)==1)
end
check(new.calls.red<old.calls.red)
for _,m in ipairs({old,new}) do
    local r={phase="spawning",started=100,name="fixture",expected={}}
    for t=100,109 do check(m.observe(r,t)==nil and r.phase=="spawning") end
    r.phase="retiring";r.retireAt=109;m.observe(r,110);check(r.phase=="dormant")
end
check(old.calls.group==11 and new.calls.group==1)
print(string.format("%d ground poll assertions passed; Red censuses %d -> %d; settling/retire lookups %d -> %d",checks,old.calls.red,new.calls.red,old.calls.group,new.calls.group))
'''
with tempfile.TemporaryDirectory() as d:
    lua=Path(d)/'poll.lua'
    lua.write_bytes(b'local old=(function()\n'+fixture+module(raw)+exports+b'end)()\nlocal new=(function()\n'+fixture+module(patched)+exports+b'end)()\n'+assertions)
    subprocess.run([sys.argv[1],str(lua)],check=True,timeout=30)
