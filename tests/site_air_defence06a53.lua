ground={records={},recipes={a={airDefence=true},b={airDefence=true},v={airDefence=false}}}
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local s=f:read("*a");f:close()
assert(load(assert(s:match("(function ground.restoreRecords.-)function ground.poll"))))()
local one={id=1,site=5,recipe="a",alive=true}
local dead={id=2,site=5,recipe="a",alive=false}
local ordinary={id=3,site=5,recipe="v",alive=true}
local two={id=4,site=5,recipe="b",alive=true}
local other={id=5,site=6,recipe="b",alive=true}
local spawned={id=6,site=5,recipe="b",alive=true,spawned=true}
ground.records={one,dead,ordinary,two,other,spawned}
local group=ground.restoreRecords(one,{one})
assert(#group==2 and group[1]==one and group[2]==two)
assert(#ground.restoreRecords(ordinary,{ordinary})==1)
assert(#ground.restoreRecords(other,{other})==1)
print("Site restore consolidation preserves live, dead and non-defence records")
