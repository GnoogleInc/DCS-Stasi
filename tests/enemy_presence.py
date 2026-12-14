"""Native presence reports distinguish missing, stale and actual zero."""
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge
import release

class Presence(unittest.TestCase):
    def test_session_age_and_counts(self):
        session='a'*32
        def row(s=session, seconds=100, counts='1 2 1 0'):
            return release.prefix()+f'red presence {s} {seconds} {counts}'.encode()
        def parse(lines,elapsed=105):
            return DebugBridge.enemy_presence(None,session,elapsed,lines)
        self.assertEqual(parse([row()]),dict(seconds=100,pending=1,verified=2,airborne=1,missing=0))
        self.assertIsNone(parse([row('b'*32)]))
        self.assertIsNone(parse([row()],elapsed=130))
        self.assertIsNone(parse([row(counts='0 0 1 0')]))
        self.assertEqual(parse([row(counts='0 0 0 0')])['verified'],0)
        self.assertIsNone(parse([]))

if __name__=='__main__':
    unittest.main()
