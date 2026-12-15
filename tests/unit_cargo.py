"""Unit cargo conserves paid supplies and validates linked ground packages."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import transport07 as t

class UnitCargo(unittest.TestCase):
    def test_paid_once(self):
        r=dict(id=1,recipe='m113',amount=120,state='loaded',destination=0)
        self.assertEqual(t.debit(t.parse(t.wire([r]),[])),120)
        unit=dict(id=1,site=g.HQ,recipe='m113',alive=True,x=100,z=100,heading=0,health=10000)
        done=dict(r,state='deployed',destination=1)
        rows=t.advance([r],t.parse(t.wire([done]),[unit]),[unit])
        self.assertEqual(t.debit(rows)+g.hq_spent([unit]),120)
        with self.assertRaises(ValueError):
            t.advance([r],[done],[unit],previous_ground_count=1)
        with self.assertRaises(ValueError):
            t.validate([done,dict(done,id=2)],[unit])
        with self.assertRaises(ValueError):
            t.validate([dict(done,recipe='humvee',amount=150)],[unit])
        with self.assertRaises(ValueError):
            t.advance([done],[r],[unit])
        self.assertEqual(t.debit(t.advance([r],[dict(r,state='lost')],[])),120)

    def test_squad_requires_complete_package(self):
        r=dict(id=1,recipe='infantry_squad',amount=80,state='deployed',destination=1)
        units=[dict(id=i,site=g.HQ,recipe=k,alive=True,x=100*i,z=100,heading=0,health=10000)
               for i,k in enumerate(g.PACKAGES['infantry_squad'],1)]
        self.assertEqual(len(units),8)
        self.assertEqual(t.parse(t.wire([r]),units),[r])
        self.assertEqual(t.debit([r])+g.hq_spent(units),80)
        with self.assertRaises(ValueError):t.validate([r],units[:-1])

if __name__=='__main__':
    unittest.main()
