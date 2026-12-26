"""Exercise the generated Lua 5.1 zone transaction and host save reader."""
from pathlib import Path
import sys
from lupa import lua51
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g

vm=lua51.LuaRuntime()
vm.execute("StasiDebug={};world={addEventHandler=function() end}")
vm.execute(g.runtime().split('function ground.publishFireOrders')[0]+'''
G=ground
function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function footprint() return 10 end
function debugAck(_,status,why) result=status;detail=why end
Unit={getByName=function() end,Category={GROUND_UNIT=2},getDescByName=function() return {category=2} end}
Group={getByName=function() end}
garrison={inside=function() return true end}
territoryCapture={byId={[G.hq]={owner="blue"}}}
G.sitePosition=function() return true end
G.siteAvailable=function() return G.credit end
v={{x=0,z=0},{x=1400,z=0},{x=1400,z=1400},{x=0,z=1400}}
G.zonePolygon=function() return v end
G.zoneSource=function() return G.hq end
G.deployZones.revisions[1]=5
function deploy(recipe,n)
    G.credit=G.recipes[recipe].points*n
    local items={}
    for i=1,n do items[i]=recipe end
    assert(G.zoneDeploy({}, {zone=1,zoneRevision=5,zoneItems=items,zoneSite=G.hq}),detail)
    local t=G.pendingZone
    assert(t and t.name==G.zoneGroupName(G.hq,1) and #t.units==#t.records)
    assert(G.cost(t.records)==G.credit)
    for _,r in ipairs(t.records) do
        local covered=false
        for _,truck in ipairs(t.records) do
            if truck.recipe=="ammo_truck" and G.zoneInside(v,truck) and distance(truck,r)<=200^2 then covered=true end
        end
        assert(covered and r.zone==1)
    end
    assert(#G.records==0)
    G.pendingZone=nil
    return t.records
end
assert(G.recoveryValue("ammo_truck",10000)==0)
local rows={{recipe="abrams",x=100,z=100},{recipe="abrams",x=170,z=100},{recipe="abrams",x=900,z=200}}
assert(G.coverZone({},v,G.hq,1,rows))
assert(#rows==5)
local merge={records={rows[4]},units={[G.name(rows[4].id).." 1"]={p=rows[4]}}}
local extra={{recipe="abrams",x=150,z=125}}
assert(G.coverZone({},v,G.hq,1,extra,merge) and #extra==1)
G.credit=1000000
local saved=G.sitePosition
G.sitePosition=function(_,_,_,_,_,_,_,_,context) return not context end
assert(not G.manualDeploy({}, {actualSite=G.hq,deployZone=1,vertices=v,items={{recipe="abrams",x=200,z=200,heading=0}}}))
assert(result=="rejected" and not G.pendingZone and #G.records==0 and detail:find("M818"),detail)
G.sitePosition=saved
''')
for recipe,n in [('scud',1),('abrams',24),('ammo_truck',1)]:
    rows=vm.globals().deploy(recipe,n)
    records=[]
    for i in range(1,len(rows)+1):
        r=rows[i]
        records.append(dict(id=i,site=g.HQ,recipe=r.recipe,alive=True,x=r.x,z=r.z,heading=0,
                            health=10000,zone=1,manual_group=r.manualGroup))
    assert len(records)==1 if recipe=='ammo_truck' else len(records)>n
    territory={g.HQ:'blue'}
    wire=g.wire(g.advance([],records,territory))
    assert g.parse(wire,territory)==records
    assert g.spent(records)==n*g.MANUAL[recipe]['points']
    assert vm.globals().G.parse(wire,g.spent(records)) is not None
print('Zone coverage, sharing, rejection, full orders, fire support, free trucks and save validation passed')

vm.execute('''
BLUE=2
local gun={getName=function() return "gun" end,getTypeName=function() return G.recipes.scud.native end,
    isExist=function() return true end,getLife=function() return 100 end,getCoalition=function() return BLUE end}
local other={getName=function() return "truck" end,getTypeName=function() return "M 818" end}
local group={getUnits=function() return {gun,other} end,isExist=gun.isExist,
    getController=function() return {resetTask=function() return true end} end}
gun.getGroup=function() return group end
Unit.getByName=function() return gun end
G.records={{id=1,zone=1,recipe="scud",alive=true,spawned=true}}
assert(G.fireOrder({fireUnit=1,firePoints={}}))
other.getTypeName=function() return "other" end
assert(not G.fireOrder({fireUnit=1,firePoints={}}))
''')
