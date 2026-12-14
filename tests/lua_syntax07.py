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
import ground06
import opening_stock
import warehouse_catalog


def generated():
    with zipfile.ZipFile(release.MISSION) as z:
        raw=z.read(release.SCRIPT)
    return ground06.patch_runtime(opening_stock.patch_runtime(warehouse_catalog.patch_runtime(raw)))


class LuaSyntax(unittest.TestCase):
    def test_numeric_concat(self):
        with self.assertRaises(ValueError):
            lua_syntax07.check_numeric_concat(b'return cargo.amount*5.." kg"')
        lua_syntax07.check_numeric_concat(b'return (cargo.amount * 5) .. " kg"')
        lua_syntax07.check_numeric_concat(generated())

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
