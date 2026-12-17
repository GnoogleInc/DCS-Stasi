-- Game object streaming regression: sensors do not activate distant ground groups.
garrison={sites={},lost={},streamingClasses={SEARCH=0,LONG=1,MEDIUM=2,SHORT=3,AAA=3}}
dofile("rebuild/lua/site_scenery.lua")
local r={site={id=1,radius=1000},units={"SHORT","AAA","TRUCK","INFANTRY"}}
local function d(n)return n*n end
assert(garrison.streamCount(r,garrison.streamMode(r,d(180000)))==0)
assert(garrison.streamCount(r,garrison.streamMode(r,d(60000)))==0)
assert(garrison.streamCount(r,garrison.streamMode(r,d(25000)))==2)
assert(garrison.streamCount(r,garrison.streamMode(r,d(10000)))==4)
r.streamMode=4
assert(garrison.streamMode(r,d(24000))==4)
assert(garrison.streamChanged(r,garrison.streamMode(r,d(60000))))
local major={site={id=2,radius=1000},units={"SEARCH","LONG","MEDIUM","SHORT","TRUCK"}}
assert(garrison.streamCount(major,garrison.streamMode(major,d(200000)))==1)
assert(garrison.streamCount(major,garrison.streamMode(major,d(80000)))==2)
assert(garrison.streamCount(major,garrison.streamMode(major,d(40000)))==3)
assert(garrison.streamCount(major,garrison.streamMode(major,d(25000)))==4)
garrison.lost["2:1"]=true
assert(garrison.streamCount(major,0)==0 and garrison.streamCount(major,4)==4)
print("Game site streaming tiers, hysteresis and persistent loss slots passed")
