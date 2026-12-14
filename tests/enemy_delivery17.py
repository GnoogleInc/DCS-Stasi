import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy07
import territory06

class Delivery(unittest.TestCase):
    def test_transport_operation_and_manifest(self):
        territory=territory06.opening()
        base=next(str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and s['owner']=='red')
        row=dict(at=300,base=base,model='Mi-8MT',role='transport')
        state=dict(airframes=[row],operations={'300':'t'})
        self.assertIn(':Mi-8MT:t',enemy07.manifest('a'*32,state,territory).decode())
        self.assertEqual(enemy07.advance(state,'300:l'),{'300':'l'})
        self.assertEqual(enemy07.advance(state,'none'),{})

if __name__=='__main__':
    unittest.main()
