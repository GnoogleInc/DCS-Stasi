-- Actual mission readiness functions: no early READY announcement.
local f=assert(io.open("rebuild/lua/enemy_flights.lua","r"))
local source=f:read("*a");f:close()
local a=assert(source:find("function StasiDebug.startupStatus()",1,true))
local b=assert(source:find("function enemyAir.supports",a,true))
StasiDebug={};enemyAir={synced=false};depot={ready=false,blocked=false}
ready=false;debugSession=string.rep("a",32)
local logs=0
function log(s) assert(s=="startup native verified "..debugSession);logs=logs+1 end
assert((loadstring or load)(source:sub(a,b-1)))()
assert(StasiDebug.startupStatus()=="restore")
ready=true
assert(StasiDebug.startupStatus()=="warehouse")
depot.ready=true
assert(StasiDebug.startupStatus()=="enemy")
enemyAir.synced=true
assert(StasiDebug.startupStatus()=="enemy")
enemyAir.startupAirfields=true
assert(StasiDebug.startupStatus()=="secondary")
enemyAir.startupSecondary=true
assert(StasiDebug.startupStatus()=="slots")
enemyAir.publishStartup()
assert(StasiDebug.startupStatus()=="ready")
assert(StasiDebug.startupReport()==debugSession.."|ready")
enemyAir.publishStartup()
assert(logs==1 and depot.startupPublished)
-- Check progress, retry behavior and immediate secondary restoration.
enemyAir.startupPublished=nil;enemyAir.startupAirfields=nil
enemyAir.startupSecondary=nil;enemyAir.startupFast=nil
territoryMap={sites={}}
territoryCapture={nativeReady={},captured={},byId={}}
for i=1,43 do
    local site={id=i,kind="airbase",openingOwner="red",owner=i==43 and "blue" or "red"}
    territoryMap.sites[i]=site;territoryCapture.byId[i]=site
end
territoryCapture.captured[43]=true
depot.secondary={}
local mutations,secondary,published=0,0,0
local allow=false
function territoryCapture.syncNative(now)
    if not allow then return false end
    for i=1,43 do
        if not territoryCapture.startupAttempts[i] then
            territoryCapture.startupAttempts[i]=true
            if i~=1 then territoryCapture.nativeReady[i]=true end
            mutations=mutations+1
            return true
        end
    end
    return false
end
function depot.syncSecondary(now)
    secondary=secondary+1;depot.secondary[43]={ready=true}
end
function roster()return {} end
pauseSyncUntil=0
Fleet={counts=function()return {} end}
fleet={}
function publish(b,stock,credit)assert(credit);published=published+1 end
function log(s)end
assert(not enemyAir.startupTick({},2) and not enemyAir.startupFast)
allow=true
for i=1,43 do
    assert(not enemyAir.startupTick({},2+i*0.25))
    assert(enemyAir.startupFast and mutations==i and published==0 and secondary==0)
end
assert(enemyAir.startupTick({},13))
assert(enemyAir.startupPublished and not enemyAir.startupFast)
assert(published==1 and secondary==1)
print("startup readiness checks passed")
