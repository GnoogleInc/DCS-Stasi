"""Round trips through the prepared MIZ, DCS hook, actual checkpoint Lua and host."""
import hashlib,subprocess,unittest,zipfile
import checkpoints04
from campaign04 import atomic,encode,validate
from world04 import DEFAULT,clock,prepare,SCRIPT,TEMPLATE,stamp

class World(unittest.TestCase):
    setUp=checkpoints04.Checkpoints.setUp
    runlua=checkpoints04.Checkpoints.runlua

    def use(self,path):
        with zipfile.ZipFile(path) as z:
            self.assertIsNone(z.testzip())
            self.src=z.read(SCRIPT).decode()
            (self.home/'mission.lua').write_bytes(z.read('mission'))

    def test_actual_host(self):
        self.c.setup_world()
        self.c.refresh_world()
        a=self.c.ready_path
        self.use(a)
        digest=hashlib.sha256(a.read_bytes()).digest()
        self.runlua('assert(not ready)')
        self.runlua('assert(ready)')
        session=self.c.session
        order=dict(id='b'*32,action='supplier',status='dispatched',kind='C-130',mass=1000,cost=6000,basket={'truck':1})
        atomic(self.bridge.root/('market-'+session+'.json'),encode(dict(session=session,orders=[order])))
        # Simulate one continuing process after the initial handshake.
        self.src=self.src.replace('log("resume "..boot.." "..worldStamp)','').replace('local ready=false','local ready=true')
        self.runlua('debugSession="'+session+'"\n'+"""
dofile('mission.lua')
depot.desired={16,16,12,24}
env.mission=mission
mission.weather.wind.atGround.speed=5.5
mission.weather.season.temperature=23
fleet.records[2].display={phase="visible",stand={id=45}}
local id=string.rep('b',32)
outcomes[id]='applied'
debugFlights.x={id=id,state='inbound',resumePoint={x=800,z=-27800,y=3100,speed=144}}
checkpoint(47000)
""")
        data=self.c.load()
        self.assertEqual(data['world']['stands'],{'2':45})
        self.assertEqual(data['world']['weather'][0],23)
        self.c.refresh_world()
        b=self.c.ready_path
        self.assertNotEqual(a,b)
        self.assertEqual(hashlib.sha256(a.read_bytes()).digest(),digest)
        self.use(a)
        self.runlua('assert(not ready)')
        self.assertIn('Wrong mission',self.c.message)
        self.use(b)
        self.runlua('assert(not ready)')
        self.runlua("""
assert(ready and campaignOffset==47000)
dofile('mission.lua')
assert(mission.date.Day==5 and mission.start_time==800)
assert(mission.weather.wind.atGround.speed==5.5 and mission.weather.season.temperature==23)
assert(fleet.records[2].homeStand==45)
local rows={{id=1,kind=72,free=true,x=0,z=1},{id=45,kind=72,free=true,x=200,z=1}}
assert(Parking.choose(rows,{},'plane',8,function()return true end,{},45).id==45)
assert(Parking.choose(rows,{},'plane',8,function(s)return s.id~=45 end,{},45).id==1)
assert(#debugQueue==1 and debugQueue[1].resumePoint.z==-27800)
math.atan2=math.atan2 or math.atan
Unit={Category={AIRPLANE=0,HELICOPTER=1},getDescByName=function()return {category=0}end}
country={id={CJTF_BLUE=1}};Group={Category={AIRPLANE=0}}
local base={getPoint=function()return {x=0,y=0,z=0}end,getID=function()return 32 end}
coord={LLtoLO=function()return {x=5500,z=-64000,y=3800} end}
land={getSurfaceType=function()return 3 end,getHeight=function()return 800 end}
local spawns=0
coalition.addGroup=function(_,_,g)
    spawns=spawns+1
    assert(g.units[1].y==-27800 and g.units[1].speed==144)
    assert(#g.route.points==4 and g.route.points[3].type=="LandReFuAr" and g.route.points[3].airdromeId==32 and g.route.points[2].speed==125)
    return {}
end
reserve=function() return {},{},{large={id=6}} end
debugPoll(base,20,true,false)
debugPoll(base,22,true,false)
assert(spawns==1 and outcomes[string.rep('b',32)]=='applied')
""")
        self.c.refresh_world()
        self.assertEqual(self.c.ready_path,a)

    def test_player_and_short_final(self):
        self.runlua('assert(not ready)')
        self.runlua("""
local reads=0
local base={getParking=function()
    reads=reads+1
    return {{Term_Type=72,Term_Index=15,vTerminalPos={x=50,z=12}}}
end,getPoint=function()return {x=0,y=0,z=0}end,getID=function()return 32 end}
local player={kind='Su-25T',near=true,point={x=50,z=13}}
assert(reconcile(base,{pilot=player}))
assert(active.pilot.lastStand==15)
player.point={x=90,z=50}
assert(reconcile(base,{pilot=player}))
assert(not active.pilot.lastStand and reads==1)
player.point={x=50,z=13}
assert(reconcile(base,{pilot=player}))
math.atan2=math.atan2 or math.atan
Unit={Category={AIRPLANE=0,HELICOPTER=1},getDescByName=function()return {category=0}end}
country={id={CJTF_BLUE=1}};Group={Category={AIRPLANE=0}}
coord={LLtoLO=function()return {x=5500,z=-64000,y=3800} end}
land={getSurfaceType=function()return 3 end,getHeight=function()return 800 end}
coalition.addGroup=function(_,_,g)
    assert(g.units[1].y==-64000 and #g.route.points==3)
    return {}
end
local ok=startSupplier(base,{quantity=1,kind='C-130',id=string.rep('d',32),
    resumePoint={x=50,y=900,z=2000,speed=100}},15)
assert(ok)
checkpoint(60)
""")
        self.assertIn(15,self.c.load()['world']['stands'].values())

    def test_legacy_and_bounds(self):
        data=dict(version=1,theatre='Syria',seconds=0,fleet='a:Su-25T',orders=[])
        validate(data)
        self.assertEqual(clock(46200).isoformat(),'2020-06-05T00:00:00')
        self.assertEqual(clock(86400*211).year,2021)
        data.update(version=2,world=dict(stands={},flight=None,weather=DEFAULT.copy()))
        validate(data)
        data['world']['weather'][0]=999
        with self.assertRaises(ValueError):validate(data)
        data['world']['weather'][0]=29
        data['world']['stands']={'2':45}
        with self.assertRaises(ValueError):validate(data)
        data['world']['stands']={}
        data['world']['flight']=['b'*32,0,3000,15000,120]
        with self.assertRaises(ValueError):validate(data)

    def test_staging(self):
        self.c.setup_world()
        self.c.begin('a'*32)
        self.c.commit(125,'a:Su-25T;')
        self.c.refresh_world()
        self.assertEqual(self.c.world_seconds,125)
        self.c.command(dict(revision=self.c.revision,session=self.c.session,action='new'))
        self.c.refresh_world()
        self.assertEqual(self.c.world_seconds,0)
        self.c.command(dict(revision=self.c.revision,session=self.c.session,action='cancel'))
        self.c.refresh_world()
        self.assertEqual(self.c.world_seconds,125)

if __name__=='__main__':unittest.main()
