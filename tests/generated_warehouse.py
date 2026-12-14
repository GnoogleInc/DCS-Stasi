"""Generated warehouse parser, candidate audit and native depot mock."""
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1] / 'rebuild'))
import warehouse_catalog as w
import release
import zipfile


class GeneratedWarehouse(unittest.TestCase):
    def test_generated_module(self):
        with zipfile.ZipFile(release.MISSION) as z:
            raw=z.read(release.SCRIPT)
        source=w.patch_runtime(raw).decode('utf8')
        self.assertIn('depot.audit(w)',source)
        self.assertNotIn('__ITEMS__',source)
        self.assertIn('function depot.parse',source)
        self.assertRaises(ValueError,w.patch_runtime,b'not a mission')
        self.assertEqual(len(w.parse_audit(':'.join(['readable']*len(w.STAGED)))['items']),len(w.STAGED))

    @unittest.skipUnless(shutil.which('texlua'),'texlua required')
    def test_native_mock(self):
        source=release.RUNTIME.read_text(encoding='utf8')
        source=source[source.index('function depot.read(w)'):source.index('-- A paid manifest belongs')]
        source=source.replace(w.AUDIT_ANCHOR,w.AUDIT_PATCH)
        lua='local debugSession="test"\nlocal function log(s) end\nlocal function warn(s) error(s) end\n'+w.runtime_block()+source+"""
local values,writes,adds={},0,0
local wh={
 getResourceMap=function()return {} end,
 getItemCount=function(_,item)return values[item] or 0 end,
 setItem=function(_,item,n)values[item]=n;writes=writes+1 end,
 addItem=function(_,item,n)values[item]=(values[item] or 0)+n;adds=adds+1 end}
local b={getWarehouse=function()return wh end}
assert(not depot.parse("1:2:3") and not depot.parse("1:2:3:4:5"))
assert(not depot.parse("1::2:3:4") and not depot.parse("1:2:3:9999","C-130"))
depot.desired=assert(depot.parse("16:16:12:24"))
depot.sync(b,1,true)
assert(depot.ready and writes==4 and depot.stock[3]==12)
values[depot.items[3]]=10
depot.sync(b,11,true)
assert(depot.stock[3]==10 and writes==4)
local f={id="test",cargo=assert(depot.parse("0:0:2:1","C-130"))}
assert(depot.deliver(b,f,12) and depot.stock[3]==12 and depot.stock[4]==25)
assert(not depot.deliver(b,f,13) and adds==2)
"""
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'depot.lua'
            path.write_text(lua,encoding='utf8')
            run=subprocess.run(['texlua',str(path)],capture_output=True)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr)


if __name__=='__main__':
    unittest.main()
