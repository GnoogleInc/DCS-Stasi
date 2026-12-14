"""Patrol checkpoint state compatibility and native task construction."""
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
import enemy07


class RedPatrol(unittest.TestCase):
    def test_checkpoint(self):
        state=dict(airframes=[dict(at=300,base='4',model='MiG-21Bis',role='fighter')])
        self.assertEqual(enemy07.advance(state,'300:p'),{'300':'p'})
        state['operations']={'300':'p'}
        self.assertEqual(enemy07.manifest('a'*32,state,{'4':'red'}),b'a'*32+b'|300:4:MiG-21Bis:p')
        self.assertEqual(enemy07.advance(state,'300:l'),{'300':'l'})
        self.assertEqual(enemy07.advance(state,'none'),{})

    def test_lua(self):
        runner=shutil.which('lua5.1') or shutil.which('lua') or shutil.which('texlua')
        if not runner:
            self.skipTest('Lua interpreter required')
        result=subprocess.run([runner,'tests/enemy_patrol10.lua'],cwd=ROOT,capture_output=True,timeout=30)
        self.assertEqual(result.returncode,0,result.stdout+result.stderr)


if __name__=='__main__':
    unittest.main()
