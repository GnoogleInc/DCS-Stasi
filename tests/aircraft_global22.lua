-- Verify the real map publisher includes all sides' distant aircraft before
-- a ground-heavy census reaches its bounded report size.
local f=assert(io.open("rebuild/lua/ground_construction.lua","r"))
local source=f:read("*a");f:close()
local a=assert(source:find("function ground.publishMap(now)",1,true))
local b=assert(source:find("\nend",a,true))
ground={records={},repairAvailable=function()return false end,mapHex=function(s)return s end}
BLUE=2
Group={Category={AIRPLANE=0,HELICOPTER=1,GROUND=2,SHIP=3}}
local function unit(name,x)
    return {isExist=function()return true end,getLife=function()return 100 end,
        getLife0=function()return 100 end,getName=function()return name end,
        getTypeName=function()return "Test" end,getPoint=function()return {x=x,y=1000,z=500000} end}
end
local function group(name,units)
    return {isExist=function()return true end,getUnits=function()return units end,getName=function()return name end}
end
local many={}
for i=1,2100 do many[i]=unit("ground-"..i,0) end
coalition={side={RED=1,NEUTRAL=0},getGroups=function(side,category)
    if category==0 or category==1 then
        local name="air-"..side.."-"..category
        return {group(name,{unit(name,700000)})}
    elseif side==BLUE and category==2 then return {group("many",many)} end
    return {}
end}
function base()return nil end
function point(p)return p~=nil end
function finite(n)return type(n)=="number" end
function checksum(_)return "12345678" end
debugSession=string.rep("a",32);campaignOffset=0;started=0
local chunks={}
function log(s)chunks[#chunks+1]=s end
function warn(s)error(s) end
assert((loadstring or load)(source:sub(a,b+3)))()
ground.publishMap(10)
local raw=table.concat(chunks,"\n")
for side=0,2 do
    for cat=0,1 do
        local name="air-"..side.."-"..cat
        assert(raw:find(name,1,true),name.." missing")
    end
end
assert(chunks[#chunks]:sub(-1)=="1","expected capped map")
print("global aircraft census passed")
