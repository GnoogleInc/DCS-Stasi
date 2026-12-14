"""Offline validation of finite garrison loss ledger and checkpoint world field."""
import sys, unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import territory06, world04

class Garrison(unittest.TestCase):
    def test_slots(self):
        self.assertEqual(len({s.split(':')[0] for s in territory06.GARRISON_SLOTS}),74)
        self.assertEqual(len(territory06.GARRISON_SLOTS),315)
        for bad in (['999999:1'],['120:6'],['120:1','120:1'],['120:2','120:1']):
            with self.assertRaises(ValueError):territory06.validate_losses(bad)
    def test_world(self):
        w=world04.snapshot(['','','','120:1|120:2'],[])
        self.assertEqual(w['garrisonLosses'],['120:1','120:2'])
        world04.valid_world({'world':w,'fleet':'a:Su-25T','orders':[]})
        self.assertEqual(territory06.loss_wire({'world':w}),'120:1|120:2')
        self.assertEqual(territory06.loss_wire({'world':world04.snapshot(['','',''],[])}),'none')
if __name__=='__main__':unittest.main()
