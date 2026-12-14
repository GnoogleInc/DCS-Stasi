"""Game equipment recovery and supply capacity regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import territory06


class Recovery(unittest.TestCase):
    def test_refund_once(self):
        t=territory06.opening()
        r=dict(id=1,site=g.HQ,recipe='ciws',alive=True,x=0,z=0,heading=0,health=8000)
        end=dict(r,alive=False,health=0,salvage=180)
        records=g.advance([r],[end],t)
        self.assertEqual(g.parse(g.wire(records),t),records)
        initial=s.initial(dict(fleet='new',orders=[]))
        self.assertEqual(s.advance(initial,t,[],records)['sites'][g.HQ]['stock'],1730)
        self.assertEqual(s.advance(initial,t,[],g.advance(records,records,t))['sites'][g.HQ]['stock'],1730)
        self.assertRaises(ValueError,g.advance,[r],[dict(end,salvage=181)],t)
        self.assertRaises(ValueError,g.advance,[dict(end,salvage=179)],records,t)
        self.assertRaises(ValueError,g.advance,[dict(r,alive=False,health=0)],records,t)

    def test_storage_reserve(self):
        t=territory06.opening()
        r=dict(id=1,site=g.HQ,recipe='ciws',alive=False,x=0,z=0,heading=0,health=0,salvage=225)
        order=dict(action='supplier',status='complete',basket={'supplies':8450})
        initial=s.initial(dict(fleet='new',orders=[]))
        ledger=s.advance(initial,t,[order],[r])
        self.assertEqual(ledger['sites'][g.HQ]['stock'],10000)
        self.assertEqual(ledger['recovery_waiting'],225)
        self.assertEqual(s.construction_credit(ledger,[r]),10450)
        other=dict(id=2,site=g.HQ,recipe='ciws',alive=True,x=0,z=0,heading=0,health=10000)
        updated=s.advance(ledger,t,[order],[r,other])
        self.assertEqual(updated['sites'][g.HQ]['stock'],9775)
        self.assertNotIn('recovery_waiting',updated)
        self.assertEqual(s.construction_credit(updated,[r,other]),10675)


if __name__=='__main__':
    unittest.main()
