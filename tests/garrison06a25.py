"""Offline validation of finite garrison loss ledger and checkpoint world field."""
import sys, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import territory06, world04

class Garrison(unittest.TestCase):
    def test_slots(self):
        # Slots are derived from the opening site table, so compare against it
        # rather than frozen counts that break every time the map is retuned.
        red=[s for s in territory06.SITES if s['owner']=='red']
        self.assertEqual(len({s.split(':')[0] for s in territory06.GARRISON_SLOTS}),len(red))
        expected=sum(territory06.GARRISON_COUNTS[s['kind']] for s in red)
        self.assertEqual(len(territory06.GARRISON_SLOTS),expected)
        site=sorted(territory06.GARRISON_SLOTS)[0].split(':')[0]
        over=f'{site}:{territory06.GARRISON_COUNTS[next(s["kind"] for s in red if str(s["id"])==site)]+1}'
        first=f'{site}:1'
        second=f'{site}:2'
        for bad in (['999999:1'],[over],[first,first],[second,first]):
            with self.assertRaises(ValueError):territory06.validate_losses(bad)
    def test_world(self):
        w=world04.snapshot(['','','','120:1|120:2'],[])
        self.assertEqual(w['garrisonLosses'],['120:1','120:2'])
        world04.valid_world({'world':w,'fleet':'a:Su-25T','orders':[]})
        self.assertEqual(territory06.loss_wire({'world':w}),'120:1|120:2')
        self.assertEqual(territory06.loss_wire({'world':world04.snapshot(['','',''],[])}),'none')
if __name__=='__main__':unittest.main()
