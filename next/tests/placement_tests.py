"""Run the actual placement and FARP construction functions with native API fixtures."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]/'rebuild'/'lua'


def section(path,start,end):
    source=(ROOT/path).read_bytes()
    a=source.index(start)
    return source[a:source.index(end,a)]


fixture=b'''
local Fleet,ground={}, {radius=4000,records={},recipes={},say=function()end}
local BLUE=2
local depot={items={}}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
local function footprint(_,fallback)return fallback end
local function warn(_)end
local counts,mode,native
local function clear(p,rad)
    counts.clear=counts.clear+1
    return not (mode=="collision" and p.x==55 and p.z==55)
end
local land={getSurfaceType=function(p)
    counts.surface=counts.surface+1
    return (mode=="paved" and p.x==55) and 4 or 1
end,getHeight=function(p)
    counts.height=counts.height+1
    if mode=="slope" and p.x==67 then return 20 end
    if mode=="uneven" and p.x>=40 then return 3 end
    return 0
end}
local function base(x)
    return {isExist=function()return true end,getPoint=function()return {x=x,z=0} end,
        getDesc=function()return {category=0} end,getID=function()return 1 end,
        getRunways=function()
            counts.runways=counts.runways+1
            if mode=="missing" then return nil end
            return {{position={x=mode=="runway" and 0 or 10000,z=0},course=0,length=300,width=30}}
        end,getParking=function()
            counts.parking=counts.parking+1
            return {{vTerminalPos={x=mode=="parking" and 0 or 10000,z=0}}}
        end}
end
local hq=base(0)
local edge=base(4030)
local world={getAirbases=function()
    counts.bases=counts.bases+1
    if mode=="no_bases" then error("fixture") end
    if mode=="edge" then return {hq,edge} end
    return {hq}
end}
local Airbase={Category={AIRDROME=0,HELIPAD=1},getByName=function()return native end}
local StaticObject={getByName=function()return nil end}
local country={id={CJTF_BLUE=2}}
local coalition={addStaticObject=function()
    counts.spawn=counts.spawn+1
    native={isExist=function()return true end,getCoalition=function()return BLUE end,
        getDesc=function()return {category=1} end,getID=function()return 2 end,
        getWarehouse=function()return {getInventory=function()return {aircraft={},weapon={}} end} end}
    return native
end}
'''
assertions=b'''
local checks=0
local function check(ok) checks=checks+1;assert(ok,"check "..checks) end
local function reset(m)
    mode=m;native=nil;ground.blocked=false
    counts={clear=0,surface=0,height=0,runways=0,parking=0,bases=0,spawn=0}
end
local function build(recipe,restore)
    local r={alive=true,recipe=recipe,id=1,x=0,z=0,heading=0}
    return ground.spawnFarp(hq,r,restore)
end
for _,recipe in ipairs({"farp","farp_field"}) do
    reset("normal");check(build(recipe));check(counts.runways==1 and counts.parking==1)
    check(counts.clear==9 and counts.height==45 and counts.surface==18 and counts.spawn==1)
    check(counts.bases==(recipe=="farp_field" and 1 or 0))
    -- A new construction must query fresh geometry.
    native=nil;check(build(recipe));check(counts.runways==2 and counts.parking==2 and counts.spawn==2)
    for _,failure in ipairs({"collision","missing","runway","parking","paved","slope","uneven"}) do
        reset(failure);check(not build(recipe));check(counts.spawn==0)
    end
    reset("paved");check(not build(recipe,true) and counts.spawn==0)
end
reset("no_bases");check(not build("farp_field") and counts.spawn==0)
reset("edge");check(build("farp_field"));check(counts.bases==1 and counts.runways==2 and counts.parking==2)
-- The boundary filter is evaluated per point, not only at the centre.
reset("normal");local context={fields={}}
check(#Fleet.placement.fields({x=0,z=0},4000,context)==1)
check(#Fleet.placement.fields({x=5000,z=0},4000,context)==0)
check(counts.bases==1 and counts.runways==1)
reset("normal");check(ground.position(hq,{x=0,z=0},nil,false));check(ground.position(hq,{x=0,z=0},nil,false));check(counts.runways==2)
print(string.format("%d placement assertions passed; full FARP: 9 clearance checks, 1 geometry read per base, 45 height reads",checks))
'''
code=fixture+section('ground_manager.lua',b'Fleet.placement={}',b'Fleet.territory={}')+section('ground_construction.lua',b'function ground.position(',b'function ground.liveFarp(')+section('ground_construction.lua',b'function ground.spawnFarp(',b'function ground.observeFarp(')+assertions
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'placement.lua'
    path.write_bytes(code)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
