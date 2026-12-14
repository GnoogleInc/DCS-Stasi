"""Exercise actual packaged 05e code, real hook, log stream and disk snapshots."""
import hashlib
from unittest.mock import patch
import json,subprocess,sys,tempfile,unittest,zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
from campaign04 import Campaign,atomic,encode,read
from debug_bridge import DebugBridge
from commander03 import Reader,CONFIG
from launch03 import MISSION
import release
import warehouse_catalog
import opening_stock
import ground06

class Checkpoints(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home=Path(tmp.name)
        self.bridge=DebugBridge(Reader(self.home/'Logs/dcs.log'),CONFIG['aircraft_prices'])
        self.log=self.bridge.reader.path
        self.log.parent.mkdir()
        self.c=Campaign(self.bridge)
        with zipfile.ZipFile(MISSION) as z:
            self.src=ground06.patch_runtime(opening_stock.patch_runtime(warehouse_catalog.patch_runtime(z.read(release.SCRIPT)))).decode()
        (self.home/'hook.lua').write_bytes((ROOT/'rebuild/StasiDebugHook.lua').read_bytes())

    def runlua(self,body):
        src="""
local clock=0
timer={getTime=function()return clock end,scheduleFunction=function()end}
coalition={side={BLUE=2},getPlayers=function() return {} end}
world={event={},addEventHandler=function()end}
env={info=print,warning=error}
missionCommands={addCommandForCoalition=function(_,label,path,fn)
 if label:find('Save campaign') then manual=fn end end}
package.loaded.lfs={writedir=function()return './' end}
DCS={isServer=function()return true end,getRealTime=function()return 2 end,
setUserCallbacks=function(x) cb=x end}
net={dostring_in=function(where,code)
 local env={a_do_script=function(inner)return assert(load(inner))() end}
 return assert(load(code,'trigger','t',env))()
end}
math.randomseed(23)
""" +self.src+"""
dofile('hook.lua')
cb.onSimulationFrame()
""" +body
        (self.home/'test.lua').write_text(src,encoding='utf8')
        out=subprocess.run(['texlua','test.lua'],cwd=self.home,capture_output=True)
        self.assertEqual(out.returncode,0,(out.stdout+out.stderr)[-700:])
        with self.log.open('ab') as f:f.write(out.stdout)
        self.c.poll()

    def test_roundtrip(self):
        self.runlua('assert(not ready)')
        session=self.c.session
        order=dict(id='b'*32,action='supplier',status='dispatched',kind='C-130',mass=1000,cost=6000,basket={'truck':1})
        atomic(self.bridge.root/('market-'+session+'.json'),encode(dict(session=session,orders=[order])))
        self.runlua("""
assert(ready)
fleet.records[1].state='lost'
fleet.records[2].state='occupied'
fleet.records[3].state='held'
fleet.records[4].state='removed'
for i=1,100 do add(fleet,'A-10A') end
outcomes[string.rep('b',32)]='applied'
checkpoint(59);assert(sequenceNo==0)
checkpoint(60);checkpoint(60);assert(sequenceNo==1)
checkpoint(119);assert(sequenceNo==1)
checkpoint(120);assert(sequenceNo==2)
manual();checkpoint(125);assert(sequenceNo==3)
""")
        self.assertEqual(len(list(self.c.root.glob('save-*.json'))),3)
        data=self.c.load()
        self.assertEqual(data['seconds'],125)
        self.assertEqual(data['orders'][0]['status'],'restart')
        self.runlua('assert(not ready)')
        self.runlua("""
assert(ready and campaignOffset==125 and #fleet.records==119 and fleet.next==119)
assert(fleet.records[1].state=='lost' and fleet.records[2].state=='available')
assert(fleet.records[3].state=='held' and fleet.records[4].state=='removed')
assert(#debugQueue==0 and paid[string.rep('b',32)].reason=='restored paid cargo')
outcomes[string.rep('b',32)]='complete'
for n=1,7 do checkpoint(60*n) end
""")
        self.assertEqual(self.c.load()['orders'][0]['status'],'complete')
        self.runlua('assert(not ready)')
        self.runlua('assert(ready and #debugQueue==0 and campaignOffset==545)')
        files=sorted(self.c.root.glob('save-*.json'))
        self.assertEqual(len(files),5)
        self.assertEqual(read(files[-1])['seconds'],545)
        files[-1].write_bytes(b'partial')
        self.assertEqual(self.c.load()['seconds'],485)
        self.assertTrue(self.c.fallback)

    def test_failed_write_and_future_schema(self):
        self.c.begin('a'*32)
        self.c.commit(60,'a:Su-25T;')
        with patch('campaign04.os.replace',side_effect=OSError('write failed')):
            with self.assertRaises(OSError):
                self.c.commit(120,'l:Su-25T;')
        self.assertEqual(self.c.load()['seconds'],60)
        data=dict(self.c.load(),version=999)
        atomic(self.c.root/'save-000000000002.json',encode(dict(data=data,sha256=hashlib.sha256(encode(data)).hexdigest())))
        with self.assertRaises(RuntimeError):
            self.c.load()

    def test_command_checkpoint(self):
        self.runlua('assert(not ready)')
        self.runlua("""
assert(ready)
debugAck(string.rep('b',32),'applied','test')
checkpoint(4);assert(sequenceNo==1)
checkpoint(60);assert(sequenceNo==2)
""")
        self.assertEqual(self.c.load()['seconds'],60)

    def test_invalid(self):
        self.c.begin('a'*32)
        self.c.line((release.prefix().decode()+'save '+self.c.session+' 1 1 a:A-10A;!').encode())
        with self.assertRaises(ValueError):
            self.c.line((release.prefix().decode()+'save '+self.c.session+' 1 end 1 60 deadbeef').encode())
        self.assertFalse(list(self.c.root.glob('save-*.json')))
        (self.c.root/'save-000000000001.json').write_text('{}')
        with self.assertRaises(RuntimeError):self.c.load()

if __name__=='__main__':unittest.main()
