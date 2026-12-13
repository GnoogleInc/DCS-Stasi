"""Reproduce the 04a Rayak failure with the packaged mission, hook and host."""
import unittest
import checkpoints04
from campaign04 import atomic,encode
from depot05 import MOCK

KEY='d'*32
WARNING=b"2026-12-13 18:41:51.612 WARNING APP (Main): Rayak: No parking place for 'C-130' '\xff'"

class Parking(unittest.TestCase):
    setUp=checkpoints04.Checkpoints.setUp
    runlua=checkpoints04.Checkpoints.runlua

    def start(self):
        self.runlua('assert(not ready)')
        self.prefix=f'[STASI-05c] parking {self.c.session} {KEY} 1 C-130 '.encode()
        order=dict(id=KEY,action='supplier',status='submitted',kind='C-130',mass=1250,cost=6500,basket={'mk82':1,'truck':1})
        atomic(self.bridge.root/('market-'+self.c.session+'.json'),encode(dict(session=self.c.session,orders=[order])))
        self.src="""world.event={S_EVENT_LAND=1,S_EVENT_RUNWAY_TOUCH=2,S_EVENT_CRASH=3,S_EVENT_DEAD=4}
world.addEventHandler=function(handler) observer=handler end
"""+self.src

    def test_warning_scope(self):
        self.start()
        for line in (WARNING,self.prefix+b'land',WARNING.replace(b'Rayak',b'Other'),
                     WARNING.replace(b'C-130',b'C-130J-30'),b'chat '+WARNING,self.prefix+b'missing',
                     self.prefix+b'land',WARNING,self.prefix.replace(b' 1 ',b' 2 ')+b'missing',
                     self.prefix.replace(KEY.encode(),b'b'*32)+b'missing'):
            self.c.line(line)
            self.assertFalse(self.c.parking.exists())
        self.c.line(self.prefix+b'missing')
        self.assertEqual(self.c.parking.read_text(),self.c.session+'|'+KEY+'|1')

    def scenario(self,finish):
        self.start()
        with self.log.open('ab') as log:
            log.write(self.prefix+b'land\n'+WARNING+b'\n'+self.prefix+b'missing\n')
        self.c.poll()
        self.assertTrue(self.c.parking.exists())
        self.runlua(MOCK+"""
depot.sync(b,1,true)
local f={id=string.rep('d',32),name='cargo',kind='C-130',started=0,deadline=3000,state='inbound',cargo={0,0,0,1}}
debugFlights.cargo=f
local gone=false
local u={getID=function()return 8 end,getName=function()return 'cargo_1' end,
isExist=function()return true end,getLife=function()return 100 end,
getPlayerName=function()end,inAir=function()return false end,
getVelocity=function()return {x=23,z=0} end,getPoint=function()return {x=1,z=1} end}
local g={getID=function()return 9 end,isExist=u.isExist,getUnit=function()return u end}
Group={getByName=function()if not gone then return g end end}
b.getName=function()return 'Rayak' end
local function event(id,t) observer:onEvent({id=id,time=t,initiator=u,place=b}) end
event(2,752);debugPoll(b,752,true,false)
assert(not f.landed and f.state=='touchdown')
event(1,767.66);debugPoll(b,768,true,false)
assert(f.state=='taxiing' and f.attempt==1)
gone=true;debugPoll(b,774,true,false)
assert(f.eligible and not f.noParking)
assert(StasiDebug.noParking('wrong',f.id,1)=='stale')
assert(StasiDebug.noParking(debugSession,f.id,2)=='stale')
os.rename('StasiDebug/restore.txt','held')
DCS.getRealTime=function()return 4 end
cb.onSimulationFrame()
os.rename("held","StasiDebug/restore.txt")
assert(f.noParking and adds==0)
debugPoll(b,832,true,false)
assert(adds==0)
"""+finish)

    def test_once_and_saved(self):
        self.scenario("""
debugPoll(b,834,false,false);debugPoll(b,836,true,true)
assert(adds==0)
debugPoll(b,838,true,false);debugPoll(b,840,true,false)
assert(f.state=='complete' and adds==1 and depot.stock[4]==25)
assert(StasiDebug.noParking(debugSession,f.id,1)=='stale')
checkpoint(840)
""")
        data=self.c.load()
        self.assertEqual(data['inventory']['mk82'],25)
        self.assertEqual(data['orders'][0]['status'],'complete')
        self.assertEqual(data['orders'][0]['basket']['truck'],1)

    def test_crash(self):
        self.scenario("event(3,833);debugPoll(b,834,true,false);assert(f.state=='lost' and adds==0)")

    def test_reappeared(self):
        self.scenario("""
gone=false;debugPoll(b,834,true,false)
gone=true;debugPoll(b,836,true,false);debugPoll(b,896,true,false)
assert(f.state=='review' and adds==0)
""")

    def test_write_failure(self):
        self.scenario("""
env.warning=print
wh.addItem=function()adds=adds+1 end
debugPoll(b,834,true,false);debugPoll(b,836,true,false)
assert(f.state=='review' and adds==1)
""")

if __name__=='__main__':unittest.main()
