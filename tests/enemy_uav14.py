import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy07, enemy06, territory06, enemy_intel13

class UAV(unittest.TestCase):
    def test_recon_state(self):
        territory=territory06.opening()
        base=next(iter(enemy06.AIRBASES))
        row=dict(at=300,base=base,model='RQ-1A Predator',role='recon')
        state=dict(airframes=[row],operations={'300':'r'})
        self.assertEqual(enemy07.advance(state,'300:r'),{'300':'r'})
        self.assertIn(':RQ-1A Predator:r~none~',enemy07.manifest('a'*32,state,territory).decode())
        site=next(iter(territory))
        self.assertEqual(enemy_intel13.merge({},site+':300:400:0:1:0',[row],400)[site]['ground'],1)
    def test_settings_migration(self):
        settings=enemy06.default_settings()
        for tier in settings['tiers']:
            tier['roles'].pop('recon')
        checked=enemy06.validate_settings(settings)
        self.assertEqual(checked['tiers'][0]['roles']['recon']['count'],1)
        self.assertEqual(checked['tiers'][1]['roles']['recon']['count'],2)

if __name__=='__main__':
    unittest.main()
