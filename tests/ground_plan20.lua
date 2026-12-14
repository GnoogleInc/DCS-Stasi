-- Isolated deterministic construction planner test.
local file=assert(io.open("rebuild/lua/ground_construction.lua","r"))
local source=file:read("*a");file:close()
local a=assert(source:find("function ground.planPositions",1,true))
local b=assert(source:find("ground.drafts={}",a,true))
ground={records={},recipes={a={native="A"},b={native="B"}}}
Unit={Category={GROUND_UNIT=2},getDescByName=function(k)return {category=2,rad=k=="A" and 20 or 10}end}
function footprint(d)return d.rad end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
ground.sitePosition=function(_,p)return p.x>0 and p.z>0 end
assert((loadstring or load)(source:sub(a,b-1)))()
local q={x=0,z=0,spacing=70,radius=300,heading=90}
local records=assert(ground.planPositions({},q,1,{"a","b"}))
assert(#records==2 and records[1].id==1 and records[2].id==2)
assert(records[1].x>0 and records[2].x>0 and records[1].z>0 and records[2].z>0)
assert(distance(records[1],records[2])>=70^2)
assert(distance(q,records[1])<=301^2 and distance(q,records[2])<=301^2)
assert(records[1].heading==1571)
q.radius=0
assert(ground.planPositions({},q,1,{"a","b"})==nil)
assert(#ground.records==0)
print("placement planner checks passed")
