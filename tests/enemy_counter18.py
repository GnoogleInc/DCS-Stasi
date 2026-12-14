import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_counter18 as counter
import territory06

class Counter(unittest.TestCase):
    def test_purchase_and_recapture(self):
        original=territory06.opening()
        site=next(iter(counter.ELIGIBLE))
        blue=dict(original,**{site:'blue'})
        state=dict(cash=250000,observations={site:{'seconds':300,'losses':1}})
        config=dict(starting_cash=250000,cash_reserve=0)
        paid=counter.procure(state,900,blue,config,25)
        self.assertEqual(paid['cash'],240000)
        self.assertEqual(counter.validate(paid['counterattacks'],900),10000)
        self.assertEqual(counter.wire(paid['counterattacks']),'900:'+site+':p')
        with self.assertRaises(ValueError):
            counter.validate_reversion(blue,original,paid['counterattacks'])
        rows=counter.confirm(paid['counterattacks'],'900',901,blue)
        self.assertEqual(counter.validate_reversion(blue,original,rows),original)
        self.assertEqual(counter.split('none~none~none~none~900'),('none~none~none~none','900'))
        with self.assertRaises(ValueError):
            counter.confirm({},'900',901,blue)

if __name__=='__main__':
    unittest.main()
