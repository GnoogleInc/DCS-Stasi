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
        self.assertEqual(sum(s['owner']=='red' for s in sites),74)
        self.assertEqual(sum(s['owner']=='neutral' for s in sites),126)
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
    def test_embedded_map(self):
        source=(ROOT/'rebuild/lua/foundation.lua').read_text()
        for s in territory06.SITES:
            self.assertIn('{id='+str(s['id'])+',name='+json.dumps(s['name']),source)
        self.assertIn('territoryMap.start()',source)
if __name__=='__main__':unittest.main()
