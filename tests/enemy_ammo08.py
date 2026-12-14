"""Finite per-base Red ammunition regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy06
import enemy_ammo08 as ammo
import territory06

CONFIG=dict(starting_cash=250000,territory_rate=5000,
            aircraft_prices={'MiG-21Bis':65000,'L-39ZA':65000},
            catalog={
                'test_missile':dict(kind='weapon',item='weapons.missiles.R-3S',price=400,label='Test missile'),
                'test_bomb':dict(kind='weapon',item='weapons.bombs.FAB-250-M62',price=500,label='Test bomb'),
                'wrong':dict(kind='weapon',item='weapons.missiles.AIM_9X',price=10,label='Incompatible'),
            })


class RedAmmo(unittest.TestCase):
    def setUp(self):
        self.territory=territory06.opening()
        self.base=next(iter(sorted(enemy06.AIRBASES)))
        self.state=dict(earned=0,carry=0,cash=185000,observations={},airframes=[
            dict(at=300,base=self.base,model='MiG-21Bis',role='fighter',cost=65000,tier=1)])
        self.bought=ammo.procure(self.state,300,self.territory,CONFIG,25)

    def test_paid_local_stock_and_interval(self):
        self.assertEqual(self.bought['cash'],183400)
        self.assertEqual(self.bought['ammo']['bases'][self.base]['test_missile'],dict(bought=4,issued=0))
        self.assertEqual(ammo.procure(self.bought,419,self.territory,CONFIG,25),self.bought)
        full=ammo.procure(self.bought,420,self.territory,CONFIG,25)
        self.assertEqual(full['ammo']['bases'][self.base]['test_missile']['bought'],8)
        self.assertEqual(ammo.procure(full,540,self.territory,CONFIG,25),full)
        self.assertEqual(ammo.procure(dict(self.state,cash=62500),300,self.territory,CONFIG,25)['cash'],62500)

    def test_persistent_issue_and_no_duplicate_or_free_stock(self):
        issued=ammo.issue(self.bought,'300',1,{'test_missile':2},self.territory,CONFIG)
        self.assertEqual(issued['cash'],self.bought['cash'])
        self.assertEqual(ammo.summary(issued,self.territory,CONFIG)['stock'],2)
        self.assertEqual(ammo.issue(issued,'300',1,{'test_missile':2},self.territory,CONFIG),issued)
        for serial,basket in [(1,{'test_missile':1}),(2,{'test_missile':3}),(2,{'wrong':1}),(3,{'test_missile':1})]:
            with self.assertRaises(ValueError):
                ammo.issue(issued,'300',serial,basket,self.territory,CONFIG)
        self.assertEqual(enemy06.validate(issued,CONFIG,300,[]),issued)
        self.assertEqual(enemy06.initial({'seconds':300,'enemy':issued},CONFIG),issued)
        advanced=enemy06.advance(issued,300,420,self.territory,[],[],CONFIG)
        self.assertEqual(advanced['cash'],issued['cash'])
        self.assertEqual(advanced['ammo'],issued['ammo'])

    def test_captured_base_and_lost_airframe(self):
        captured=dict(self.territory,**{self.base:'blue'})
        self.assertEqual(ammo.procure(self.bought,420,captured,CONFIG,25),self.bought)
        self.assertEqual(ammo.summary(self.bought,captured,CONFIG)['inaccessible'],4)
        with self.assertRaises(ValueError):
            ammo.issue(self.bought,'300',1,{'test_missile':1},captured,CONFIG)
        lost=dict(self.bought,operations={'300':'l'})
        self.assertEqual(ammo.procure(lost,420,self.territory,CONFIG,25),lost)
        with self.assertRaises(ValueError):
            ammo.issue(lost,'300',1,{'test_missile':1},self.territory,CONFIG)

    def test_treasury_rejects_unpaid_stock(self):
        with self.assertRaises(ValueError):
            enemy06.validate(dict(self.bought,cash=self.state['cash']),CONFIG,300,[])


if __name__=='__main__':
    unittest.main()
