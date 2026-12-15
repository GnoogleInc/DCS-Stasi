"""Actual route predicates and inbound count, with mocked native DCS queries."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]/'rebuild'
sys.path.insert(0,str(ROOT))
from aircraft_manager import optimize_inbound


def section(source,start,end):
    a=source.index(start)
    return source[a:source.index(end,a)]


raw=(ROOT/'lua'/'foundation.lua').read_bytes()
patched=optimize_inbound(raw)
traffic=(ROOT/'lua'/'civilian_traffic.lua').read_bytes()
geometry=section(traffic,b'function civilianAir.pointSegment2(',b'function civilianAir.segmentDistance2(')+section(traffic,b'function civilianAir.segmentDistance2(',b'function civilianAir.exclusions(' if b'function civilianAir.exclusions(' in traffic else b'function civilianAir.safeRoute(')
new_route=section(traffic,b'function civilianAir.safeRoute(',b'function civilianAir.path(')
old_route=b'''function civilianAir.safeRoute(a,b,points,lines)
    for _,r in ipairs(points) do
        if civilianAir.pointSegment2(r.point,a,b)<r.radius^2 then return false end
    end
    for _,r in ipairs(lines) do
        if civilianAir.segmentDistance2(a,b,r.a,r.b)<15000^2 then return false end
    end
    return true
end
'''
base=b'''local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
'''
route_fixture=b'''local civilianAir={}
'''+geometry
route_export=b'''
local counts={point=0,line=0}
local p,s=civilianAir.pointSegment2,civilianAir.segmentDistance2
civilianAir.pointSegment2=function(...) counts.point=counts.point+1;return p(...) end
civilianAir.segmentDistance2=function(...) counts.line=counts.line+1;return s(...) end
return {route=civilianAir.safeRoute,counts=counts}
'''
inbound_fixture=b'''
local M={}
'''+section(raw,b'function M.approaching(',b'return M\n')+b'''
local arrivalModule=M
local landingTests,supplierOptions={},{}
local counts={point=0,runway=0,position=0,velocity=0}
local debugFlights,groups={},{}
local Group={getByName=function(n)return groups[n]end}
local mode="normal"
local b={getPoint=function() counts.point=counts.point+1;return {x=0,y=0,z=0} end,
    getRunways=function() counts.runway=counts.runway+1
        if mode=="first_error" and counts.runway==1 then error("fixture") end
        return {{position={x=0,z=0},course=0,length=3000}}
    end}
local function unit(i,position,velocity,player,air)
    return {isExist=function()return true end,getID=function()return i end,getName=function()return tostring(i)end,
        getPlayerName=function()return player end,inAir=function()return air end,
        getPoint=function()counts.position=counts.position+1;return position end,
        getVelocity=function()counts.velocity=counts.velocity+1;return velocity end}
end
for i=1,20 do
    local name=tostring(i)
    local u=unit(i,{x=4000,y=300,z=0},{x=-100,z=0},nil,true)
    groups[name]={isExist=function()return true end,getID=function()return i end,getUnit=function()return u end}
    debugFlights[i]={name=name,groupId=i,unitId=i,state="inbound",started=0}
end
supplierOptions.flightUnit=function(g,f)return g:getUnit(1)end
local u=unit(21,{x=-4000,y=300,z=0},{x=100,z=0},nil,true)
groups.test={isExist=function()return true end,getID=function()return 21 end,getUnits=function()return {u}end}
landingTests.active={{phase="inbound",groupId=21,started=0,name="test",expected={["21"]={id=21}}}}
'''+section(raw,b'local function arrivalBaseView(',b'function supplierOptions.plan(')
export=b'''
return {count=function(m) mode=m;for k in pairs(counts) do counts[k]=0 end;return landingTests.countInbound(b,100)end,counts=counts,flights=debugFlights}
'''
def inbound(source):
    return base+inbound_fixture+section(source,b'function landingTests.approaching(',b'function landingTests.readATC(')+export

assertions=b'''
local checks=0
local function check(ok)checks=checks+1;assert(ok,"check "..checks)end
math.randomseed(123)
local function compare(a,b,points,lines)
    check(old.route(a,b,points,lines)==new.route(a,b,points,lines))
end
for i=1,2000 do
    local a,b={x=math.random(-200000,200000),z=math.random(-200000,200000)},{x=math.random(-200000,200000),z=math.random(-200000,200000)}
    local points,lines={},{}
    for j=1,30 do points[j]={point={x=math.random(-300000,300000),z=math.random(-300000,300000)},radius=math.random(20000,25000)} end
    for j=1,15 do local x,z=math.random(-300000,300000),math.random(-300000,300000);lines[j]={a={x=x,z=z},b={x=x+math.random(-40000,40000),z=z+math.random(-40000,40000)}} end
    compare(a,b,points,lines)
end
local a,b={x=0,z=0},{x=10000,z=0}
for _,r in ipairs({14999.999,15000,15000.001,15001,20000}) do
    compare(a,b,{},{{a={x=0,z=r},b={x=10000,z=r}}})
    compare(a,b,{{point={x=5000,z=r},radius=15000}}, {})
end
compare(a,a,{{point={x=0,z=0},radius=1}}, {})
compare(a,b,{},{{a={x=5000,z=-100},b={x=5000,z=100}}})
check(new.counts.point<old.counts.point and new.counts.line<old.counts.line)
print(string.format("Route distance calls: point %d -> %d, line %d -> %d",old.counts.point,new.counts.point,old.counts.line,new.counts.line))
check(before.count("normal")==21 and after.count("normal")==21)
check(before.counts.point==21 and before.counts.runway==21 and after.counts.point==1 and after.counts.runway==1)
check(after.counts.position==21 and after.counts.velocity==21)
for i=1,20 do check(before.flights[i].nearApproach==after.flights[i].nearApproach and after.flights[i].nearApproach) end
check(before.count("first_error")==20 and after.count("first_error")==20)
check(after.counts.runway==2)
check(after.count("normal")==21 and after.counts.runway==1)
print(string.format("%d assertions passed; inbound 21 runway reads -> 1 per poll",checks))
'''
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'traffic.lua'
    path.write_bytes(b'local old=(function()\n'+base+route_fixture+old_route+route_export+b'end)()\nlocal new=(function()\n'+base+route_fixture+new_route+route_export+b'end)()\nlocal before=(function()\n'+inbound(raw)+b'end)()\nlocal after=(function()\n'+inbound(patched)+b'end)()\n'+assertions)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
