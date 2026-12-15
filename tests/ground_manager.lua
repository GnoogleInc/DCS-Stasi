-- Pure ground/terrain/territory checks without DCS.
Fleet={}
function finite(n)return type(n)=="number" and n==n end
function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
local surf,height=1,0
land={getSurfaceType=function()return surf end,getHeight=function()return height end}
world={getAirbases=function()return {}end}
dofile("rebuild/lua/ground_manager.lua")
local p={x=0,z=0}
assert(Fleet.placement.terrain(p,2,false,{}))
surf=2;assert(not Fleet.placement.terrain(p,2,false,{}))
surf=4;assert(not Fleet.placement.terrain(p,2,false,{}))
assert(Fleet.placement.terrain(p,2,true,{}))
assert(not Fleet.placement.terrain(p,2,true,nil))
local r={position={x=0,z=0},length=1000,width=50,course=0}
assert(not Fleet.placement.clearField(p,{r},{}))
assert(Fleet.placement.clearField({x=900,z=900},{r},{}))
local h={}
for t=0,15,5 do assert(not Fleet.territory.hold(h,1,true,t,20)) end
assert(Fleet.territory.hold(h,1,true,20,20))
assert(not Fleet.territory.hold(h,1,false,21,20))
assert(not Fleet.territory.hold(h,1,true,22,20))
assert(not Fleet.territory.hold(h,1,true,40,20))
local inside=function(s,x)return distance(s,x)<100 end
assert(Fleet.territory.uncontested(p,{p},{},inside))
assert(not Fleet.territory.uncontested(p,{p},{p},inside))
local live,unit,calls=nil,nil,0
local g={isExist=function()return true end,getUnits=function()return unit and {unit} or {} end}
Group={Category={GROUND=2},getByName=function()return live end}
Unit={Category={GROUND_UNIT=2},getByName=function()return unit end,getDescByName=function()return {category=2}end}
coalition={addGroup=function(_,_,d)calls=calls+1;assert(d.units[1].name=="U");return g end}
assert(Fleet.ground.spawn(1,"G",{{name="U",type="test",x=0,y=0}},p))
assert(calls==1 and not Fleet.ground.verify("G",{U="test"},1))
live=g;unit={isExist=function()return true end,getName=function()return "U"end,getTypeName=function()return "test"end,getCoalition=function()return 1 end}
assert(Fleet.ground.verify("G",{U="test"},1)==g)
assert(not Fleet.ground.spawn(1,"G",{{name="U",type="test",x=0,y=0}},p))
print("ground manager checks passed")
