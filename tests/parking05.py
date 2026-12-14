"""Guaranteed paid cargo through packaged Lua, host checkpoints and rehosting."""
import unittest
import checkpoints04
from campaign04 import atomic,encode
from depot05 import MOCK
import release

KEY='d'*32
ORDER="""
depot.sync(b,1,true)
local id=string.rep("d",32)
assert(StasiDebug.submit(debugSession,id,"supplier","C-130",1,"0:0:0:1")=="queued")
assert(StasiDebug.submit(debugSession,id,"supplier","C-130",1,"0:0:0:1")=="duplicate")
"""
FLIGHT="""
local q=table.remove(debugQueue,1)
local f={id=id,name='cargo',kind='C-130',started=0,deadline=3000,state='inbound',cargo=q.cargo}
debugFlights.cargo=f
paid[id].flight=f
local gone=false
local u={getID=function()return 8 end,getName=function()return 'cargo_1' end,
isExist=function()return true end,getLife=function()return 100 end,
getPlayerName=function()end,inAir=function()return false end,
getVelocity=function()return {x=23,z=0} end,getPoint=function()return {x=1,y=0,z=1} end}
local g={getID=function()return 9 end,isExist=u.isExist,getUnit=function()return u end}
Group={getByName=function()if not gone then return g end end}
b.getName=function()return 'Rayak' end
b.getPoint=function()return {x=0,y=0,z=0} end
land={getHeight=function()return 0 end}
local function event(id,t) observer:onEvent({id=id,time=t,initiator=u,place=b}) end
debugPoll(b,60,true,false)
assert(adds==0)
"""
VERIFY="""
assert(outcomes[id]=='complete' and adds==1 and depot.stock[4]==25)
debugPoll(b,1200,true,false)
assert(adds==1 and outcomes[id]=='complete')
checkpoint(1200)
"""

class Guaranteed(unittest.TestCase):
    setUp=checkpoints04.Checkpoints.setUp
    runlua=checkpoints04.Checkpoints.runlua

    def scenario(self,body,adds=1):
        self.runlua('assert(not ready)')
        order=dict(id=KEY,action='supplier',status='submitted',kind='C-130',mass=1250,cost=6500,basket={'mk82':1,'truck':1})
        atomic(self.bridge.root/('market-'+self.c.session+'.json'),encode(dict(session=self.c.session,orders=[order])))
        self.src="""world.event={S_EVENT_LAND=1,S_EVENT_RUNWAY_TOUCH=2,S_EVENT_CRASH=3,S_EVENT_DEAD=4}
world.addEventHandler=function(handler) observer=handler end
"""+self.src
        self.runlua(MOCK+ORDER+body+VERIFY.replace('adds==1',f'adds=={adds}'))
        data=self.c.load()
        self.assertEqual(data['inventory']['mk82'],25)
        self.assertEqual(data['orders'][0]['status'],'complete')
        self.assertEqual(data['orders'][0]['basket']['truck'],1)

    def test_land_then_disappear(self):
        self.scenario(FLIGHT+"""
event(2,752);debugPoll(b,752,true,false)
assert(adds==1)
event(1,767.66);debugPoll(b,768,true,false)
assert(adds==1 and not f.finished)
gone=true;debugPoll(b,774,true,false);debugPoll(b,834,true,false)
""")

    def test_saved_receipt_after_log_rollover(self):
        self.scenario("reserve=function()return {},{},{} end;debugPoll(b,2,true,false);debugPoll(b,4,true,false)")
        self.log.write_text(f'{release.prefix().decode()}debug ready session={self.c.session}\n')
        self.bridge.reader.snapshot=lambda:dict(release=release.CURRENT,status='recent')
        self.bridge.session=self.c.session
        self.bridge.pending=dict(id=KEY)
        self.bridge.status()
        self.assertIsNone(self.bridge.pending)
        self.assertEqual(self.bridge.book['orders'][0]['status'],'complete')

    def test_crash_before_landing(self):
        self.scenario(FLIGHT+"event(3,100);debugPoll(b,102,true,false)")

    def test_missing_reappeared_retired(self):
        self.scenario(FLIGHT+"""
gone=true;debugPoll(b,70,true,false);debugPoll(b,130,true,false)
assert(adds==1)
gone=false;debugPoll(b,140,true,false)
gone=true;f.state='retiring';debugPoll(b,150,true,false)
""")

    def test_inflight_timeout(self):
        self.scenario(FLIGHT+"debugPoll(b,899,true,false);assert(adds==0);debugPoll(b,900,true,false)")

    def test_no_parking(self):
        self.scenario("reserve=function()return {},{},{} end;debugPoll(b,2,true,false);debugPoll(b,4,true,false)")

    def test_failed_spawn(self):
        self.scenario("""
prepareArrival=function()return true end
startSupplier=function()error('model unavailable')end
debugPoll(b,2,true,false);debugPoll(b,4,true,false)
""")

    def test_timeout_in_queue(self):
        self.scenario("debugPoll(b,900,false,true);assert(#debugQueue==0 and depot.blocked)",adds=0)

    def test_partial_write_restores_absolute_count(self):
        self.scenario(FLIGHT+"""
env.warning=print
wh.addItem=function(_,k,n) adds=adds+1;counts[k]=counts[k]+n;error('lost response') end
event(3,100);debugPoll(b,102,true,false)
assert(depot.blocked)
""")
        self.runlua('assert(not ready)')
        self.runlua(MOCK+"""
assert(ready and #debugQueue==0)
depot.sync(b,1,true)
assert(depot.stock[4]==25 and adds==0)
""")

if __name__=='__main__':unittest.main()
