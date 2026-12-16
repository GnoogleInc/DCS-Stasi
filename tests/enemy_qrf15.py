import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_qrf15 as qrf
import enemy07
import territory06


class Qrf(unittest.TestCase):
    def test_queue(self):
        territory=territory06.opening()
        site=next(k for k,v in territory.items() if v=='red')
        state={'observations':{site:{'seconds':300,'losses':1}}}
        self.assertEqual(qrf.wire(qrf.queue(state,territory,300)),site+':300')
        self.assertEqual(qrf.queue(state,territory,1200),[])
        self.assertEqual(qrf.queue(state,dict(territory,**{site:'blue'}),301),[])
        self.assertTrue(enemy07.manifest('a'*32,state,territory,seconds=301).endswith(('~none~none~'+site+':300').encode()))

    def test_queue_is_not_truncated_to_eight_sites(self):
        territory=territory06.opening()
        red=[key for key,value in territory.items() if value=='red' and key in qrf.SITES]
        self.assertGreater(len(red),8)
        state={'observations':{key:{'seconds':500,'losses':1} for key in red}}
        self.assertGreater(len(qrf.queue(state,territory,500)),8)

    def test_operation(self):
        state={'airframes':[{'at':300}],'operations':{'300':'q'}}
        self.assertEqual(enemy07.advance(state,'300:l'),{'300':'l'})
        self.assertEqual(enemy07.advance(state,'none'),{})


if __name__=='__main__':
    unittest.main()
