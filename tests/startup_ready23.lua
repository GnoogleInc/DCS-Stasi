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
print("startup readiness checks passed")
