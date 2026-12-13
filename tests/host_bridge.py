"""Offline integration against the shipped 05c Lua. Run with python tests/host_bridge.py."""
import json, shutil, subprocess, sys, tempfile, threading, unittest, zipfile
from pathlib import Path
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
from launch03 import installed_debug_hook, MISSION
from commander03 import Reader, handler, CONFIG
from debug_bridge import DebugBridge

class Host(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home=Path(tmp.name)
        self.log=self.home/'Logs/dcs.log'
        self.log.parent.mkdir()
        self.now=0
        self.reader=Reader(self.log,lambda:self.now)
        self.bridge=DebugBridge(self.reader,CONFIG['aircraft_prices'],lambda:self.now)
        self.session='a'*32
        self.frame(0)
        self.bridge.status()
        self.frame(15)
        self.assertTrue(self.bridge.status()['enabled'])

    def frame(self,t):
        with self.log.open('a') as f:
            print('[STASI-05c] debug ready session='+self.session,file=f)
            print(f'[STASI-05c] elapsed={t} heartbeat Rayak | stock=Su-25T:4 | occupied=0 | parked=0 | held=0 | lost=0',file=f)

    def test_uncertain(self):
        b=self.bridge
        r=b.submit(dict(action='add',kind='Su-25T',quantity=1))
        data=self.log.read_bytes()
        self.log.unlink()
        self.assertTrue(b.status()['pending'])
        self.log.write_bytes(data+b'x'*530000+b'\n')
        self.assertTrue(b.status()['pending'])
        self.frame(30)
        self.now=91
        self.assertEqual(b.status()['last']['result'],'review')
        with self.log.open('a') as f:
            print(f"[STASI-05c] debug ack session={self.session} id={r['id']} result=review detail=uncertain",file=f)
        self.assertFalse(b.status()['enabled'])
        self.assertFalse(b.path.exists())
        self.session='b'*32
        self.frame(45)
        self.assertTrue(b.status()['enabled'])
        self.now+=36
        self.assertFalse(b.status()['enabled'])

    def test_hook_ownership(self):
        p=self.home/'Scripts/Hooks/StasiDebugHook.lua'
        with installed_debug_hook(self.bridge):
            with installed_debug_hook(self.bridge):
                self.assertTrue(p.exists())
            self.assertTrue(p.exists())
        self.assertFalse(p.exists())

    def test_http(self):
        self.run_command(False)

    def test_supplier_separate_environments(self):
        self.run_command(True)

    def run_command(self,supplier):
        command = (dict(action='supplier',kind='C-130J-30',quantity=1) if supplier else
                   dict(action='add',kind='Su-25T',quantity=2))
        b=self.bridge
        server=ThreadingHTTPServer(('127.0.0.1',0),handler(self.reader,b))
        threading.Thread(target=server.serve_forever,daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        port=server.server_port
        def call(path,expected,**headers):
            c=HTTPConnection('127.0.0.1',port,timeout=3)
            if headers:
                c.request('POST',path,json.dumps(command),headers)
            else:
                c.request('GET',path)
            r=c.getresponse()
            data=r.read().decode()
            c.close()
            self.assertEqual(r.status,expected,data)
            return data
        self.assertIn(b.token,call('/',200))
        for path in ['state','catalog','reference','debug']:
            json.loads(call('/api/'+path,200))
        h={'Origin':f'http://127.0.0.1:{port}','Content-Type':'application/json','X-Stasi-Debug':b.token,'X-Stasi-Session':self.session}
        call('/api/debug',403,**dict(h,Origin='http://example.org'))
        call('/api/debug',409,**{**h,'X-Stasi-Session':'b'*32})
        call('/api/debug',202,**h)
        call('/api/debug',409,**h)
        if not shutil.which('texlua'):
            self.skipTest('texlua required for hook portion')
        with zipfile.ZipFile(MISSION) as z:
            src=z.read('l10n/DEFAULT/foundation.lua').decode()
        # Run the original queue, ledger and poll with no DCS native calls.
        lua=src[:src.index('-- Capacity-aware')]+"""
local fleet=Fleet.new()
local function spec() return true end
local function reserve() return {},{},{large={id=6}} end
local retired=0
local function retire(r,d) retired=retired+1;r.display=nil;return true end
local function log(s) print('[STASI-05c] '..s) end
"""+src[src.index('-- Host debug controls'):src.index('world.addEventHandler',src.index('local function debugPoll'))]
        lua+="""
debugSession=string.rep('a',32)
local time,calls=0,0
package.loaded.lfs={writedir=function() return './' end}
DCS={isServer=function() return true end,getRealTime=function() time=time+1 return time end,
 setUserCallbacks=function(cb) callbacks=cb end}
net={dostring_in=function(where,code)
 assert(where=='mission')
 calls=calls+1
 if calls==1 then return nil,false end
 local env=_G
 if split then
    env={a_do_script=function(inner)
        local value=assert(load(inner))()
        assert(type(value)=='string')
        return value
    end}
 end
 local result=assert(load(code,'trigger','t',env))()
 if calls==2 then error('lost reply') end
 return result,true
end}
dofile('Scripts/Hooks/StasiDebugHook.lua')
for i=1,6 do callbacks.onSimulationFrame() end
assert(calls==3 and #debugQueue==1)
if split then
    math.atan2=math.atan2 or math.atan
    country={id={CJTF_BLUE=1}}
    Group={Category={AIRPLANE=0}}
    local water=false
    coord={LLtoLO=function(lat,lon,alt)
        assert(lat==33.90 and lon==35.30 and alt==3800)
        return {x=5500,z=-64000,y=alt}
    end}
    land={getHeight=function() return 900 end,getSurfaceType=function(p)
        assert(p.x==5500 and p.y==-64000)
        return water and 3 or 1
    end}
    local spawned=0
    coalition={addGroup=function(_,_,g)
        assert(g.units[1].type=='C-130J-30')
        local points=g.route.points
        assert(points[1].x==5500 and points[1].y==-64000 and points[1].alt==3800)
        assert(g.units[1].x==points[1].x and g.units[1].y==points[1].y and g.units[1].heading>0)
        assert(#points==3 and points[3].airdromeId==1 and points[3].type=="Land")
        local range=math.sqrt(points[2].x^2+points[2].y^2)
        if compactEnabled then assert(points[2].speed==125 and math.abs(range-16000)<1)
        else assert(points[2].speed==155 and math.abs(range-28000)<1) end
        for n,id in ipairs({"SetImmortal","SetInvisible","SetUnlimitedFuel"}) do
            local task=points[1].task.params.tasks[n]
            assert(task.enabled and task.params.action.id==id and task.params.action.params.value)
        end
        spawned=spawned+1
        return {}
    end}
    local base={getPoint=function()return {x=0,y=0,z=0}end,getID=function()return 1 end}
    assert(not startSupplier(base,debugQueue[1],16))
    water=true
    debugPoll(base,18,false,false)
    assert(spawned==0)
    for i,id in ipairs({6,12,4,11}) do fleet.records[i].display={phase="visible",stand={id=id}} end
    for i=1,4 do
        debugPoll(base,18+i*2,true,false)
        assert(retired==i and spawned==0 and fleet.records[i].state=="available")
    end
    debugPoll(base,28,true,false)
    debugPoll(base,30,true,false);assert(arrivalActive())
    assert(spawned==1)
    compactEnabled=false
    debugFlights={}
    assert(startSupplier(base,{kind='C-130J-30',id=string.rep('f',32),quantity=1},30))
    assert(spawned==2)
    debugFlights={}
    reserve=function()return {},{},{} end
    local blocked=string.rep('e',32)
    debugQueue[1]={kind='C-130',action='supplier',quantity=1,id=blocked}
    debugPoll(base,32,true,false)
    assert(spawned==2 and outcomes[blocked]=='rejected' and #debugQueue==0)
else
    debugPoll({},20,true,false)
    assert(Fleet.counts(fleet)['Su-25T']==6)
end
"""
        lua='split='+str(supplier).lower()+'\n'+lua
        (self.home/'test.lua').write_text(lua,encoding='utf8')
        with installed_debug_hook(b):
            run=subprocess.run(['texlua','test.lua'],cwd=self.home,capture_output=True)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr)
            self.assertIn('duplicate',b.status()['last']['detail'])
            with self.log.open('ab') as f:f.write(run.stdout)
            self.assertEqual(json.loads(call('/api/state',200))['ack'],'applied')
            state=json.loads(call('/api/debug',200))
            self.assertEqual(state['last']['result'],'applied')
            self.assertTrue(state['enabled'])
            if supplier:
                self.assertEqual(state['flights'][0]['state'],'inbound')

if __name__=='__main__':
    unittest.main()
