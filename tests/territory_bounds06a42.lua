-- Mock simulator runway/parking geometry and F10 ownership recolouring.
territoryMap={};territoryCapture={};garrison={airbases={}}
function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e9 end
function point(p)return type(p)=='table' and finite(p.x) and finite(p.z) end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
dofile('rebuild/lua/airfield_resolver.lua')
local site={id=131,name='RAYAK',owner='blue',kind='airbase',x=1500,z=0,radius=2000,vertices={}}
local bounds=assert(territoryMap.airbaseBounds(site,{{position={x=0,z=0},length=3000,width=50,course=0}},{{vTerminalPos={x=400,z=700}}}))
assert(bounds.x==0 and bounds.z>0 and #bounds.vertices==4)
for k,v in pairs(bounds)do site[k]=v end
local f=assert(io.open('rebuild/lua/foundation.lua'));local code=f:read('*a');f:close()
assert(load(assert(code:match('(function garrison.inside.-)function garrison.airfield'))))()
for _,p in ipairs({{x=-1500,z=0},{x=1500,z=0},{x=400,z=700}})do assert(garrison.inside(site,p))end
assert(not garrison.inside(site,{x=0,z=2000}))
assert(not territoryMap.airbaseBounds(site,{},{}))
assert(load(assert(code:match('(function territoryMap.mark.-)function territoryMap.draw'))))()
BLUE=2
local shape,stroke,fill,removed
trigger={action={quadToAll=function(_,_,a,b,c,d,color,f)shape='quad';stroke=color;fill=f end,
 circleToAll=function(_,_,p,r,color,f)shape='circle';stroke=color;fill=f end,textToAll=function()end,
 setMarkupColor=function(_,c)stroke=c end,setMarkupColorFill=function(_,f)fill=f end,removeMark=function()removed=true end}}
territoryMap.mark(site);assert(shape=='quad')
site.owner='neutral';territoryMap.mark(site);assert(shape=='quad' and stroke[1]==stroke[2] and stroke[2]==stroke[3] and not removed)
local regular={id=122,name='TEST',kind='outpost',owner='red',x=0,z=0,radius=1000,vertices={}}
territoryMap.mark(regular);assert(shape=='circle')
regular.owner='neutral';territoryMap.mark(regular);assert(shape=='circle' and stroke[1]==stroke[2] and fill[1]==fill[2] and regular.markedOwner=='neutral')
print('Runway coverage, parking coverage, neutral circle and grey base polygon passed')
