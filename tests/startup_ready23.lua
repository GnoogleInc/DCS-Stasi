-- Isolated check of actual mission readiness functions.
local f=assert(io.open("rebuild/lua/enemy_flights.lua","r"))
local source=f:read("*a");f:close()
local a=assert(source:find("function StasiDebug.startupStatus()",1,true))
local b=assert(source:find("function enemyAir.supports",a,true))
StasiDebug={};enemyAir={synced=false};depot={ready=false,blocked=false}
ready=false;debugSession="test"
local messages,logs=0,0
function log(s) assert(s=="startup ready test");logs=logs+1 end
trigger={action={outText=function(s,t)assert(s:find("Campaign READY",1,true) and t==30);messages=messages+1 end}}
assert((loadstring or load)(source:sub(a,b-1)))()
assert(StasiDebug.startupStatus()=="restore")
ready=true
assert(StasiDebug.startupStatus()=="warehouse")
depot.ready=true
assert(StasiDebug.startupStatus()=="slots")
enemyAir.publishStartup()
assert(StasiDebug.startupStatus()=="ready" and not enemyAir.synced)
enemyAir.publishStartup()
assert(messages==1 and logs==1 and depot.startupPublished)
depot.blocked=true
assert(StasiDebug.startupStatus()=="warehouse_error")
print("startup readiness checks passed")
