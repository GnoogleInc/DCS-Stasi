-- Isolate the actual helper from the shipped runtime. No native API calls.
local f=assert(io.open('rebuild/lua/foundation.lua','r'))
local source=f:read('*a');f:close()
local start=assert(source:find('function supplierOptions.applyDirectSpeed',1,true))
local finish=assert(source:find('-- Cinematic game effects only;',start,true))
local supplierOptions={}
local function log()end
local function warn()end
assert((loadstring or load)('return function(supplierOptions,log,warn) '..source:sub(start,finish-1)..' end'))()(supplierOptions,log,warn)
local calls=0
local group={getController=function()return {setSpeed=function(_,speed,keep)
    assert(speed==300 and keep==false);calls=calls+1
end}end}
local function flight()
    return {name='mock',state='inbound',directSpeed=300,directStart={x=0,z=0},directEnd={x=10000,z=0}}
end
local p={x=2000,z=0}
local a=flight()
assert(not supplierOptions.applyDirectSpeed(a,group,p,false,false))
assert(not supplierOptions.applyDirectSpeed(a,group,p,true,true))
assert(not supplierOptions.applyDirectSpeed(a,group,{x=8000,z=0},true,false))
assert(supplierOptions.applyDirectSpeed(a,group,p,true,false))
assert(not supplierOptions.applyDirectSpeed(a,group,p,true,false))
local b=flight();b.touched=true
assert(not supplierOptions.applyDirectSpeed(b,group,p,true,false))
local c=flight();c.directSpeed=nil
assert(not supplierOptions.applyDirectSpeed(c,group,p,true,false))
assert(calls==1)
print('PASS: one-shot direct speed, safe/busy, route and touchdown guards')
