"""Offline journal checks for the authenticated debug Market; no DCS required."""
import sys, tempfile, unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import market03, economy05
from manage04 import CONFIG
from campaign04 import validate

class FreeMarket(unittest.TestCase):
    def test_free_and_paid_share_validation(self):
        with tempfile.TemporaryDirectory() as root:
            bridge=SimpleNamespace(root=Path(root),session='a'*32,book={'orders':[],'session':'a'*32})
            kind=next(k for k,p in CONFIG['aircraft_parking'].items() if p in ('plane','large') and k in CONFIG['aircraft_prices'])
            q=dict(revision=0,kind=kind,basket={})
            self.assertEqual(market03.prepare(bridge,CONFIG,q,'b'*32,free=True),('aircraft',kind))
            self.assertEqual(bridge.book['orders'][0]['cost'],0)
            market03.prepare(bridge,CONFIG,dict(q,revision=1),'c'*32)
            self.assertEqual(bridge.book['orders'][1]['cost'],CONFIG['aircraft_prices'][kind])
            with self.assertRaises(ValueError):
                market03.prepare(bridge,CONFIG,dict(q,revision=2,kind='invalid'),'d'*32,free=True)
            with self.assertRaises(ValueError):
                market03.prepare(bridge,CONFIG,dict(q,revision=2,free=True),'e'*32)
            free=bridge.book['orders'][0]
            self.assertEqual(economy05.balance([dict(free,status='complete')],0,CONFIG),CONFIG['starting_cash'])
            sku=next(k for k,v in CONFIG['catalog'].items() if v['mass']<=18000)
            market03.prepare(bridge,CONFIG,dict(revision=2,kind='C-130',basket={sku:1}),'f'*32,free=True)
            self.assertEqual(bridge.book['orders'][-1]['cost'],0)
            self.assertEqual(bridge.book['orders'][-1]['mass'],CONFIG['catalog'][sku]['mass'])
if __name__=='__main__':
    unittest.main()
