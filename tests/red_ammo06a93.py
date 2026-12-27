"""Generated Lua 5.1 with real site polygons and a simulated DCS ground census."""
import sys,tempfile,zipfile
from pathlib import Path
from lupa import lua51
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import release,world04,ground06

with tempfile.TemporaryDirectory() as folder:
    mission=Path(folder)/release.host_name('A')
    world04.prepare(mission,dict(seconds=0,fleet='new',orders=[]))
    with zipfile.ZipFile(mission) as z:
        source=z.read(release.SCRIPT).decode()
assert source.count('if garrison.ammoTick(territoryCapture,now,')==1
assert next(r for r in ground06.RULES['recipes'] if r['id']=='ammo_truck_red')['points']==0
def block(start,end):
    i=source.index(start)
    return source[i:source.index(end,i)]

vm=lua51.LuaRuntime()
vm.globals().siteCount=len(world04.territory06.SITES)
vm.execute('''
garrison={};territoryCapture={}
function point(p) return p.x and p.z end
function finite(p) return type(p)=="number" end
function distance(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end
function footprint() return 10 end
function clear() return true end
function warn(s) lastWarning=s end
function log() end
land={getHeight=function() return 0 end,getSurfaceType=function() return 1 end}
function garrison.sceneAirfields() return {} end
Unit={Category={GROUND_UNIT=2},getDescByName=function() return {category=2} end}
country={id={CJTF_RED=3}}
local groups={}
local serial=0
Group={Category={GROUND=1},getByName=function(name) return groups[name] end}
coalition={side={RED=1},getGroups=function() return groups end}
function add(name,units)
    serial=serial+1
    local id=serial
    local g={getName=function() return name end,getID=function() return id end,
        isExist=function() return true end,getUnits=function() return units end,
        destroy=function() groups[name]=nil end}
    for _,u in ipairs(units) do
        u.getPoint=function() return {x=u.x,z=u.y,y=0} end
        u.getName=function() return u.name end
        u.getTypeName=function() return u.type end
        u.isExist=g.isExist;u.getPlayerName=function() end
        u.getLife=function() return 1 end
        u.getCoalition=function() return 1 end
        u.inAir=function() return false end
    end
    groups[name]=g
    return g
end
Fleet={ground={spawn=function(nation,name,units,p)
    assert(nation==3 and p.y==0)
    return true,add(name,units)
end}}
'''+block('local territoryMap={sites=', 'function territoryMap.mark(')+
block('function garrison.inside(', 'function garrison.airfield(')+
block('function garrison.sceneClear(', 'function garrison.scenePlan(')+
block('garrison.ammo={model=', 'function garrison.spawn(r,now)')+
block('function territoryCapture.ground(side)', 'function territoryCapture.presence(')+'''
local a=garrison.ammo
assert(a.range==200 and a.model=="Ural-375")
local checked=0
for _,s in ipairs(territoryMap.sites) do
    local centre=s
    if not garrison.inside(s,centre) then
        centre={x=0,z=0}
        for _,p in ipairs(s.vertices) do centre.x=centre.x+p.x/#s.vertices;centre.z=centre.z+p.z/#s.vertices end
    end
    assert(garrison.inside(s,centre),s.name)
    local plan,gaps=garrison.ammoPlan(s,{centre},{})
    assert(gaps==0 and #plan==1 and garrison.inside(s,plan[1]) and distance(centre,plan[1])<=200^2,s.name)
    checked=checked+1
end
assert(checked==siteCount)
local s={id=1,x=0,z=0,radius=2000,vertices={},owner="red"}
territoryMap.sites={s}
local defs={{name="a",x=0,y=0,type="BMP-2"},{name="b",x=80,y=0,type="T-72B"},
    {name="c",x=800,y=0,type="Infantry AK"},{name="truck",x=810,y=0,type=a.model}}
add("defenders",defs)
local function tick(t,allow) return garrison.ammoTick(territoryCapture,t,allow~=false) end
assert(not tick(0,false) and a.serial==0)
assert(tick(1),lastWarning)
local name=next(a.groups)
assert(#groups[name]:getUnits()==1)
assert(#territoryCapture.ground(1)==4)
assert(not tick(15) and a.serial==1)
groups[name]:destroy()
assert(not tick(21) and a.serial==1)
defs[#defs+1]={name="reinforcement",x=-900,y=0,type="BMP-2"}
add("defenders",defs)
assert(tick(31) and a.serial==2)
assert(not tick(50) and a.serial==2)
assert(tick(322) and a.serial==3)
assert(not tick(340))
s.owner="blue"
tick(350);tick(370);tick(390)
assert(not next(a.groups) and not a.sites[1] and groups.defenders)
s.owner="red"
land.getSurfaceType=function() return 2 end
assert(not tick(400) and a.serial==3 and lastWarning:find("uncovered"))
land.getSurfaceType=function() return 1 end
assert(tick(435) and a.serial==4)
assert(not tick(450))
groups.defenders=nil
assert(#territoryCapture.ground(1)==0)
tick(460);tick(480)
assert(not next(a.groups) and not next(groups))
''')
print('All campaign site outlines, shared Red coverage, losses, reinforcement, ownership, terrain and stream cleanup passed')
