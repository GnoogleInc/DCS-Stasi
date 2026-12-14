"""Whole DCS prefab purchase, component identity and price regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g
import supply06 as s
import territory06


class Batteries(unittest.TestCase):
    def test_whole_purchase(self):
        territory=territory06.opening()
        package=g.PACKAGES['hawk']
        records=[dict(id=i,site=g.HQ,recipe=k,alive=True,x=0,z=0,heading=0,health=10000)
                 for i,k in enumerate(package,1)]
        self.assertEqual(g.spent(records),1000)
        self.assertEqual(g.parse(g.wire(records),territory),records)
        opening=s.initial(dict(fleet='new',orders=[]))
        self.assertEqual(s.advance(opening,territory,[],records)['sites'][g.HQ]['stock'],1000)
        with self.assertRaises(ValueError):
            g.validate(records[:-1],territory)
        with self.assertRaises(ValueError):
            g.validate(records[1:],territory)
        dead=[dict(r,alive=False,health=0) if i==0 else r for i,r in enumerate(records)]
        self.assertEqual(g.spent(g.advance(records,dead,territory)),1000)
        with self.assertRaises(ValueError):
            g.advance(dead,records,territory)
        self.assertNotIn('s300ps',g.PACKAGES)
        self.assertNotIn('hawk__1',g.PACKAGES)

    def test_catalogue(self):
        for name in ('hawk','nasams','iris_t','patriot','roland','rapier'):
            ids=g.PACKAGES[name]
            self.assertGreater(len(ids),1)
            self.assertEqual(sum(g.RECIPES[k]['points'] for k in ids),
                             next(r['points'] for r in g.RULES['recipes'] if r['id']==name))


if __name__=='__main__':
    unittest.main()
