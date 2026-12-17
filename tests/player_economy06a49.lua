-- Test the actual Lua module with a small generated price table.
local f=assert(io.open("rebuild/lua/player_economy.lua"))
local source=f:read("*a");f:close()
source=source:gsub("__PRICES__", '{{"weapons.missiles.TEST","Test missile",1000}}')
ready=true;debugSession="session";BLUE=2;StasiDebug={}
local total=0
function log(s) if s:find("player weapon charges",1,true) then total=tonumber(s:match("(%d+)$")) end end
function key(u) return "test#"..u:getID() end
function spec(k)return k=="test-aircraft" end
local text
trigger={action={outTextForUnit=function(id,msg) assert(id==10);text=msg end}}
local n=4
local u={}
function u:getPlayerName() return "player" end
function u:getID() return 10 end
function u:getTypeName() return "test-aircraft" end
function u:getAmmo() return {{count=n,desc={typeName="weapons.missiles.TEST",category=1}},{count=100,desc={typeName="shell",category=0}}} end
coalition={getPlayers=function() return {u,u} end}
local pe=assert(load(source.."\nreturn playerEconomy"))()
assert(StasiDebug.playerEconomy("session",100000,0,0,100000,0)=="accepted")
pe.poll(0);assert(total==4000 and text:find("4,000",1,true) and pe.available()==96000)
n=2;pe.poll(2);assert(total==4000)
n=4;pe.poll(4);assert(total==6000 and pe.available()==94000)
pe.poll(6);assert(total==6000)
n=0;pe.poll(8);assert(total==6000)
assert(StasiDebug.playerEconomy("session",90000,100,10,89900,6000)=="accepted")
n=1;pe.poll(10);assert(total==6900 and text:find("Unpaid weapons",1,true))
-- No budget reservation for rejected stores; same-unit repeatedly observed
-- rejected player appears on the hook's current eviction list.
assert(StasiDebug.playerEconomy("session",900,0,10,900,6900)=="accepted")
n=3;pe.poll(12);assert(total==6900)
assert(StasiDebug.unaffordablePlayers("session")=="706c61796572")
pe.poll(14);assert(total==6900)
assert(StasiDebug.unaffordablePlayers("old")=="")
coalition.getPlayers=function()return {}end
pe.poll(16);assert(StasiDebug.unaffordablePlayers("session")=="")
print("player loadout billing, local pending budget and unaffordable rejection passed")

-- Hook only moves a currently active Blue pilot with a rejected loadout.
local hook=assert(io.open("rebuild/StasiDebugHook.lua"));local code=hook:read("*a");hook:close()
local rejected=assert(code:match("(local function enforceUnaffordable%(%).-)%s*function callbacks.onSimulationFrame"))
startupStage="ready";startupSession="session"
function startupSlotAllowed(side,slot)return side==0 or slot=="" end
local forced={}
net={dostring_in=function()return "706c61796572" end,get_player_list=function()return {1,2,3} end,
 get_player_info=function(id)return ({[1]={name="player",side=2,slot="1"},[2]={name="other",side=2,slot="2"},[3]={name="player",side=0,slot=""}})[id]end,
 send_chat_to=function()end,force_player_slot=function(id,side,slot)assert(side==0 and slot=="");forced[#forced+1]=id end}
assert(load(rejected.."\nreturn enforceUnaffordable"))()()
assert(#forced==1 and forced[1]==1)
print("Host hook spectator enforcement passed")
