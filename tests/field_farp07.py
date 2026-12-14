"""Field FARP funding and receipt conservation."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import transport07 as t
import ground06 as g
import supply06 as s
import territory06

class FieldFarp(unittest.TestCase):
    def test_build(self):
        territory=territory06.opening()
        field=dict(id=1,amount=500,state='field',destination=0,x=100,z=100)
        r=dict(id=1,site=g.HQ,recipe='farp_field',alive=True,x=100,z=100,heading=0,health=10000)
        a=s.build_ledger(2000,territory,[],[],[field])
        self.assertEqual(a['sites'][g.HQ]['stock'],1500)
        built=t.advance([field],[dict(field,state='built',destination=1)],[r])
        b=s.build_ledger(2000,territory,[],[r],built)
        self.assertEqual(b['sites']['farp:1']['stock'],250)
        self.assertEqual(b['sites'][g.HQ]['stock'],1500)
        self.assertEqual(t.parse(t.wire(built),[r]),built)
        with self.assertRaises(ValueError): t.validate([], [r])
        with self.assertRaises(ValueError): t.validate([dict(built[0],amount=100)],[r])
        with self.assertRaises(ValueError): t.advance(built,[field],[r])
        with self.assertRaises(ValueError): t.validate(built,[dict(r,x=1000)])
        dead=dict(r,alive=False,health=0)
        self.assertNotIn('farp:1',s.build_ledger(2000,territory,[],[dead],built)['sites'])
        self.assertEqual(g.spent([r]),0)
        self.assertNotIn('farp_field',g.BUILD)

if __name__=='__main__':
    unittest.main()
