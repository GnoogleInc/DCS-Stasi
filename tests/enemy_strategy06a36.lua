-- Mock native manifest, independent remembered defence and fighter commitment.
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=f:read("*a");f:close()
enemyAir={manifest={},grants={},profiles={},states={},relocated={},upgrades={},counterRequests={},counterSpent={},upgradeApplied={},next=999,
    qrfQueue={},qrfServed={},qrfCooldown={},pendingSpawn={},flights={},assignments={},requests={},drones={},lastSortie={},requestSerial=1}
StasiDebug={}
ready=true;terminal=false;debugSession="session";started=0;campaignOffset=0
timer={getTime=function()return 300 end}
garrison={sites={}}
territoryCapture={byId={
 [1]={id=1,x=0,z=0,owner="red",openingOwner="red",kind="airbase"},
 [2]={id=2,x=1000,z=0,owner="red",openingOwner="red",kind="outpost"},
 [3]={id=3,x=200000,z=0,owner="red",openingOwner="red",kind="outpost"}}}
local parser=assert(code:match("(function StasiDebug.enemyAircraft.-)function enemyAir.change"))
assert(load(parser))()
local wire="100:1:MiG-21Bis:a|200:1:MiG-29A:a~none~none~1:200:s|2:200:s|3:200~none~none~100:2:150"
assert(StasiDebug.enemyAircraft("session",wire)=="accepted")
assert(enemyAir.advancedPercent==100 and enemyAir.qrfQueue[1].sustained and enemyAir.hostDefence[2]==150)
dofile("rebuild/lua/enemy_recon.lua")
assert(enemyAir.hasDefence(2,300) and not enemyAir.hasDefence(2,1950))
local qrf=assert(code:match("(function enemyAir.qrfCandidates.-)%-%- Reuse a spare airborne"))
assert(load(qrf))()
enemyAir.flights[100]={qrf=1}
assert(enemyAir.pickQrf(300).site==3) -- different region takes precedence
enemyAir.flights[200]={qrf=3}
assert(enemyAir.pickQrf(300).site==2) -- sustained same-region fallback
local pick=assert(code:match("(function enemyAir.pickAircraft.-)function enemyAir.planRequest"))
assert(load(pick))()
function enemyAir.modelRole()return "fighter" end
function enemyAir.readyAircraft()return true end
function distance()return 1 end
assert(enemyAir.pickAircraft("fighter",300).model=="MiG-21Bis")
assert(enemyAir.pickAircraft("fighter",300,2,nil,{site=2,sustained=true}).model=="MiG-29A")
enemyAir.advancedPercent=0
assert(enemyAir.pickAircraft("fighter",300,2,nil,{site=2,sustained=true}).model=="MiG-21Bis")
print("Native game policy, persistent defensive hold and fighter commitment verified")
