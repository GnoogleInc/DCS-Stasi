-- Isolate native construction from the real game to verify exact positions.
ground={records={},hq=1,radius=2000,limit=300,manual={game=true},recipes={game={points=10}}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
local result,detail
function debugAck(id,r,d) result=r;detail=d end
territoryCapture={byId={[1]={owner="blue",x=0,z=0,radius=2000}}}
garrison={inside=function(site,p)return distance(site,p)<=site.radius^2 end}
function ground.buildLimit()return ground.limit end
function ground.siteAvailable()return 100 end
local b={getPoint=function()return {x=0,z=0} end}
local created
function ground.spawn(_,records)created=records;return true end
local f=assert(io.open("rebuild/lua/ground_construction.lua"))
local s=f:read("*a");f:close()
assert(load(assert(s:match("(function ground.manualDeploy.-)function ground.manualMove"))))()
assert(ground.manualDeploy(b,{site=0,request="test",items={{recipe="game",x=100,z=-50,heading=90},{recipe="game",x=200,z=50,heading=180}}}))
assert(result=="applied" and #created==2 and created[1].x==100 and created[1].z==-50 and created[2].x==200 and created[2].manualGroup==1)
assert(not ground.manualDeploy(b,{site=0,request="test",items={{recipe="game",x=3000,z=0,heading=0}}}))
assert(result=="rejected" and #ground.records==2)
assert(not s:find("pcall(ground.marker,e)",1,true))
print("Exact group positions and no marker placement passed")
