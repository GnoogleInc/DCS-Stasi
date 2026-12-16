-- Test the actual Lua module with a small generated price table.
local f=assert(io.open("rebuild/lua/player_economy.lua"))
local source=f:read("*a");f:close()
source=source:gsub("__PRICES__", '{{"weapons.missiles.TEST","Test missile",1000}}')
ready=true;debugSession="session";BLUE=2;StasiDebug={}
local total=0
function log(s) total=tonumber(s:match("(%d+)$")) end
function key(u) return "test#10" end
local text
trigger={action={outTextForUnit=function(id,msg) assert(id==10);text=msg end}}
local n=4
local u={}
function u:getPlayerName() return "player" end
function u:getID() return 10 end
function u:getAmmo() return {{count=n,desc={typeName="weapons.missiles.TEST",category=1}},{count=100,desc={typeName="shell",category=0}}} end
coalition={getPlayers=function() return {u,u} end}
local pe=assert(load(source.."\nreturn playerEconomy"))()
assert(StasiDebug.playerEconomy("session",100000,0,0)=="accepted")
pe.poll(0);assert(total==4000 and text:find("4,000",1,true))
n=2;pe.poll(2);assert(total==4000)
n=4;pe.poll(4);assert(total==6000)
pe.poll(6);assert(total==6000)
n=0;pe.poll(8);assert(total==6000)
assert(StasiDebug.playerEconomy("session",90000,100,10)=="accepted")
n=1;pe.poll(10);assert(total==6900 and text:find("Unpaid weapons",1,true))
print("player loadout billing passed")
