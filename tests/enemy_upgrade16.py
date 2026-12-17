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
        losses=[sorted(territory06.GARRISON_SLOTS & {k+':1' for k in up.SITES if up.SITES[k]['owner']=='red'})[0]]
        site=losses[0].split(':')[0]
        self.assertEqual(up.procure(state,120,territory,[],config,25),state)
        bought=up.procure(state,120,territory,losses,config,25)
        self.assertEqual(bought['cash'],230000)
        self.assertEqual(up.wire(bought['upgrades']),site+':0:1')
        self.assertEqual(up.procure(bought,240,territory,losses,config,25),bought)
        confirmed=up.confirm(bought['upgrades'],site+':1',121)
        self.assertEqual(up.wire(confirmed),site+':1:1')
        self.assertEqual(up.validate(confirmed,121,losses),20000)
        self.assertEqual(up.confirm(confirmed,'none',122),confirmed)
        losses=sorted(losses+[site+':'+str(up.baseline(site)+1)])
        second=up.procure(dict(bought,upgrades=confirmed),240,territory,losses,config,25)
        self.assertEqual(second['cash'],210000)
        self.assertEqual(up.validate(second['upgrades'],240,losses),40000)
        with self.assertRaises(ValueError):
            up.confirm({},site+':1',121)
        self.assertEqual(up.split('none~none~none~'+site),('none~none~none',site))
        self.assertEqual(up.split('none~none~none'),('none~none~none',None))



if __name__=='__main__':
    unittest.main()

