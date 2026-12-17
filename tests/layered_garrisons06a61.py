"""Offline checks of the generated DCS game roster and persistent replacement ledger."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import campaign04
import enemy06
import enemy_air_defence
import enemy_upgrade16
import territory06
import world04
import json


class LayeredGarrisons(unittest.TestCase):
    def test_profiles_contain_native_components_and_ground_units(self):
        ad=enemy_air_defence
        for kind in ('airbase','sam'):
            units=territory06.GARRISON_PROFILES[kind]
            for system in ('s300ps','buk_m1'):
                for component in ('command','search_radar','launchers'):
                    self.assertIn(ad.native_unit_types(system)[component][0],units)
            self.assertIn(ad.native_unit_types('s300ps')['tracking_radar'][0],units)
            self.assertIn(ad.native_unit_types('tor_m1')['launchers'][0],units)
            self.assertIn(ad.native_unit_types('shilka')['aaa'][0],units)
            self.assertIn('Infantry AK',units)
            self.assertIn('BMP-3',units)
        self.assertIn(ad.EARLY_WARNING_RADARS['55G6 EWR'],territory06.GARRISON_PROFILES['sam'])
        self.assertIn('T-72B',territory06.GARRISON_PROFILES['airbase'])
        for kind in ('outpost','factory','oil'):
            units=territory06.GARRISON_PROFILES[kind]
            self.assertIn(ad.native_unit_types('tor_m1')['launchers'][0],units)
            self.assertIn(ad.native_unit_types('tunguska')['aaa'][0],units)
        self.assertTrue(all(len(p)<enemy_upgrade16.MAX_SLOTS for p in territory06.GARRISON_PROFILES.values()))

    def test_profiles_are_present_in_generated_native_runtime(self):
        root=Path(__file__).resolve().parents[1]
        raw=world04.patch_runtime((root/'rebuild/lua/foundation.lua').read_bytes())
        for kind,models in territory06.GARRISON_PROFILES.items():
            expected=(kind+'={'+','.join(json.dumps(m) for m in models)+'}').encode('ascii')
            self.assertEqual(raw.count(expected),1)
        self.assertIn(b'local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,p)',raw)
        self.assertIn(b'local range=(r.site.kind=="sam" or r.site.kind=="airbase") and 100000 or 30000',raw)
        self.assertIn(b'nearestD<30000^2 and farthest',raw)
        self.assertIn(b'heading=p.heading or 0,skill="Excellent"',raw)

    def test_loss_and_paid_replacement_in_site_inventory(self):
        cfg=campaign04.CONFIG
        territory=territory06.opening()
        key=next(str(s['id']) for s in territory06.SITES if s['owner']=='red' and s['kind']=='airbase')
        profile=territory06.GARRISON_PROFILES['airbase']
        state=enemy06.initial({'seconds':0,'fleet':'new'},cfg)
        before=enemy06.summary(state,0,territory,[],cfg)['garrisonInventory'][key]
        self.assertEqual(before['remaining'],len(profile))
        self.assertEqual(before['models'][profile[0]],profile.count(profile[0]))
        loss=[key+':1']
        state=enemy06.advance(state,0,120,territory,[],loss,cfg)
        bought=enemy_upgrade16.procure(state,120,territory,loss,cfg,25)
        self.assertEqual(state['cash']-bought['cash'],enemy_upgrade16.COST)
        self.assertEqual(enemy06.summary(bought,120,territory,loss,cfg)['garrisonInventory'][key]['remaining'],len(profile)-1)
        bought['upgrades']=enemy_upgrade16.confirm(bought['upgrades'],key+':1',120)
        enemy06.validate(bought,cfg,120,loss)
        after=enemy06.summary(bought,120,territory,loss,cfg)['garrisonInventory'][key]
        self.assertEqual(before,after)
        self.assertNotIn(key,enemy06.summary(bought,120,dict(territory,**{key:'blue'}),loss,cfg)['garrisonInventory'])


if __name__=='__main__':
    unittest.main()
