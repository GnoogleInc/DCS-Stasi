"""FARP construction foundation: stable cost, immobility and checkpoint."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import territory06

class Farp(unittest.TestCase):
    def test_foundation(self):
        territory=territory06.opening()
        r=dict(id=1,site=g.HQ,recipe='farp',alive=True,x=0,z=0,heading=0,health=10000)
        records=g.advance([], [r], territory)
        self.assertEqual(g.parse(g.wire(records),territory),records)
        self.assertEqual(g.spent(records),250)
        self.assertEqual(s.build_ledger(2000,territory,[],records)['sites'][g.HQ]['stock'],1750)
        self.assertEqual(g.RULES['capacity']['farp'],2000)
        self.assertTrue(g.RECIPES['farp']['static_farp'])
        self.assertNotIn('fob',g.BUILD)
        with self.assertRaises(ValueError):
            g.advance(records,[dict(r,x=1)],territory)
        dead=dict(r,alive=False,health=0)
        self.assertEqual(g.advance(records,[dead],territory),[dead])
        with self.assertRaises(ValueError):
            g.advance([dead],records,territory)
        with self.assertRaises(ValueError):
            g.validate([dict(dead,salvage=125)],territory)
        self.assertIn('staticFarp=true',g.runtime())

if __name__=='__main__':
    unittest.main()
