import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy06
import territory06
import release
from debug_bridge import DebugBridge

class Pressure(unittest.TestCase):
    def test_alert_bridge(self):
        session='a'*32
        line=release.prefix()+f'red sector alert {session} 120 100 unlocated-air'.encode()
        self.assertEqual(DebugBridge.enemy_sector_alerts(None,session,120,[line]),[dict(site=120,seconds=100,reason='unlocated-air')])
        self.assertEqual(DebugBridge.enemy_sector_alerts(None,session,1000,[line]),[])
        self.assertEqual(DebugBridge.enemy_sector_alerts(None,'b'*32,120,[line]),[])
    def test_fighters_first_within_budget(self):
        prices={model:10000 for models in enemy06.ROLE_MODELS.values() for model in models}
        config=dict(starting_cash=250000,aircraft_prices=prices)
        territory=territory06.opening()
        state=enemy06.initial({'seconds':0},config)
        for at in (1,61,121):
            state=enemy06.procure(state,at,territory,config)
        self.assertEqual([r['role'] for r in state['airframes']],['fighter']*3)
        self.assertEqual(state['cash'],220000)
        state=enemy06.procure(state,181,territory,config)
        self.assertEqual(state['airframes'][-1]['role'],'transport')
if __name__=='__main__':
    unittest.main()
