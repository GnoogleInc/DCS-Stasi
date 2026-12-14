import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_regions25 as regions
import enemy_qrf15 as qrf
import territory06

class RegionalTests(unittest.TestCase):
    def test_decay_and_diversity(self):
        territory=territory06.opening()
        groups={}
        for k,v in territory.items():
            if v=='red':
                groups.setdefault(regions.region(k),[]).append(k)
        a=next(c for c,g in groups.items() if len(g)>=3)
        b=next(c for c in groups if c!=a)
        keys=groups[a][:3]
        other=groups[b][0]
        state={'observations':{k:{'seconds':1000+i,'losses':1} for i,k in enumerate(keys)}}
        state['observations'][other]={'seconds':999,'losses':1}
        self.assertGreater(regions.scores(state,1003)[a],regions.scores(state,1003)[b])
        self.assertEqual(regions.scores(state,3000),{})
        ordered=qrf.queue(state,territory,1003)
        self.assertEqual(ordered[1]['site'],other)
        self.assertEqual(len(ordered),4)
        self.assertTrue(regions.summary(state,1003,territory))
    def test_no_hidden_activity(self):
        territory=territory06.opening()
        self.assertTrue(all(r['activity']==0 for r in regions.summary({},1000,territory)))

if __name__=='__main__':
    unittest.main()
