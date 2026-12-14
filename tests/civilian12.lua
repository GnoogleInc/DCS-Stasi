-- Pure route/model/cap checks with stubbed simulator terrain.
local file=assert(io.open("rebuild/lua/civilian_traffic.lua","r"))
local source=file:read("*a");file:close()
local compile=loadstring or load
land={getHeight=function()return 100 end}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
territoryMap={sites={},frontEdges={}}
territoryCapture={byId={}}
local civ=assert(compile(source.."\nreturn civilianAir"))()
local count,cap=0,0
for _,band in ipairs(civ.bands) do
    cap=cap+band.cap
    for _,model in ipairs(band.models) do
        count=count+1
        assert(model~="C-17A" and model~="C-130" and model~="C-130J-30")
    end
    for i=1,20 do
        local a,b,heading,length=civ.path(band,{})
        assert(a and b and a.y==b.y and length>=band.length[1] and length<=band.length[2])
        assert(a.y>100 and a.x~=b.x and a.z~=b.z)
        if band.name=="light" then assert(a.y>=750 and a.y<=1900) end
    end
end
assert(count==11 and cap==3)
for _,band in ipairs(civ.bands) do
    local a,b=civ.path(band,{pilot={point={x=0,y=0,z=0}}})
    assert(a and b)
    assert(civ.pointSegment2({x=0,z=0},a,b)>=25000^2)
end
local a,b={x=-40000,z=0},{x=40000,z=0}
assert(not civ.safeRoute(a,b,{{point={x=0,z=0},radius=20000}},{}))
assert(not civ.safeRoute(a,b,{},{{a={x=0,z=-40000},b={x=0,z=40000}}}))
assert(civ.safeRoute(a,b,{},{{a={x=0,z=20000},b={x=0,z=40000}}}))
assert(civ.segmentDistance2(a,b,{x=50000,z=0},{x=60000,z=0})==10000^2)
territoryMap.sites={{owner="blue",x=0,z=0,radius=3000},{owner="red",x=50000,z=0,radius=1000}}
territoryCapture.byId={[1]=territoryMap.sites[1],[2]=territoryMap.sites[2]}
territoryMap.frontEdges={{1,2,25000,-50000,25000,50000}}
territoryMap.frontKind=function(a,b)return a.owner~=b.owner and "front" end
local points,lines=civ.exclusions({})
assert(#points==2 and #lines==1)
for _,band in ipairs(civ.bands) do
    local p,q=civ.path(band,{})
    assert(p and q and civ.safeRoute(p,q,points,lines))
end
country={id={SWITZERLAND=1}}
coalition={side={NEUTRAL=0},getCountries=function()return {1,2} end,getCountryCoalition=function(id)return id==1 and 0 or 1 end}
env={mission={coalition={}}}
assert(civ.neutral()==1)
coalition.getCountries=function()return {2} end
assert(civ.neutral()==nil)
print("civilian route and fleet checks passed")
