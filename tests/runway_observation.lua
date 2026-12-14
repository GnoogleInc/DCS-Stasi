-- Isolate runway planner and observation helper from the actual source.
local file=assert(io.open('rebuild/lua/foundation.lua','r'))
local source=file:read('*a');file:close()
local start=assert(source:find('local supplierOptions=',1,true))
local finish=assert(source:find('-- Optional simulator-only experiment.',start,true))
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=='table' and finite(p.x) and finite(p.z) end
local function log()end
local opts=assert((loadstring or load)('return function(finite,point,log) '..source:sub(start,finish-1)..' return supplierOptions end'))()(finite,point,log)
local theta=math.rad(40)
local x,z=math.cos(theta),math.sin(theta)
local wind={x=0,z=0}
atmosphere={getWind=function()return wind end}
land={getHeight=function()return 800 end}
local b={getPoint=function()return {x=0,y=800,z=0}end,
getRunways=function()return {{Name='04',course=-theta,position={x=0,y=800,z=0},length=2500,width=50}}end}
local origin={x=0,y=3800,z=-64000}
local before=assert(opts.plan(b,origin,false))
assert(before.runway=='22' and before.source=='light-wind-default')
local f={name='mock',runwayPlan=before.observation}
assert(not opts.observeRunway(f,{x=0,z=0},{x=x*10,z=z*10}))
assert(not opts.observeRunway(f,{x=5000,z=0},{x=x*80,z=z*80}))
assert(not opts.observeRunway(f,{x=0,z=0},{x=-z*80,z=x*80}))
assert(opts.observeRunway(f,{x=0,z=0},{x=x*80,z=z*80}))
assert(not opts.observeRunway(f,{x=0,z=0},{x=-x*80,z=-z*80}))
local after=assert(opts.plan(b,origin,false))
assert(after.source=='observed' and after.observation.x>0 and after.observation.z>0)
opts.runway='22'
assert(assert(opts.plan(b,origin,false)).observation.x<0)
opts.runway='automatic'
wind={x=5,z=0}
assert(assert(opts.plan(b,origin,false)).source=='wind')
print('PASS: observed runway reversal, wind invalidation and manual priority')
