local site={id=1,owner="red"}
local r={site=site,units={"unitA","unitB"},phase="dormant"}
enemyAir={flights={}}
garrison={sites={[1]=r},lost={["1:1"]=true}}
function garrison.remaining(row)
    local n=0
    for i in ipairs(row.units) do if not garrison.lost["1:"..i] then n=n+1 end end
    return n
end
function log() end
dofile("rebuild/lua/enemy_upgrades.lua")
enemyAir.upgradeSources[1]={1}
enemyAir.upgradeConfirmed[1]=0
assert(enemyAir.installUpgrade(1,false))
assert(#r.units==3 and r.units[3]=="unitA" and garrison.remaining(r)==2)
assert(enemyAir.upgradeWire()=="1:1")
assert(enemyAir.installUpgrade(1,false) and #r.units==3)
garrison.lost["1:3"]=true
enemyAir.upgradeSources[1]={1,3}
r.phase="active"
assert(not enemyAir.installUpgrade(1,false))
r.phase="dormant"
assert(enemyAir.installUpgrade(1,false) and r.units[4]=="unitA" and garrison.remaining(r)==2)
-- Restore the exact paid history without generating more replacements.
r.units={"unitA","unitB"};enemyAir.upgradeApplied={};enemyAir.upgradeConfirmed[1]=2
assert(enemyAir.installUpgrade(1,true) and #r.units==4 and enemyAir.upgradeWire()=="1:2")
print("Paid ground replacement and restoration passed")
