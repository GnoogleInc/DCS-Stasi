"""A held Red airframe must not freeze unrelated sorties."""
from pathlib import Path
import unittest
import shutil
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
FLIGHTS=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
DELIVERY=(ROOT/'rebuild/lua/enemy_delivery.lua').read_text()


class EnemyQuarantine(unittest.TestCase):
    def test_no_global_airframe_latch(self):
        self.assertNotIn('enemyAir.blocked',FLIGHTS)
        self.assertNotIn('enemyAir.blocked',DELIVERY)
        self.assertIn('local n,drones=enemyAir.quarantineCount()',FLIGHTS)
        self.assertIn('if heldDelivery>0 then return false end',DELIVERY)
        self.assertIn('enemyAir.pendingSpawn[id]=nil',FLIGHTS)
        self.assertIn('enemyAir.beginSpawn(r,',DELIVERY)

    @unittest.skipUnless(shutil.which('texlua'),'texlua required')
    def test_role_capacity(self):
        source=FLIGHTS.split('function enemyAir.hold(',1)[1].split('function enemyAir.unit(',1)[0]
        script="""local enemyAir={flights={},quarantine={},cooldown={},states={}}
local function warn(_) end
local function log(_) end
local debugSession=string.rep("a",32)
function enemyAir.change(id,state) enemyAir.states[id]=state end
local live={}
Group={getByName=function(name)return live[name] end}
Unit={getByName=function()end}
local function present()return {isExist=function()return true end}end
"""+'function enemyAir.hold('+source+"""
enemyAir.hold('1',{name='u1',group='g1'},'test')
local c,r,d=enemyAir.quarantineCount()
assert(c==0 and r==0 and d==0 and enemyAir.states['1']=='h')
live.g1=present()
c,r,d=enemyAir.quarantineCount()
assert(c==1 and r==0 and d==0)
enemyAir.flights['2']={name='u2',group='g2',recon=true}
live.g2=present()
enemyAir.finish('2','h',5)
c,r,d=enemyAir.quarantineCount()
assert(c==1 and r==1 and d==0 and enemyAir.states['2']=='h')
live.g1=nil
c,r,d=enemyAir.quarantineCount()
assert(c==0 and r==1 and d==0 and enemyAir.states['1']=='h')
"""
        with tempfile.TemporaryDirectory() as tmp:
            file=Path(tmp)/'check.lua'
            file.write_text(script)
            run=subprocess.run(['texlua',str(file)],capture_output=True)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr)


if __name__=='__main__':
    unittest.main()
