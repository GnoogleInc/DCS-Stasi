"""Native warehouse integration with stubbed DCS units and the actual hook."""
import unittest
import checkpoints04
from campaign04 import atomic,encode
from inventory05 import stock_for

MOCK="""
local counts={}
local writes,adds=0,0
local wh={
 getItemCount=function(_,item)return counts[item] or 0 end,
 setItem=function(_,item,n)counts[item]=n;writes=writes+1 end,
 addItem=function(_,item,n)counts[item]=counts[item]+n;adds=adds+1 end}
local b={getWarehouse=function()return wh end}
"""
class Depot(unittest.TestCase):
    runlua=checkpoints04.Checkpoints.runlua
    setUp=checkpoints04.Checkpoints.setUp

    def test_native(self):
        self.runlua('assert(not ready)')
        token=self.c.session
        key='e'*32
        order=dict(id=key,action='supplier',status='submitted',kind='C-130',mass=1250,cost=6500,basket={'mk82':1,'truck':1})
        atomic(self.bridge.root/('market-'+token+'.json'),encode(dict(session=token,orders=[order])))
        self.bridge.path.write_bytes(f'{token}|{key}|supplier|C-130|1|0:0:0:1\n'.encode())
        self.runlua(MOCK+"""
assert(ready)
depot.sync(b,1,true)
assert(writes==4 and depot.ready and depot.stock[4]==24)
counts[depot.items[4]]=19
depot.sync(b,13,false)
assert(writes==4 and depot.stock[4]==19)
os.rename('StasiDebug/restore.txt','held')
DCS.getRealTime=function()return 4 end
cb.onSimulationFrame()
os.rename('held','StasiDebug/restore.txt')
assert(#debugQueue==1 and debugQueue[1].cargo[4]==1)
local q=table.remove(debugQueue,1)
local f={id=q.id,name='transport',kind=q.kind,started=0,retireAt=70,state='retiring',cargo=q.cargo}
debugFlights.transport=f
Group={getByName=function()return nil end}
debugPoll(b,72,false,false)
assert(adds==0)
debugPoll(b,74,true,false)
assert(f.state=='complete' and adds==0)
debugPoll(b,76,true,false)
assert(adds==1 and counts[depot.items[4]]==20)
assert(not depot.deliver(b,paid[q.id],77) and adds==1)
checkpoint(78)
""")
        d=self.c.load()
        self.assertEqual(d['inventory']['mk82'],20)
        self.assertEqual(d['orders'][0]['status'],'complete')
        self.bridge.path.unlink()
        self.runlua('assert(not ready)')
        self.runlua(MOCK+"""
assert(ready and #debugQueue==0)
depot.sync(b,1,true)
assert(depot.stock[4]==20 and adds==0)
""")

    def test_review(self):
        self.runlua('assert(not ready)')
        self.runlua(MOCK+"""
depot.sync(b,1,true)
assert(not depot.parse('1:2:3:4:5','C-130'))
assert(not depot.parse('1:2:3:9999','C-130'))
wh.addItem=function() adds=adds+1 end
local f={id=string.rep('c',32),kind='C-130',name='flight',state='retiring',started=0,retireAt=70,cargo={1,0,0,0}}
debugFlights.flight=f
Group={getByName=function()return nil end}
env.warning=print
debugPoll(b,72,true,false)
assert(f.state=='review' and outcomes[f.id]=='review' and adds==1)
debugPoll(b,74,true,false)
assert(adds==1)
""")

    def test_migration(self):
        old=dict(orders=[dict(status='complete',basket={'mk82':3,'truck':1}),dict(status='lost',basket={'mk82':4})])
        self.assertEqual(stock_for(old)['mk82'],27)
        old['inventory']=dict(stock_for(old),mk82=12)
        self.assertEqual(stock_for(old)['mk82'],12)

if __name__=='__main__':unittest.main()
