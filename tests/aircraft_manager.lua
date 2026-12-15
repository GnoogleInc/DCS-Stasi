-- Exercise the shared aircraft manager without DCS.
Fleet={}
function finite(n)return type(n)=="number" and n==n end
function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function warn(s)end
local liveG,liveU,calls=nil,nil,0
local group={isExist=function()return true end,getName=function()return "G" end,getID=function()return 7 end}
local unit={isExist=function()return true end,getName=function()return "U" end,getTypeName=function()return "MiG-21Bis" end,
 getCoalition=function()return 1 end,getGroup=function()return group end,getID=function()return 8 end,
 getPlayerName=function()return nil end,inAir=function()return false end,getVelocity=function()return {x=0,y=0,z=0}end}
function group:getUnits()return {unit}end
function group:destroy()liveG=nil;liveU=nil end
Group={Category={AIRPLANE=0,HELICOPTER=1},getByName=function()return liveG end}
Unit={getByName=function()return liveU end}
country={id={CJTF_BLUE=2,CJTF_RED=1}}
coalition={addGroup=function(_,_,data)calls=calls+1;assert(data.units[1].alt_type=="BARO" and data.units[1].callsign);return group end}
dofile("rebuild/lua/aircraft_manager.lua")
local a=Fleet.aircraft
local data={name="G",route={points={{}}},units={{name="U",type="MiG-21Bis",x=0,y=0,alt=100,speed=130}}}
local ok,g=a.spawn(1,0,data)
assert(ok and g==group and calls==1)
local r=a.watch("G","U","MiG-21Bis",1,0)
local u,why,expired=a.registration(r,9)
assert(not u and why=="settling" and not expired)
u,why,expired=a.registration(r,10)
assert(not u and why=="native group/unit absent" and not expired)
liveG=group
u,why,expired=a.registration(r,12)
assert(not u and why=="native unit absent (group exists)")
liveU=unit
assert(a.registration(r,14)==unit)
assert(not a.spawn(1,0,data) and calls==1)
assert(not a.retire("G","U","MiG-21Bis",1,99,7,true))
assert(a.retire("G","U","MiG-21Bis",1,8,7,true))
local retiring={retireAt=15}
assert(a.retirement(retiring,"G","U",16)=="pending")
assert(a.retirement(retiring,"G","U",20)=="gone")
print("shared aircraft manager checks passed")
