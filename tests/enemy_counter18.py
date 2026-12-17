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
        second=next(k for k in counter.ELIGIBLE if k!=site)
        more=dict(paid,observations={site:{'seconds':300,'losses':1},second:{'seconds':1000,'losses':1}})
        concurrent=counter.procure(more,1800,dict(blue,**{second:'blue'}),config,25)
        self.assertEqual(len(concurrent['counterattacks']),2)
        self.assertEqual(concurrent['counterattacks']['1800']['site'],second)
        self.assertEqual(counter.validate_reversion(blue,original,paid['counterattacks']),original)
        rows=counter.confirm(paid['counterattacks'],'900',901,blue)
        self.assertEqual(counter.validate_reversion(blue,original,rows),original)
        self.assertEqual(counter.split('none~none~none~none~900'),('none~none~none~none','900'))
        with self.assertRaises(ValueError):
            counter.confirm({},'900',901,blue)

if __name__=='__main__':
    unittest.main()

