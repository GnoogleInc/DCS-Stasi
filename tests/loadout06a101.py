"""Exercise both sides of the mission / server spectator decision in Lua 5.1."""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
from lupa import lua51

sys.path.insert(0,'rebuild')
import campaign04, commander03, economy05, enemy06, release, world04

data=dict(fleet='new',seconds=0,orders=[])
cfg=commander03.CONFIG
assert economy05.initial(data,cfg)['cash']==commander03.REFERENCE['budget']==500000
assert enemy06.initial(data,cfg)['cash']==250000
assert economy05.red_reserve(cfg,25)==62500
stock=campaign04.inventory_view(data)['fleet']
assert stock['A-10C_2']==2 and stock['A-10A']==2 and 'A-10C' not in stock
assert 'A-10C' in cfg['aircraft_prices']
with TemporaryDirectory() as folder:
    mission=Path(folder)/release.host_name('A')
    world04.prepare(mission,data)
    with ZipFile(mission) as f:
        source=f.read(release.SCRIPT).decode()
assert '["A-10C_2"]=2' in source and '["A-10C"]=2' not in source
body=source[source.index('local playerEconomy='):source.index('local function tick(_,now)')]
hook=Path('rebuild/StasiDebugHook.lua').read_text()
lua=lua51.LuaRuntime()
lua.execute('''
StasiDebug={};ready=true;debugSession="test";Fleet={};BLUE=2
function spec()return true end
function key()return "aircraft1" end
function log(s)end
trigger={action={outTextForUnit=function()end}}
local count=2
local u={getPlayerName=function()return "pilot" end,getTypeName=function()return "A-10C_2" end,
    getID=function()return 1 end,inAir=function()return false end,
    getAmmo=function()return {{desc={typeName="test",category=1},count=count}} end}
coalition={getPlayers=function()return {u}end}
''' +body+'''
local startupSession=debugSession
local startupStage="ready"
local forced=0
local roster={3}
net={get_player_list=function()return roster end,
     get_player_info=function()return {side=2,name="pilot",slot="11"} end,
     dostring_in=function()return StasiDebug.unaffordablePlayers(debugSession) end,
     force_player_slot=function()forced=forced+1 end}
''' +hook[hook.index('local function startupSlotAllowed'):hook.index('local forcing=')]+
hook[hook.index('local function enforceUnaffordable'):hook.index('function callbacks.onSimulationFrame')]+'''
local function budget(n,paid)
    assert(StasiDebug.playerEconomy(debugSession,n,0,0,n,paid,0)=="accepted")
end
local function observe(t)
    playerEconomy.observe(u,t)
    enforceUnaffordable()
end
budget(3000,0)
observe(0);observe(2);observe(4)
assert(forced==0 and playerEconomy.total==0)
-- Funds arrive after confirmation and before the hook sees the old rejection.
playerEconomy.observe(u,6);budget(4000,0);enforceUnaffordable()
observe(8);observe(10)
assert(forced==0 and playerEconomy.total==4000 and playerEconomy.available()==0)
-- Acknowledging payment must not charge the same stores twice.
budget(2000,4000);observe(12)
count=4;observe(14);playerEconomy.observe(u,20)
count=3;enforceUnaffordable();observe(22)
assert(forced==0 and playerEconomy.total==6000)
-- A persistently unaffordable addition is still rejected, only for a unique pilot.
count=4;observe(24);observe(26);observe(28)
roster={3,4};observe(30);assert(forced==0)
roster={3};enforceUnaffordable()
assert(forced==1 and playerEconomy.total==6000)
''')
print(release.THEATRE,'opening stock, balances, live hook rechecks and billing passed')
