"""Ground construction ledger, immutable records and generated mission checks."""
import copy
import sys
import unittest
import zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import territory06
import warehouse_catalog
import opening_stock
import release


def record(id=1,recipe='ciws',**changes):
    return dict(id=id,site=g.HQ,recipe=recipe,alive=True,x=-130000,z=4200,
                heading=0,health=10000,**changes) if not changes else {
                    **record(id,recipe),**changes}


class Ground(unittest.TestCase):
    def setUp(self):
        self.territory=territory06.opening()
        self.stock=s.initial(dict(fleet='new',orders=[]))

    def test_charge_and_movement(self):
        records=g.advance([], [record()], self.territory)
        next_stock=s.advance(self.stock,self.territory,[],records)
        self.assertEqual(next_stock['sites'][s.HQ]['stock'],1550)
        moved=g.advance(records,[record(x=-129000,z=5000,heading=1570,health=7500)],self.territory)
        self.assertEqual(s.advance(next_stock,self.territory,[],moved),next_stock)
        self.assertEqual(g.parse(g.wire(moved),self.territory),moved)
        dead=g.advance(moved,[record(x=-129000,z=5000,heading=1570,alive=False,health=0)],self.territory)
        self.assertEqual(s.advance(next_stock,self.territory,[],dead),next_stock)
        with self.assertRaises(ValueError):
            g.advance(dead,[record()],self.territory)
        with self.assertRaises(ValueError):
            g.advance(moved,[record()],self.territory)
        with self.assertRaises(ValueError):
            g.advance(dead,[],self.territory)

    def test_invalid_and_overspend(self):
        with self.assertRaises(ValueError):
            g.validate([record(id=2)],self.territory)
        with self.assertRaises(ValueError):
            g.validate([record(recipe='patriot')],self.territory)
        with self.assertRaises(ValueError):
            g.advance([record()],[record(recipe='abrams')],self.territory)
        with self.assertRaises(ValueError):
            g.validate([record(site='9999')],self.territory)
        records=[record(i) for i in range(1,6)]
        with self.assertRaises(ValueError):
            s.advance(self.stock,self.territory,[],records)
        with self.assertRaises(ValueError):
            g.parse(g.wire([record()])+'|'+g.wire([record()]),self.territory)

    def test_checkpoint_roundtrip(self):
        records=[record()]
        ledger=s.advance(self.stock,self.territory,[],records)
        data=dict(fleet='a:Su-25T',orders=[],ground=records,supply_ledger=ledger)
        self.assertEqual(s.initial(data),ledger)
        invalid=copy.deepcopy(data)
        invalid['supply_ledger']['sites'][g.HQ]['stock']+=1
        with self.assertRaises(ValueError):
            s.initial(invalid)

    def test_generated_mission(self):
        with zipfile.ZipFile(release.MISSION) as z:
            raw=z.read(release.SCRIPT)
        text=g.patch_runtime(opening_stock.patch_runtime(warehouse_catalog.patch_runtime(raw))).decode()
        self.assertIn('ground.records=restoredGround',text)
        self.assertIn('..depot.snapshot()..";"..ground.snapshot()',text)
        self.assertIn('playerCanDrive=true',text)
        self.assertIn('function StasiDebug.groundBudget',text)
        self.assertNotIn('__RECIPES__',text)
        self.assertRaises(ValueError,g.patch_runtime,b'not a mission')


if __name__=='__main__':
    unittest.main()
