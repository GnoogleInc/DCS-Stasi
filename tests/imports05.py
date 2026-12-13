"""Run the actual checkpoint, restore and multi-supplier tracker with DCS stubs."""
import unittest,copy
import checkpoints04
from campaign04 import atomic,encode,validate
from depot05 import MOCK
from market03 import prepare
from manage04 import CONFIG

SPAWN="""
depot.sync(b,1,true)
math.atan2=math.atan2 or math.atan
Unit={Category={AIRPLANE=0,HELICOPTER=1},getDescByName=function()return {category=0}end}
country={id={CJTF_BLUE=1}}
Group={Category={AIRPLANE=0}}
b.getPoint=function()return {x=0,y=0,z=0}end
b.getID=function()return 32 end
coord={LLtoLO=function(lat,lon,alt)return {x=5500+(lat-33.90)*100000,z=-64000,y=alt} end}
land={getSurfaceType=function()return 3 end,getHeight=function()return 800 end}
reserve=function()return {},{},{large={id=6}} end
local planes={}
coalition.addGroup=function(_,_,g)
    local p=g.route.points
    assert(#p==4 and p[3].type=="LandReFuAr" and p[3].action=="LandingReFuAr" and p[3].timeReFuAr==2)
    assert(p[4].y==-64000 and p[3].airdromeId==32)
    planes[#planes+1]=g
    return {}
end
"""

class Imports(unittest.TestCase):
    setUp=checkpoints04.Checkpoints.setUp
    runlua=checkpoints04.Checkpoints.runlua

    def test_three_and_return(self):
        self.runlua('assert(not ready)')
        token=self.c.session
        orders=[dict(id=k*32,action='supplier',status='submitted',kind='C-130',mass=250*i,cost=500*i,basket={'mk82':i}) for i,k in enumerate('abc',1)]
        atomic(self.bridge.root/('market-'+token+'.json'),encode(dict(session=token,orders=orders)))
        self.runlua(MOCK+SPAWN+"""
for i=1,3 do
    local key=string.rep(string.char(96+i),32)
    assert(StasiDebug.submit(debugSession,key,"supplier","C-130",1,"0:0:0:"..i)=="queued")
    debugPoll(b,i*2,true,false)
    local f=paid[key].flight
    assert(f.slot==i and f.origin.y==3800+400*(i-1))
    f.resumePoint={x=2000*i,y=3200,z=-33000,speed=140}
end
assert(not supplierSlot() and #planes==3)
assert(StasiDebug.submit(debugSession,string.rep('e',32),"supplier","C-130",1,"0:0:0:1")=="limit")
checkpoint(10)
""")
        d=self.c.load()
        self.assertEqual(len(d['world']['flight']),3)
        bad=copy.deepcopy(d)
        bad['world']['flight'][1]=bad['world']['flight'][0]
        with self.assertRaises(ValueError):validate(bad)
        self.runlua('assert(not ready)')
        self.runlua(MOCK+SPAWN+"""
assert(#debugQueue==3)
for i=1,3 do
    local q=debugQueue[1]
    assert(q.cargo[4]==i and q.resumePoint.x==i*2000)
    debugPoll(b,i*2,true,false)
    assert(planes[i].units[1].x==i*2000)
end
local targets={}
Group.getByName=function(name)return targets[name] end
for _,f in pairs(debugFlights) do
    local u={getID=function()return f.slot end,isExist=function()return true end,
        getLife=function()return 100 end,getPlayerName=function()end,
        getPoint=function()return f.origin end,getVelocity=function()return {x=140,z=0}end,
        inAir=function()return true end}
    targets[f.name]={getID=u.getID,isExist=u.isExist,getUnit=function()return u end,
        destroy=function()targets[f.name]=nil end}
    f.landed=true
end
for t=70,92,2 do debugPoll(b,t,true,false) end
assert(adds==3 and depot.stock[4]==30 and not next(targets) and supplierSlot()==1)
checkpoint(94)
""")
        done=self.c.load()
        self.assertEqual([o['status'] for o in done['orders']],['complete']*3)
        self.assertEqual(done['inventory']['mk82'],30)
        self.assertIsNone(done['world']['flight'])
        self.runlua('assert(not ready)')
        self.runlua(MOCK+'depot.sync(b,1,true);assert(#debugQueue==0 and adds==0 and depot.stock[4]==30)')

    def test_market_slots(self):
        b=self.bridge
        b.session='b'*32
        b.book=dict(session=b.session,orders=[])
        for i in range(3):
            prepare(b,CONFIG,dict(kind='C-130',basket={'truck':1},revision=i),str(i)*32)
        q=dict(kind='C-130',basket={'truck':1},revision=3)
        with self.assertRaises(RuntimeError):prepare(b,CONFIG,q,'e'*32)
        b.book['orders'][1]['status']='complete'
        prepare(b,CONFIG,q,'e'*32)

if __name__=='__main__':unittest.main()
