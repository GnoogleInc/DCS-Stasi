"""Transport accounting and save compatibility (no DCS runtime required)."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import transport07 as t
import supply06 as s
import ground06 as g
import territory06

class Transport(unittest.TestCase):
    def test_conservation(self):
        territory=territory06.opening()
        ground=[dict(id=1,site=g.HQ,recipe='farp',alive=True,x=0,z=0,heading=0,health=10000)]
        row=dict(id=1,amount=100,state='loaded',destination=0)
        loaded=s.build_ledger(2000,territory,[],ground,[row])
        self.assertEqual(loaded['sites'][g.HQ]['stock'],1650)
        self.assertEqual(loaded['sites']['farp:1']['stock'],0)
        self.assertEqual(s.construction_credit(loaded,ground),2000)
        delivered=t.advance([row],[dict(row,state='delivered',destination=1)],ground)
        final=s.advance(loaded,territory,[],ground,delivered)
        self.assertEqual(final['sites']['farp:1']['stock'],100)
        self.assertEqual(final['sites'][g.HQ]['stock'],1650)
        self.assertEqual(t.parse(t.wire(delivered),ground),delivered)
        with self.assertRaises(ValueError):
            t.advance(delivered,[row],ground)
        with self.assertRaises(ValueError):
            t.validate([dict(row,state='delivered',destination=2)],ground)
        dead=[dict(ground[0],alive=False,health=0)]
        self.assertNotIn('farp:1',s.advance(final,territory,[],dead)['sites'])
        lost=t.advance([row],[dict(row,state='lost')],ground)
        self.assertEqual(s.advance(loaded,territory,[],ground,lost)['sites'][g.HQ]['stock'],1650)
        self.assertEqual(s.advance(loaded,territory,[],ground,lost)['sites']['farp:1']['stock'],0)
        old=s.build_ledger(2000,territory,[],ground)
        old['sites'].pop('farp:1')
        self.assertEqual(s.validate(old,territory,[],ground)['sites']['farp:1']['stock'],0)
    def test_capacity(self):
        ground=[dict(id=1,site=g.HQ,recipe='farp',alive=True,x=0,z=0,heading=0,health=10000)]
        rows=[dict(id=i,amount=100,state='delivered',destination=1) for i in range(1,22)]
        self.assertEqual(t.validate(rows[:-1],ground),rows[:-1])
        with self.assertRaisesRegex(ValueError,'capacity'):
            t.validate(rows,ground)

if __name__=='__main__':
    unittest.main()
