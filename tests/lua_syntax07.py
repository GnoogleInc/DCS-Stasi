"""Syntax regression for the complete generated Lua, without executing DCS APIs."""
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import lua_syntax07
import release
import territory06
import world04


def generated():
    with zipfile.ZipFile(release.MISSION) as z:
        return world04.patch_runtime(z.read(release.SCRIPT))


class LuaSyntax(unittest.TestCase):
    def test_generated_site_owners_match_catalogue(self):
        import re
        owners=re.findall(rb'\{id=(\d+),name="[^"]+",kind="[^"]+",owner="([a-z]+)"',generated())
        self.assertEqual(len(owners),len(territory06.SITES))
        self.assertEqual({key.decode():owner.decode() for key,owner in owners},territory06.opening())

    def test_runtime_fragments_numeric_concat(self):
        # Catch bad tokens in individual modules before MIZ composition.
        for path in sorted((Path(__file__).resolve().parents[1]/"rebuild"/"lua").glob("*.lua")):
            with self.subTest(module=path.name):
                lua_syntax07.check_numeric_concat(path.read_bytes())

    def test_numeric_concat(self):
        with self.assertRaises(ValueError):
            lua_syntax07.check_numeric_concat(b'return cargo.amount*5.." kg"')
        lua_syntax07.check_numeric_concat(b'return (cargo.amount * 5) .. " kg"')
        lua_syntax07.check_numeric_concat(generated())

    def test_restore_hook_accepts_transport_separator(self):
        runner=shutil.which('lua5.1') or shutil.which('lua') or shutil.which('texlua')
        if not runner:
            self.skipTest('Lua interpreter required')
        hook=Path(__file__).resolve().parents[1]/'rebuild'/'StasiDebugHook.lua'
        # Exercise the actual hook with a stubbed DCS boundary. An empty
        # ground and transport ledger still uses the new ~ separator.
        source=r'''
local packet=string.rep("a",32)..";"..string.rep("b",32)..";0;new;none;none;none;0:0/250/none~none;0:0;none;none;0:0;12345678"
local forwarded=0
package.loaded.lfs={writedir=function()return "" end}
DCS={isServer=function()return true end,getRealTime=function()return 1 end,
    setUserCallbacks=function(c)_G.callbacks=c end}
io.open=function(path,mode)
    if path=="StasiDebug/restore.txt" then
        return {read=function()return packet end,close=function()end}
    end
end
StasiDebug={restore=function(raw)
    assert(raw==packet,"restore packet changed")
    forwarded=forwarded+1
    return "loaded"
end}
net={dostring_in=function(context,code)
    assert(context=="mission")
    return assert((loadstring or load)(code))()
end}
dofile(arg[1])
callbacks.onSimulationFrame()
assert(forwarded==1,"restore packet was not forwarded")
'''
        with tempfile.TemporaryDirectory() as tmp:
            script=Path(tmp)/'restore.lua'
            script.write_text(source,encoding='ascii')
            result=subprocess.run([runner,str(script),str(hook)],capture_output=True,timeout=30)
            self.assertEqual(result.returncode,0,result.stdout+result.stderr)

    def test_full_compile(self):
        compiler=shutil.which('luac5.1') or shutil.which('luac')
        texlua=shutil.which('texlua')
        if not compiler and not texlua:
            self.skipTest('Lua compiler or texlua required')
        with tempfile.TemporaryDirectory() as tmp:
            source=Path(tmp)/'generated.lua'
            source.write_bytes(generated())
            if compiler:
                command=[compiler,'-p',str(source)]
            else:
                runner=Path(tmp)/'compile.lua'
                runner.write_text('local f,err=loadfile(arg[1]); if not f then error(err) end',encoding='ascii')
                command=[texlua,str(runner),str(source)]
            result=subprocess.run(command,capture_output=True,timeout=30)
            self.assertEqual(result.returncode,0,result.stdout+result.stderr)


if __name__=='__main__':
    unittest.main()
