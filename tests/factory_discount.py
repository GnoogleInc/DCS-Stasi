"""Factory purchase pricing is stable across territory changes."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from economy05 import discounted_price,site_policy

class Factory(unittest.TestCase):
    def test_rate_and_rounding(self):
        self.assertEqual(site_policy(['factory','factory'],5000)['factory_discount'],10)
        self.assertEqual(site_policy(['oil'],5000)['factory_discount'],0)
        self.assertEqual(discounted_price(65000,10),58500)
        self.assertEqual(discounted_price(15,10),13)
        self.assertEqual(discounted_price(1,10),1)
        self.assertEqual(discounted_price(500,0),500)
        for invalid in (True,5,20,-1):
            with self.assertRaises(ValueError): discounted_price(500,invalid)

if __name__=='__main__':
    unittest.main()
