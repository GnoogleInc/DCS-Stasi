local f=assert(io.open("rebuild/lua/aircraft_manager.lua"));local source=f:read("*a");f:close()
Fleet={}
local stand={id=4,x=100,y=20,z=200}
local available=true
local runway=true
Parking={choose=function()if available then return stand end end}
function rows()return {} end
function clear()return runway end
function point(p)return p and p.x and p.z end
function finite(x)return type(x)=="number" end
local base={getID=function()return 5 end,getRunways=function()return {{position={x=100,y=20,z=200},course=0,length=300,width=40}} end}
assert(loadstring(source))()
local info={rad=10,mode="plane",desc={}}
local s,p,m=Fleet.aircraft.departure(base,info,1,100,300,300,{}, {})
assert(s.id==4 and p.type=="TakeOffParkingHot" and p.airdromeId==5 and m=="parking")
assert(Fleet.aircraft.departure(base,info,1,100,300,300,{},{{airfieldId=5}})==nil)
available=false
s,p,m=Fleet.aircraft.departure(base,info,1,100,300,300,{}, {})
assert(m=="runway" and p.type=="TakeOff")
runway=false
assert(Fleet.aircraft.departure(base,info,1,100,300,300,{}, {})==nil)
assert(Fleet.aircraft.departure(base,info,3,100,300,300,{}, {})==nil)
-- Exercise actual native warehouse credit functions without DCS.
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local src=f:read("*a");f:close()
local a=assert(src:find("function enemyAir.reserveNativeAircraft",1,true))
local b=assert(src:find("function enemyAir.beginSpawn",a,true))
local count=0
local red=true
local w={getItemCount=function()return count end,setItem=function(_,_,n)count=n end}
base.getWarehouse=function()return w end
enemyAir={pendingSpawn={},home=function()if red then return base end end,requests={},assignments={},grants={},requestStarted={}}
function warn(s)error(s)end
assert(loadstring(src:sub(a,b-1)))()
local r={id="1",base=5,model="test"}
local rec={id=r.id,base=r.base,model=r.model}
assert(enemyAir.reserveNativeAircraft(r,rec) and count==1 and rec.nativeCredit)
enemyAir.pendingSpawn["1"]=rec
assert(not enemyAir.reserveNativeAircraft(r,{}))
enemyAir.pendingSpawn={}
enemyAir.releaseNativeAircraft(rec)
assert(count==0 and not rec.nativeCredit)
count=2
assert(enemyAir.reserveNativeAircraft(r,rec) and count==2 and not rec.nativeCredit)
enemyAir.releaseNativeAircraft(rec)
assert(count==2)
red=false
assert(not enemyAir.reserveNativeAircraft(r,rec))
print("Ground departure, registration serialization and native stock authorization passed")
