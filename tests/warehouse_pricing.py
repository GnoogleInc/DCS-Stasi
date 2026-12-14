"""Regression coverage for current freight price editions and warehouse gate."""
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import market03
import inventory05
import freight_prices
import warehouse_catalog
from manage04 import CONFIG, verify_orders


class WarehousePricing(unittest.TestCase):
    def test_prices_and_old_receipts(self):
        freight_prices.check_catalog(CONFIG)
        warehouse_catalog.validate_catalog(CONFIG)
        self.assertEqual(freight_prices.quote({'gbu12': 2, 'mk82': 1}, 1), 2900)
        self.assertEqual(freight_prices.quote({'gbu12': 2, 'mk82': 1}, 2), 3500)
        with tempfile.TemporaryDirectory() as tmp:
            b = SimpleNamespace(root=Path(tmp), session='a'*32,
                book={'session':'a'*32, 'orders':[]})
            market03.prepare(b,CONFIG,dict(revision=0,kind='C-130',
                basket={'gbu12':2,'mk82':1}),'b'*32)
            order = dict(b.book['orders'][0],status='complete')
            self.assertEqual((order['cost'],order['mass'],order['price_version']),(3500,810,5))
            def verify(o):
                verify_orders(dict(version=1,theatre='Syria',seconds=0,
                    fleet='a:Su-25T',orders=[o]))
            verify(order)
            old = dict(order,cost=2900)
            del old['price_version']
            verify(old)
            with self.assertRaises(ValueError):
                verify(dict(order,cost=2900))
            with self.assertRaises(ValueError):
                verify(dict(order,price_version=999))
            self.assertEqual(inventory05.counts(order['basket']).split(':')[:4],['0','0','2','1'])
            verify(dict(order,price_version=2))
            verify(dict(order,price_version=4))
            self.assertEqual(freight_prices.quote({'w_aim_9j':2,'w_mk_82snakeye':2},5),2500)
            with self.assertRaises(ValueError):
                freight_prices.quote({'w_aim_9j':1},4)

    def test_verified_stock_required(self):
        for stock in (None,'blocked',{'gbu12':3}):
            with self.assertRaises(RuntimeError):
                warehouse_catalog.require_ready(stock)
        from warehouse_catalog import KEYS
        wire=':'.join(['16','16','10','24']+['0']*(len(KEYS)-4))
        stock,missing=inventory05.parse_report(wire+'|'+'1'*len(KEYS))
        self.assertEqual(missing,set())
        with self.assertRaises(RuntimeError):
            warehouse_catalog.require_ready(stock,{'gbu12'},{'gbu12':1})
        warehouse_catalog.require_ready(stock)
        order=dict(status='complete',basket={'gbu12':2})
        self.assertEqual(inventory05.stock_for(dict(inventory=stock,orders=[order]))['gbu12'],10)
        with self.assertRaises(ValueError):
            inventory05.parse('16:16:10')


if __name__ == '__main__':
    unittest.main()
