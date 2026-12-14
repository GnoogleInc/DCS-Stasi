-- Pure route/model/cap checks with stubbed simulator terrain.
local file=assert(io.open("rebuild/lua/civilian_traffic.lua","r"))
local source=file:read("*a");file:close()
local compile=loadstring or load
land={getHeight=function()return 100 end}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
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
assert(count==11 and cap==12)
print("civilian route and fleet checks passed")
