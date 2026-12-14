"""Verify static campaign geometry and its native injection."""
import math
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import frontline21 as f
import territory06

class Frontline(unittest.TestCase):
    def test_geometry(self):
        sites={s['id']:s for s in territory06.SITES}
        self.assertEqual(len(f.EDGES),len({tuple(sorted(e[:2])) for e in f.EDGES}))
        self.assertTrue(any({sites[a]['owner'],sites[b]['owner']}=={'red','blue'} for a,b,*_ in f.EDGES))
        for a,b,x,z,X,Z in f.EDGES:
            for t in (0,.5,1):
                px,pz=x+(X-x)*t,z+(Z-z)*t
                dist=lambda s:math.hypot(s['x']-px,s['z']-pz)
                self.assertLessEqual(abs(dist(sites[a])-dist(sites[b])),2)
                self.assertGreaterEqual(min(map(dist,sites.values())),dist(sites[a])-2)
    def test_inject(self):
        raw=b'function StasiDebug.restore(packet)\n        checkpoint(now)'
        patched=f.patch_runtime(raw)
        self.assertIn(b'territoryMap.frontPoll(now)',patched)
        self.assertNotIn(b'__FRONT_EDGES__',patched)
        self.assertEqual(f.catalogue()['frontEdges'],f.EDGES)

if __name__=='__main__':
    unittest.main()
