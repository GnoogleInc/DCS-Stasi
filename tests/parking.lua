local f=assert(io.open("rebuild/parking.lua","r"))
local source=f:read("*a");f:close()
local P=assert((loadstring or load)(source.."\nreturn Parking"))()
local function stand(id,x,kind,free)return {id=id,x=x,z=0,kind=kind,free=free~=false} end
local rows={stand(5,300,72),stand(2,100,104),stand(1,0,72),stand(3,200,40),stand(4,250,72,false)}
local yes=function()return true end
local plan=assert(P.plan(rows,{{x=0,z=0,rad=20}},yes)==nil)
rows[#rows+1]=stand(6,400,72)
plan=assert(P.plan(rows,{{x=0,z=0,rad=20}},yes))
assert(plan.large.id==2 and plan.small.id==5 and plan.display.id==6)
assert(P.choose(rows,{},"helicopter",12,function(s)return s.id~=2 end).id==3)
assert(P.choose(rows,{},"plane",12,function()return false end)==nil)
assert(not P.separated({x=0,z=0,rad=12},{x=27,z=0,rad=12}))
assert(P.separated({x=0,z=0,rad=12},{x=28,z=0,rad=12}))
assert(not P.separated({x=0,z=0,rad=12},{x=100,z=0,rad=0}))
assert(not P.choose(rows,{},"plane",0,yes))
print("PASS parking: compatibility, reservations, blocked stands, clearance and geometry")
