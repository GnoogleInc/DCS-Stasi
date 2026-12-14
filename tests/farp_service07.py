"""Included FARP service equipment identity, persistence and cost."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import territory06

class FarpService(unittest.TestCase):
    def test_support(self):
        territory=territory06.opening()
        base=dict(id=1,site=g.HQ,recipe='farp',alive=True,x=0,z=0,heading=0,health=10000)
        rows=[base]+[dict(base,id=i+1,site='1001',recipe=k,x=125,z=0) for i,k in enumerate(g.PACKAGES['farp_support'],1)]
        self.assertEqual(g.parse(g.wire(rows),territory),rows)
        self.assertEqual(g.spent(rows),250)
        self.assertEqual(g.local_spent(rows,1),0)
        self.assertEqual(s.build_ledger(2000,territory,[],rows)['sites'][g.HQ]['stock'],1750)
        self.assertNotIn('farp_support',g.BUILD)
        dead=rows[:2]+[dict(rows[2],alive=False,health=0)]+rows[3:]
        self.assertEqual(g.advance(rows,dead,territory),dead)
        with self.assertRaises(ValueError): g.advance(dead,rows,territory)
        with self.assertRaises(ValueError): g.validate(rows+[dict(r,id=i+5) for i,r in enumerate(rows[1:])],territory)
        with self.assertRaises(ValueError): g.validate(rows[:-1],territory)
        with self.assertRaises(ValueError): g.validate([base]+[dict(r,site=g.HQ) for r in rows[1:]],territory)
        self.assertIn('farpSupport=true',g.runtime())
        self.assertIn('function ground.pollFarpService',g.runtime())

if __name__=='__main__':
    unittest.main()
