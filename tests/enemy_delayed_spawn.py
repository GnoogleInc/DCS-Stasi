"""Delayed Red native registration, mocked DCS API."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
SOURCE=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()

class Spawn(unittest.TestCase):
    def test_native_spawn_fields(self):
        for path in ('enemy_flights.lua','enemy_delivery.lua'):
            source=(ROOT/'rebuild/lua'/path).read_text()
            self.assertIn('alt_type="BARO",speed=departure.speed,heading=stand.heading,\n        callsign=',source)
            self.assertIn('parking=stand.id and tostring(stand.id) or nil',source)
            self.assertIn('enemyAir.departure(b,info,r.id,',source)

    @unittest.skipUnless(shutil.which('texlua'),'texlua required')
    def test_delayed_registration(self):
        body=SOURCE.split('function enemyAir.beginSpawn(',1)[1].split('function enemyAir.launch(',1)[0]
        mock=r'''
local enemyAir={pendingSpawn={},flights={},modelRetry={},states={},qrfServed={},qrfCooldown={},departureFloor={},cooldown={},drones={model=true}}
Fleet={}
function finite(n)return type(n)=="number" end
local debugSession=string.rep("a",32)
local function log()end
local function warn()end
function enemyAir.change(id,state)enemyAir.states[id]=state end
function enemyAir.hold(id,r,why)enemyAir.states[id]="h";enemyAir.reason=why end
country={id={CJTF_RED=1}}
local visible=false
local g={isExist=function()return true end,getName=function()return "group" end,getID=function()return 7 end,getController=function()return {} end,destroy=function()visible=false end}
local u={isExist=function()return true end,getName=function()return "unit" end,getPlayerName=function()end,getTypeName=function()return "model" end,getCoalition=function()return 1 end,getGroup=function()return g end,getAmmo=function()return {{desc={category=1},count=2}} end,getID=function()return 9 end,inAir=function()return false end}
Group={Category={AIRPLANE=0,HELICOPTER=1},getByName=function()if visible then return g end end}
Unit={getByName=function()if visible then return u end end}
coalition={side={RED=1},addGroup=function()return g end}
Weapon={Category={MISSILE=1,SHELL=0}}
'''
        check=r'''
local row={id="1",base=1,model="model"}
local data={name="group",route={points={{}}},units={{name="unit",type="model",x=0,y=0,alt=100,speed=0,parking="1",callsign=101,alt_type="BARO"}}}
assert(enemyAir.beginSpawn(row,{name="unit",group="group",expectedMissiles=2},data,0,0))
assert(not enemyAir.states["1"] and not enemyAir.flights["1"])
assert(not enemyAir.observeSpawn(9,true))
assert(not enemyAir.observeSpawn(10,true))
visible=true
assert(enemyAir.observeSpawn(12,true))
assert(enemyAir.states["1"]=="p" and enemyAir.flights["1"].unitId==9)
assert(not enemyAir.pendingSpawn["1"])
visible=false
row.id="2"
enemyAir.beginSpawn(row,{name="unit",group="group",recon=true},data,0,20)
assert(not enemyAir.observeSpawn(30,true))
assert(enemyAir.observeSpawn(60,true))
assert(enemyAir.states["2"]=="h" and enemyAir.modelRetry.model==660)
-- A failed parking start with no birth and repeated complete absence
-- advances to runway without manufacturing a new aircraft or marking lost.
row.id="3"
enemyAir.beginSpawn(row,{name="unit",group="group",departure="parking"},data,0,100)
assert(not enemyAir.observeSpawn(110,true))
assert(not enemyAir.observeSpawn(120,true))
assert(not enemyAir.observeSpawn(130,true))
assert(enemyAir.observeSpawn(140,true))
assert(enemyAir.departureFloor["3"]==2 and not enemyAir.states["3"] and not enemyAir.pendingSpawn["3"])
-- The final airborne mode is bounded: no unlimited spawning.
row.id="4"
enemyAir.beginSpawn(row,{name="unit",group="group",departure="air"},data,0,200)
assert(not enemyAir.observeSpawn(210,true))
assert(not enemyAir.observeSpawn(220,true))
assert(enemyAir.observeSpawn(240,true))
assert(enemyAir.states["4"]=="h")
-- A birth followed by disappearance must not be treated as a failed start.
row.id="5"
enemyAir.beginSpawn(row,{name="unit",group="group",departure="parking",everPresent=true},data,0,300)
assert(not enemyAir.observeSpawn(310,true))
assert(not enemyAir.observeSpawn(320,true))
assert(enemyAir.observeSpawn(340,true))
assert(enemyAir.states["5"]=="h" and not enemyAir.departureFloor["5"])
-- A clean unarmed drone may have no ammo table; a combat loadout may not.
visible=true
u.getAmmo=function()return nil end
local drone={group="group",name="unit",model="model",recon=true,cleanRecon=true}
assert(enemyAir.verifySpawn(drone)==u and drone.ammoUnavailable)
local armed={group="group",name="unit",model="model",expectedMissiles=2}
local found,reason=enemyAir.verifySpawn(armed)
assert(not found and reason=="ammunition not ready")
u.getAmmo=function()return {{desc={category=1},count=1}} end
assert(not enemyAir.verifySpawn(drone))
'''
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'spawn.lua'
            manager=(ROOT/'rebuild/lua/aircraft_manager.lua').read_text()
            p.write_text(mock+manager+'\nfunction enemyAir.beginSpawn('+body+check)
            result=subprocess.run(['texlua',str(p)],capture_output=True)
            self.assertEqual(result.returncode,0,result.stdout+result.stderr)

if __name__=='__main__':
    unittest.main()
