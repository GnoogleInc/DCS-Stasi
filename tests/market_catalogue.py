"""Offline market coverage, order acceptance and inventory migration."""
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'rebuild'))
import freight_prices
import inventory05 as inventory
import market03
import warehouse_catalog as warehouse
from manage04 import CONFIG


class MarketCatalogue(unittest.TestCase):
    def test_coverage_and_orders(self):
        source = json.loads((ROOT/'src/Commander/WeaponCompatibility.json').read_text(encoding='utf8'))
        items = {CONFIG['catalog'][k]['item'] for k in warehouse.KEYS}
        self.assertTrue(set(source['items']) <= items)
        self.assertGreaterEqual(len(items), 484)
        self.assertEqual(len(inventory.EDITION_8_KEYS), 478)
        self.assertEqual(len(inventory.EDITION_7_KEYS), 408)
        self.assertEqual(len(inventory.EDITION_6_KEYS), 184)
        self.assertLess(len(inventory.counts(dict.fromkeys(warehouse.KEYS,1000000))),4096)
        with self.assertRaises(ValueError):
            freight_prices.quote({'z7b001':1},6)
        for ids in source['aircraft'].values():
            self.assertTrue(set(ids) <= items)
        self.assertEqual(len(items), len(warehouse.KEYS))
        with TemporaryDirectory() as folder:
            for index, key in enumerate(warehouse.KEYS):
                bridge = SimpleNamespace(root=Path(folder), session='test', book={'orders': []})
                q = dict(revision=0, kind='C-130', basket={key: 1})
                market03.prepare(bridge, CONFIG, q, str(index))
                order = bridge.book['orders'][0]
                self.assertEqual(order['cost'], CONFIG['catalog'][key]['price'])
                self.assertEqual(order['mass'], CONFIG['catalog'][key]['mass'])
                self.assertEqual(order['price_version'], freight_prices.CURRENT)

    def test_inventory(self):
        for keys in (warehouse.CORE_KEYS, inventory.PRE_F104_KEYS, inventory.PRE_EXPANSION_KEYS, inventory.EDITION_6_KEYS, inventory.EDITION_7_KEYS, inventory.EDITION_8_KEYS):
            old = {k: i+1 for i,k in enumerate(sorted(keys))}
            new = inventory.validate_stock(old)
            self.assertEqual(new, {k: old.get(k,0) for k in warehouse.KEYS})
        stock = {k: i+1 for i,k in enumerate(warehouse.KEYS)}
        sites = {'123': new}
        self.assertEqual(inventory.parse_snapshot(inventory.snapshot_wire(stock,sites)), (stock,sites))
        mask = '1'*(len(stock)-1)+'0'
        read, missing = inventory.parse_report(inventory.counts(stock)+'|'+mask)
        self.assertEqual(read,stock)
        with self.assertRaises(RuntimeError):
            warehouse.require_ready(read,missing,{warehouse.KEYS[-1]:1})
        self.assertEqual(freight_prices.quote({'mk82':1},5),freight_prices.quote({'mk82':1},6))
        with self.assertRaises(ValueError):
            freight_prices.quote({'z6b001':1},5)


if __name__ == '__main__':
    unittest.main()
