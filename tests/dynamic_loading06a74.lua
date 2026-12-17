-- Run against the assembled native runtime, not an independent copy.
local file=assert(io.open(arg and arg[1] or "/tmp/stasi-runtime.lua","rb"))
local raw=file:read("*a");file:close()
local loadChunk=loadstring or load
local function extract(first,last)
    local a=assert(raw:find(first,1,true))
    local b=assert(raw:find(last,a+1,true))
    assert(loadChunk(raw:sub(a,b-1)))()
end
garrison={sites={},lost={},serial=0}
campaignOffset=0;started=0;debugSession="test"
function log() end
function warn() end
function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function finite(n) return type(n)=="number" end
country={id={CJTF_RED=1}}
Unit={Category={GROUND_UNIT=2},getDescByName=function(kind)
    if kind~="missing" then return {category=2} end
end,getByName=function() return nil end}
Group={getByName=function() return nil end}
local spawned
Fleet={ground={spawn=function(nation,name,units,p) spawned=units;return true,{} end}}
dofile("rebuild/lua/site_scenery.lua")
garrison.refreshRoster=function() end
garrison.airfield=function() return {},{} end
garrison.defenderPosition=function(r,i,kind)
    if kind~="blocked" then return {x=i*40,z=0,y=10} end
end
garrison.remaining=function(r) return #r.units end
extract("function garrison.spawn(r,now)","function garrison.observe(r,now)")
local r={site={id=10,name="Test",radius=1000},units={"valid","blocked","missing","valid"},streamMode=4}
assert(garrison.spawn(r,10))
assert(r.phase=="spawning" and r.partial and r.desiredCount==4 and #spawned==2)
assert(r.expected[spawned[1].name].token=="10:1")
assert(r.expected[spawned[2].name].token=="10:4")
assert(next(garrison.lost)==nil)
local blocked={site={id=13,name="Test",radius=1000},units={"blocked"},streamMode=4}
assert(not garrison.spawn(blocked,20))
assert(blocked.phase=="dormant" and blocked.retry==35 and blocked.retryReason=="placement_unavailable")
Fleet.ground.spawn=function() return false,nil end
local failed={site={id=14,name="Test",radius=1000},units={"valid"},streamMode=4}
assert(garrison.spawn(failed,20))
assert(failed.phase=="dormant" and failed.retryReason=="native_spawn_failed")
-- A failed scenery layout may not veto real terrain placement.
garrison.scenePosition=function() return nil end
garrison.sceneAirfields=function() return {} end
garrison.inside=function(s,p) return math.abs(p.x)<100 and math.abs(p.z)<100 end
garrison.sceneClear=function(s,p,rad,fields) p.y=0;return true end
garrison.clearField=function() return true end
extract("function garrison.defenderPosition(r,index,kind,placed,rs,ps,now)","function garrison.sceneCountry(site)")
local pos=garrison.defenderPosition({site={id=10,x=0,z=0,radius=100,vertices={}}},1,"valid",{},{},{},0)
assert(pos and garrison.inside(nil,pos))
assert(raw:find("local streamed=garrison.poll(streamPlayers",1,true)<raw:find("local safe=reconcile(b,players)",raw:find("local streamed=garrison.poll(streamPlayers",1,true),true))
print("Partial loading, retry, scenery fallback and independent player streaming passed")
