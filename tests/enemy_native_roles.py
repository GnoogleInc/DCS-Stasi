"""Native role profiles consume paid simulator stores, not pylon counts."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_loadout09 as loadout
import enemy_ammo08 as ammo
import territory06
from manage04 import CONFIG

class NativeRoles(unittest.TestCase):
    def test_profiles(self):
        territory=territory06.opening()
        base=sorted(ammo.BASES)[0]
        for key,p in loadout.PROFILES.items():
            with self.subTest(profile=key):
                self.assertIn(p['sku'],ammo.compatible(p['model'],CONFIG))
                state=dict(cash=1000000,airframes=[dict(at=60,base=base,model=p['model'],role=loadout.role(p))])
                state=ammo.procure(state,60,territory,CONFIG,0)
                result,grants=loadout.authorize(state,{'60':'1'},{},territory,CONFIG)
                self.assertIn('60',grants)
                chosen=loadout.PROFILES[grants['60']['profile']]
                self.assertEqual(result['ammo']['issues']['60']['basket'],{chosen['sku']:loadout.count(chosen)})
                self.assertEqual(loadout.authorize(result,{'60':'1'},grants,territory,CONFIG),(result,grants))
                self.assertGreaterEqual(ammo.validate(result['ammo'],state['airframes'],CONFIG,60),1)

if __name__=='__main__':
    unittest.main()
