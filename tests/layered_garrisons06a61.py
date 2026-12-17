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
            site=next(s for s in territory06.SITES if s['owner']=='red' and s['kind']==kind)
            opening=territory06.GARRISON_PROFILES[kind]
            modern=territory06.garrison_roster(site,36000)
            self.assertEqual(len(opening),len(modern))
            for system in ('s200','kub','osa','shilka'):
                models={m for group in ad.native_unit_types(system).values() for m in group}
                self.assertTrue(models.intersection(opening))
            for system in ('s300ps','buk_m1'):
                for component in ('command','search_radar','launchers'):
                    self.assertIn(ad.native_unit_types(system)[component][0],modern)
            self.assertIn(ad.native_unit_types('s300ps')['tracking_radar'][0],modern)
            self.assertIn(ad.native_unit_types('tor_m1')['launchers'][0],modern)
            self.assertIn(ad.native_unit_types('shilka')['aaa'][0],modern)
            self.assertIn('Infantry AK',opening)
            self.assertIn('BMP-3',modern)
        self.assertIn(ad.EARLY_WARNING_RADARS['1L13 EWR'],territory06.GARRISON_PROFILES['sam'])
        self.assertIn('T-55',territory06.GARRISON_PROFILES['airbase'])
        for kind in ('outpost','factory','oil'):
            units=territory06.GARRISON_PROFILES[kind]
            self.assertIn(ad.native_unit_types('osa')['launchers'][0],units)
            self.assertIn(ad.native_unit_types('shilka')['aaa'][0],units)
        self.assertTrue(all(len(p)<enemy_upgrade16.MAX_SLOTS for p in territory06.GARRISON_PROFILES.values()))

    def test_time_based_modernization_is_monotonic_and_coherent(self):
        self.assertEqual([territory06.modernization_percent(h*3600) for h in (0,1,5,10,20)],[0,10,50,100,100])
        for site in territory06.SITES:
            if site['owner']!='red':
                continue
            plan=territory06.modernization_plan(site)
            initial=territory06.opening_roster(site)
            self.assertEqual(territory06.garrison_roster(site,0),initial)
            for elapsed in range(0,36001,360):
                models=territory06.garrison_roster(site,elapsed)
                cursor=0
                for old,new in territory06.packages(site['kind'],site):
                    count=len(old)
                    self.assertIn(tuple(models[cursor:cursor+count]),(old,new))
                    cursor+=count
            self.assertEqual(territory06.garrison_roster(site,36000),[row[0] for row in plan])

    def test_smaller_difficulty_changes_only_game_defence_packages(self):
        seen=set()
        for site in territory06.SITES:
            if site['owner']!='red' or site['kind'] not in ('outpost','oil','factory'):
                continue
            label=territory06.difficulty(site)
            seen.add(label)
            opening=territory06.opening_roster(site)
            ground_count=len(territory06.GROUND_PROFILES[site['kind']])
            self.assertEqual(len(opening),ground_count+len(territory06.SMALL_SITE_ROLES[label]))
            self.assertEqual(enemy_upgrade16.baseline(str(site['id'])),len(opening))
            self.assertIn(f"{site['id']}:{len(opening)}",territory06.GARRISON_SLOTS)
            self.assertNotIn(f"{site['id']}:{len(opening)+1}",territory06.GARRISON_SLOTS)
            self.assertTrue(set(opening).intersection(territory06.radar_models()))
        self.assertEqual(seen,set(territory06.SMALL_SITE_ROLES))

    def test_profiles_are_present_in_generated_native_runtime(self):
        root=Path(__file__).resolve().parents[1]
        raw=world04.patch_runtime((root/'rebuild/lua/foundation.lua').read_bytes())
        for kind,models in territory06.GARRISON_PROFILES.items():
            expected=(kind+'={'+','.join(json.dumps(m) for m in models)+'}').encode('ascii')
            self.assertEqual(raw.count(expected),1)
        self.assertIn(b'local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,p)',raw)
        self.assertIn(b'local range=(r.site.kind=="sam" or r.site.kind=="airbase") and 100000 or 30000',raw)
        self.assertIn(b'local persistent=garrison.hasLiveRadar(r)',raw)
        self.assertIn(b'if not persistent and d>(range+20000)^2 then',raw)
        self.assertNotIn(b'if nearest and active<garrison.limit then',raw)
        self.assertIn(b'heading=p.heading or 0,skill="Excellent"',raw)
        self.assertIn(b'garrison.modernizationSeconds=360',raw)
        self.assertIn(b'garrison.refreshRoster(r,campaignOffset+math.floor(now-started))',raw)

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
