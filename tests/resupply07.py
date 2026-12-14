"""Persistent DCS logistics-equipped prefab identity and accounting tests."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import territory06


class Resupply(unittest.TestCase):
    def test_legacy_and_new(self):
        for key in ('roland','rapier','hawk','nasams','iris_t','patriot'):
            old=g.PACKAGES[key]
            new=g.PACKAGES[g.BUILD[key]]
            self.assertNotEqual(old,new)
            self.assertEqual(sum(g.RECIPES[k]['points'] for k in old),sum(g.RECIPES[k]['points'] for k in new))
            self.assertGreater(len(new),len(old))
            self.assertEqual(g.RECIPES[new[-1]]['native'],'M 818')
            self.assertEqual(sum(g.component_share(k) for k in new),g.RECIPES[new[0]]['points'])
            for pack in (old,new):
                rows=[dict(id=i,site=g.HQ,recipe=k,alive=True,health=10000,x=0,z=0,heading=0) for i,k in enumerate(pack,1)]
                self.assertEqual(g.parse(g.wire(rows),territory06.opening()),rows)
    def test_truck(self):
        self.assertEqual(g.RECIPES['ammo_truck']['points'],80)
        self.assertNotIn('ammo_truck_red',g.BUILD)


if __name__=='__main__':
    unittest.main()
