"""Catalogue, save migration, ownership and income regressions."""
import sys,unittest,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
import territory06,economy05

class Territory(unittest.TestCase):
    def test_catalogue(self):
        sites=territory06.SITES
        self.assertEqual(len(sites),201)
        self.assertEqual(sum(s['kind']=='airbase' for s in sites),44)
        self.assertEqual(sum(s['shape']==2 for s in sites),43)
        self.assertEqual(sum(s['owner']=='red' for s in sites),82)
        self.assertEqual(sum(s['owner']=='neutral' for s in sites),118)
        self.assertEqual(territory06.owned_kinds(territory06.opening()),('airbase',))
        self.assertEqual(territory06.initial({}),territory06.opening())
    def test_save_and_income(self):
        s=territory06.opening()
        self.assertEqual(territory06.initial({'territory':json.loads(json.dumps(s))}),s)
        self.assertEqual(economy05.policy({'territory_rate':5000},s),dict(rate=5000,factory_discount=0))
        bad=s.copy();bad.pop(next(iter(bad)))
        with self.assertRaises(ValueError):territory06.validate(bad)
        neutral=next(k for k,v in s.items() if v=='neutral')
        captured=territory06.from_capture_wire(neutral,[])
        self.assertEqual(captured[neutral],'blue')
        self.assertEqual(territory06.capture_wire(captured),neutral)
        red=next(k for k,v in s.items() if v=='red')
        with self.assertRaises(ValueError):territory06.from_capture_wire(red,[])
        losses=sorted(x for x in territory06.GARRISON_SLOTS if x.startswith(red+':'))
        self.assertEqual(territory06.from_capture_wire(red,losses)[red],'blue')
        bad=s.copy();bad[red]='neutral'
        with self.assertRaises(ValueError):territory06.validate(bad)
        config={'territory_rate':5000,'starting_cash':250000,'cash_reserve':0}
        e=economy05.initial({'orders':[]},config)
        e=economy05.advance(e,0,599,[],config,s)
        self.assertEqual(e['cash'],250000)
        e=economy05.advance(e,599,600,[],config,s)
        self.assertEqual(e['cash'],255000)
    def test_hostile_opening_and_legacy_capture(self):
        owners=territory06.opening()
        self.assertEqual(len(territory06.PROMOTED),8)
        hq=next(s for s in territory06.SITES if s['name']=='RAYAK')
        self.assertTrue(all(s['owner']=='red' for s in territory06.SITES if s!=hq and (s['x']-hq['x'])**2+(s['z']-hq['z'])**2<=50000**2))
        key=next(iter(territory06.PROMOTED))
        legacy=dict(owners,**{k:'neutral' for k in territory06.PROMOTED})
        legacy[key]='blue'
        migrated=territory06.migrate_opening(dict(version=5,territory=legacy,world={}))
        self.assertEqual(migrated['territory'][key],'blue')
        self.assertEqual(migrated['world']['garrisonLosses'],sorted(x for x in territory06.GARRISON_SLOTS if x.startswith(key+':')))
        territory06.validate_capture_losses(migrated['territory'],migrated['world']['garrisonLosses'])
        self.assertEqual(territory06.migrate_opening(migrated),migrated)
    def test_expanded_outpost_migration(self):
        keys=[str(s['id']) for s in territory06.SITES if s['kind']=='outpost' and s['owner']=='red']
        captured,cleared,partial=keys[:3]
        owners=territory06.opening()
        owners[captured]='blue'
        old_losses=sorted([f'{k}:{i}' for k in (captured,cleared) for i in range(1,4)]+[partial+':2'])
        migrated=territory06.migrate_opening(dict(version=5,opening_policy=2,territory=owners,world={'garrisonLosses':old_losses}))
        lost=set(migrated['world']['garrisonLosses'])
        self.assertEqual(migrated['opening_policy'],4)
        self.assertEqual(territory06.GARRISON_COUNTS['outpost'],14)
        self.assertTrue(set(old_losses)<=lost)
        for key in (captured,cleared):
            self.assertTrue(all(f'{key}:{i}' in lost for i in range(1,15)))
        self.assertEqual({slot for slot in lost if slot.startswith(partial+':')},{partial+':2'})
        territory06.validate_capture_losses(owners,sorted(lost))
        self.assertEqual(territory06.migrate_opening(migrated),migrated)
    def test_all_site_profiles_and_policy3_migration(self):
        for kind,units in territory06.GARRISON_PROFILES.items():
            old=territory06.PREVIOUS_PROFILES[kind]
            self.assertEqual(units[:len(old)],old)
            self.assertGreater(len(units),len(old))
            self.assertGreaterEqual(len(units),14)
            self.assertIn('Ural-375',units)
            key=next(str(s['id']) for s in territory06.SITES if s['owner']=='red' and s['kind']==kind)
            owners=territory06.opening()
            losses=sorted(f'{key}:{i}' for i in range(1,len(old)+1))
            for captured in (False,True):
                if captured: owners[key]='blue'
                data=territory06.migrate_opening(dict(version=5,opening_policy=3,territory=owners,world={'garrisonLosses':losses}))
                self.assertEqual(set(data['world']['garrisonLosses']),{f'{key}:{i}' for i in range(1,len(units)+1)})
                territory06.validate_capture_losses(owners,data['world']['garrisonLosses'])
    def test_embedded_map(self):
        source=(ROOT/'rebuild/lua/foundation.lua').read_text()
        for s in territory06.SITES:
            self.assertIn('{id='+str(s['id'])+',name='+json.dumps(s['name']),source)
        self.assertIn('territoryMap.start()',source)
if __name__=='__main__':unittest.main()
