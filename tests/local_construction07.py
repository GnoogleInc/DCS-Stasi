"""Local FARP construction accounting and stable origin checks."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import transport07 as t
import territory06

class LocalConstruction(unittest.TestCase):
    def test_build(self):
        territory=territory06.opening()
        base=dict(id=1,site=g.HQ,recipe='farp_field',alive=True,x=100,z=100,heading=0,health=10000)
        receipt=dict(id=1,amount=1000,state='built',destination=1,x=100,z=100)
        unit=dict(id=2,site='1001',recipe='ciws',alive=True,x=400,z=100,heading=0,health=10000)
        old=s.build_ledger(2000,territory,[],[base],[receipt])
        self.assertEqual(old['sites']['farp:1']['stock'],750)
        rows=g.advance([base],[base,unit],territory)
        new=s.advance(old,territory,[],rows,[receipt])
        self.assertEqual(new['sites']['farp:1']['stock'],300)
        self.assertEqual(new['sites'][g.HQ],old['sites'][g.HQ])
        self.assertEqual(s.construction_credit(new,rows),2000)
        self.assertEqual(g.parse(g.wire(rows),territory),rows)
        self.assertEqual(g.hq_spent(rows),0)
        self.assertEqual(g.spent(rows),450)
        self.assertEqual(s.quote(new,'farp:1','ciws')['canDeploy'],True)
        self.assertFalse(s.quote(new,'farp:1','farp')['canDeploy'])
        with self.assertRaises(ValueError):
            s.advance(new,territory,[],rows+[dict(unit,id=3)],[receipt])
        with self.assertRaises(ValueError):
            g.validate([base,dict(unit,site='1002')],territory)
        dead=dict(base,alive=False,health=0)
        self.assertNotIn('farp:1',s.advance(new,territory,[],[dead,unit],[receipt])['sites'])
        with self.assertRaises(ValueError):
            g.advance([dead],[dead,unit],territory)
        self.assertEqual(g.advance(rows,[dead,unit],territory),[dead,unit])
        # Local spending frees local space for further deliveries.
        later=dict(id=2,amount=1000,state='delivered',destination=1)
        self.assertEqual(s.advance(new,territory,[],rows,[receipt,later])['sites']['farp:1']['stock'],1300)

if __name__=='__main__':
    unittest.main()
