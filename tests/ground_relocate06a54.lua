ground={records={{id=1,recipe="game",site=1,alive=true,spawned=true,x=10,z=20,heading=0,health=5000}},recipes={game={native="game"}}}
BLUE=2
local u={isExist=function()return true end,getLife=function()return 1 end,getCoalition=function()return BLUE end,getTypeName=function()return "game" end}
Unit={getByName=function()return u end,getDescByName=function()return {} end}
ground.name=function(id)return "unit"..id end
local allow=false
ground.sitePosition=function(_,p,_,_,_,_,_,overlap)allow=overlap;return p.x~=999 end
local result
function debugAck(_,v)result=v end
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local s=f:read("*a");f:close()
assert(load(assert(s:match("(function ground.manualRelocate.-)function StasiDebug.commanderGround"))))()
assert(ground.manualRelocate({}, {relocate=1,x=50,z=-70,heading=90,drive=false,request="test"}))
local r=ground.records[1]
assert(allow and result=="applied" and r.x==10 and r.z==20 and r.health==5000 and r.relocation.x==50 and r.relocation.z==-70)
assert(not ground.manualRelocate({}, {relocate=1,x=999,z=-70,heading=90,drive=false,request="test"}))
assert(result=="rejected" and r.relocation.x==50)
print("Native game relocation staged without changing live position or health")
