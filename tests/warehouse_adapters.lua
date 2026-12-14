-- Standalone simulator inventory regression. Run from the repository root.
local f=assert(io.open("rebuild/lua/warehouse_catalog.lua","r"))
local src=f:read("*a");f:close()
src=src:gsub("__ITEMS__", '{"weapons.missiles.test","weapons.adapters.paid"}')
       :gsub("__MASS__","{1,1}"):gsub("__CANDIDATES__","{}")
local depot=assert((loadstring or load)(src.."\nreturn depot"))()
debugSession="mock"
log=function()end
warn=function(msg)error(msg)end
local inventory={
    ["weapons.adapters.lau-test"]=0,
    ["weapons.adapters.paid"]=4,
    ["weapons.adapters.loaded-test"]=0,
    ["weapons.adapters.rocket-test"]=0,
    ["weapons.containers.lau-test"]=0,
    ["weapons.containers.LAU_88"]=0,
    ["weapons.pods.LAU-117"]=0,
    ["weapons.containers.LAU_88_AGM_65D"]=0,
    ["weapons.containers.BRU-42"]=0,
    ["weapons.missiles.test"]=6,
    ["weapons.droptanks.test"]=0,
}
Warehouse={getResourceMap=function()return inventory end}
local writes=0
local w={
 getItemCount=function(_,key)return inventory[key] end,
 setItem=function(_,key,n)inventory[key]=n;writes=writes+1 end
}
depot.initSupport(w)
depot.service(w)
assert(inventory["weapons.adapters.lau-test"]==1000)
assert(inventory["weapons.droptanks.test"]==1000)
assert(inventory["weapons.containers.LAU_88"]==1000)
assert(inventory["weapons.pods.LAU-117"]==1000)
assert(inventory["weapons.containers.BRU-42"]==1000)
assert(inventory["weapons.containers.LAU_88_AGM_65D"]==0)
assert(writes==5)
inventory["weapons.missiles.test"]=0
inventory["weapons.adapters.lau-test"]=998
depot.service(w)
assert(writes==6 and inventory["weapons.adapters.lau-test"]==1000)
assert(inventory["weapons.missiles.test"]==0 and inventory["weapons.adapters.paid"]==4)
print("Reusable simulator inventory passed")
