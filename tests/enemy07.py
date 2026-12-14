"""Red flight protocol regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy07


class EnemyFlights(unittest.TestCase):
    def setUp(self):
        self.state={'airframes':[dict(at=300,base='4',model='MiG-21Bis',role='fighter'),
                                 dict(at=600,base='5',model='Mi-8MT',role='transport')]}
        self.territory={'4':'red','5':'red'}

    def test_manifest_and_lifecycle(self):
        self.assertEqual(enemy07.manifest('a'*32,self.state,self.territory),
                         b'a'*32+b'|300:4:MiG-21Bis:a|600:5:Mi-8MT:a')
        self.state['operations']=enemy07.advance(self.state,'300:f')
        self.assertEqual(enemy07.advance(self.state,'none'),{})
        self.state['operations']=enemy07.advance(self.state,'300:l')
        self.assertEqual(enemy07.advance(self.state,'pending'),{'300':'l'})
        self.assertIn(b'300:4:MiG-21Bis:l',enemy07.manifest('a'*32,self.state,self.territory))
        for invalid in ('none','300:f','999:l','300:l|300:l'):
            with self.assertRaises(ValueError):
                enemy07.advance(self.state,invalid)

    def test_held_and_captured_base(self):
        self.state['operations']={'300':'h'}
        with self.assertRaises(ValueError):
            enemy07.advance(self.state,'none')
        self.state.pop('operations')
        self.territory['4']='blue'
        self.territory['5']='blue'
        self.assertIn(b'600:5:Mi-8MT:x',enemy07.manifest('a'*32,self.state,self.territory))
        self.assertIn(b'300:4:MiG-21Bis:x',enemy07.manifest('a'*32,self.state,self.territory))


if __name__=='__main__':
    unittest.main()
