import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge
import release

class RouteReport(unittest.TestCase):
    def test_compatible_live_reports(self):
        session='a'*32
        base=release.prefix()+f'red live flight {session} 1 airborne 100 10 80 qrf 3'.encode()
        old=DebugBridge.enemy_live_flights(None,session,101,[base])
        self.assertNotIn('routePlan',old['1'])
        new=DebugBridge.enemy_live_flights(None,session,101,[base+b' qrf priority 5000 210 140'])
        self.assertEqual(new['1']['routePlan']['urgency'],'priority')
        self.assertEqual(new['1']['routePlan']['altitude'],5000)
        self.assertEqual(new['1']['routePlan']['speed'],210)
        self.assertEqual(DebugBridge.enemy_live_flights(None,session,200,[base]),{})
        invalid=DebugBridge.enemy_live_flights(None,session,101,[base+b' qrf priority 5000 0 140'])
        self.assertNotIn('routePlan',invalid['1'])
if __name__=='__main__':
    unittest.main()
