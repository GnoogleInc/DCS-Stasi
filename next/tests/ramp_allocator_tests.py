"""Compare old and optimised parking selection in Lua; no DCS required."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
from aircraft_manager import optimize_parking

raw=(ROOT/'rebuild'/'lua'/'foundation.lua').read_bytes()
patched=optimize_parking(raw)


def allocator(source):
    start=source.index(b'local Parking={}\n')
    end=source.index(b'-- Rayak fleet integration:',start)
    return source[start:end]+b'\nreturn Parking\n'


assert b'Parking.hasWaiting(fleet.records) and not arrivalActive(b)' in patched
assert raw.count(b'local list,keep,reserved=reserve(b)')==patched.count(b'local list,keep,reserved=reserve(b)')
for invalid in (patched,raw.replace(b'function Parking.reserve(rows,blocks,clear)',b'')):
    try: optimize_parking(invalid)
    except ValueError: pass
    else: raise AssertionError('changed anchors accepted')

fixture=b'''
local checks=0
local function check(ok) checks=checks+1;assert(ok,"check "..checks) end
local function id(s) return s and s.id end
local function compare(rows,blocks,mode,rad,excluded,preferred,deny)
    local callsA,callsB={},{}
    local function clear(calls)
        return function(s,r) calls[#calls+1]=s.id;return not deny[s.id] end
    end
    local a=old.choose(rows,blocks,mode,rad,clear(callsA),excluded,preferred)
    local b=new.choose(rows,blocks,mode,rad,clear(callsB),excluded,preferred)
    check(id(a)==id(b))
    check(table.concat(callsA,",")==table.concat(callsB,","))
end
math.randomseed(26)
local kinds={40,72,104}
local modes={"plane","helicopter","large"}
for i=1,400 do
    local rows,blocks,excluded,deny={},{},{},{}
    for j=1,math.random(0,80) do
        rows[j]={id=j,x=math.random(0,300),z=math.random(0,300),kind=kinds[math.random(3)],free=math.random(4)~=1}
        if math.random(5)==1 then excluded[j]=true end
        if math.random(4)==1 then deny[j]=true end
    end
    for j=1,math.random(0,20) do blocks[j]={x=math.random(0,300),z=math.random(0,300),rad=math.random(3,30)} end
    compare(rows,blocks,modes[math.random(3)],math.random(5,40),excluded,math.random(1,80),deny)
    local _,a=old.reserve(rows,blocks,function(s) return not deny[s.id] end)
    local _,b=new.reserve(rows,blocks,function(s) return not deny[s.id] end)
    check(id(a.large)==id(b.large) and id(a.plane)==id(b.plane))
end
check(not new.hasWaiting({}))
check(not new.hasWaiting({{state="occupied"},{state="available",display={}},{state="available",noDisplay=true}}))
check(new.hasWaiting({{state="available",homeStand=4}}))
check(not new.choose({}, {}, "plane",0,function() error("clear called") end))
-- Dense synthetic ramp: count geometric separation calls, not wall-clock time.
local rows,blocks={},{}
for i=1,200 do rows[i]={id=i,x=(i%20)*8,z=math.floor(i/20)*8,kind=104,free=true} end
for i=1,40 do blocks[i]={x=10000+i*50,z=10000,rad=12} end
local counts={0,0}
for i,p in ipairs({old,new}) do
    local separated=p.separated
    p.separated=function(a,b) counts[i]=counts[i]+1;return separated(a,b) end
end
compare(rows,blocks,"large",28,{},nil,{})
check(counts[2]<counts[1]/4)
print(string.format("%d ramp assertions passed; separation calls: %d -> %d",checks,counts[1],counts[2]))
'''
with tempfile.TemporaryDirectory() as d:
    lua=Path(d)/'ramp.lua'
    lua.write_bytes(b'local old=(function()\n'+allocator(raw)+b'end)()\nlocal new=(function()\n'+allocator(patched)+b'end)()\n'+fixture)
    subprocess.run([sys.argv[1],str(lua)],check=True,timeout=30)
