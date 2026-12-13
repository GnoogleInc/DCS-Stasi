local f=assert(io.open('rebuild/parking03e.lua','r'))
local source=f:read('*a');f:close()
local P=assert((loadstring or load)(source..'\nreturn Parking'))()
local function stand(id,x,kind)return {id=id,x=x,z=0,kind=kind,free=true} end
local yes=function()return true end
local rows={stand(1,0,72),stand(2,15,72),stand(3,100,72)}
assert(P.choose(rows,{},'plane',12,yes).id==3)
assert(P.choose(rows,{},'plane',12,yes,{[3]=true}).id==1)
assert(P.choose(rows,{},'plane',12,function(s)return s.id==2 end).id==2)
rows={stand(1,0,104),stand(2,100,72),stand(3,200,40)}
local keep,res=P.reserve(rows,{},yes)
assert(#keep==1 and res.large.id==1 and not res.plane)
assert(P.choose(rows,keep,'plane',12,yes).id==2)
assert(P.choose(rows,keep,'helicopter',14,yes).id==3)
rows={stand(1,0,72),stand(2,100,72)}
keep,res=P.reserve(rows,{},yes)
assert(#keep==1 and not res.large and res.plane.id==1)
assert(P.choose(rows,keep,'plane',12,yes).id==2)
rows={stand(1,0,104),stand(2,100,72),stand(3,200,72),stand(4,300,72),stand(5,400,72),stand(6,500,40)}
keep,res=P.reserve(rows,{},yes)
assert(#keep==2 and res.large.id==1 and res.plane.id==2)
assert(P.choose(rows,keep,'plane',12,yes).id==3)
assert(P.choose(rows,keep,'helicopter',14,yes).id==6)
assert(not P.choose(rows,keep,'large',28,yes))
assert(not P.choose(rows,keep,'plane',12,function()return false end))
print('PASS: least-obstructive selection, cooldown exclusion, native clearance, one/two arrival reservations and compatibility')
