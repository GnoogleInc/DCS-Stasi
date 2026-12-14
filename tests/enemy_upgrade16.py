import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_upgrade16 as up
import territory06


class Upgrades(unittest.TestCase):
    def test_purchase_and_confirm(self):
        territory=territory06.opening()
        config=dict(starting_cash=250000,cash_reserve=0)
        state=dict(cash=250000)
        self.assertEqual(up.procure(state,899,territory,[],config,25),state)
        bought=up.procure(state,900,territory,[],config,25)
        self.assertEqual(bought['cash'],230000)
        site=next(iter(bought['upgrades']))
        self.assertEqual(up.wire(bought['upgrades']),site+':p')
        self.assertEqual(up.procure(bought,1800,territory,[],config,25),bought)
        confirmed=up.confirm(bought['upgrades'],site,901)
        self.assertEqual(up.wire(confirmed),site+':a')
        self.assertEqual(up.validate(confirmed,901),20000)
        self.assertEqual(up.confirm(confirmed,'none',902),confirmed)
        second=up.procure(dict(bought,upgrades=confirmed),1800,territory,[],config,25)
        other=next(k for k in second['upgrades'] if k!=site)
        self.assertNotEqual(up.SITES[site]['kind'],up.SITES[other]['kind'])
        with self.assertRaises(ValueError):
            up.confirm({},site,901)
        self.assertEqual(up.split('none~none~none~'+site),('none~none~none',site))
        self.assertEqual(up.split('none~none~none'),('none~none~none',None))


if __name__=='__main__':
    unittest.main()
