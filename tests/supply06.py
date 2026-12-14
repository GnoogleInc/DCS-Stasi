"""Supply accounting and market reservation tests, independent of DCS."""
import copy
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import supply06 as s
import territory06
import market03
import freight_prices
from manage04 import CONFIG


def order(key,qty,status):
    return dict(id=key*32,action='supplier',kind='C-130',basket={'supplies':qty},
                status=status,cost=qty*100,mass=qty*5,price_version=4)


class Supplies(unittest.TestCase):
    def setUp(self):
        self.territory=territory06.opening()
        self.fresh=s.initial(dict(fleet='new',orders=[]))

    def test_grants_and_migration(self):
        self.assertEqual(self.fresh['sites'][s.HQ],{'stock':2000,'capacity':10000})
        self.assertEqual(s.initial(dict(fleet='a:Su-25T',orders=[]))['grant'],0)
        self.assertEqual(s.initial(dict(fleet='a:Su-25T',orders=[],supply_ledger=self.fresh)),self.fresh)
        with self.assertRaises(ValueError):
            s.initial(dict(fleet='a:Su-25T',orders=[order('a',1,'complete')]))

    def test_confirmed_credit_and_restart(self):
        queued=order('a',500,'submitted')
        complete=dict(queued,status='complete')
        self.assertEqual(s.advance(self.fresh,self.territory,[queued]),self.fresh)
        self.assertEqual(s.projection(self.fresh,[],[complete])['incoming'],500)
        updated=s.advance(self.fresh,self.territory,[complete])
        self.assertEqual(updated['sites'][s.HQ]['stock'],2500)
        self.assertEqual(s.advance(updated,self.territory,[complete]),updated)
        view=s.projection(updated,[complete],[complete])
        self.assertEqual((view['total'],view['incoming'],view['free']),(2500,0,7500))
        data=dict(fleet='a:Su-25T',orders=[complete],territory=self.territory,supply_ledger=updated)
        self.assertEqual(s.initial(data),updated)
        self.assertEqual(s.pending([dict(queued,status='restart')],[dict(queued,status='rejected')]),500)
        bad=copy.deepcopy(updated)
        bad['sites'][s.HQ]['stock']+=1
        with self.assertRaises(ValueError):
            s.validate(bad,self.territory,[complete])

    def test_capture_and_quote(self):
        site=next(k for k,v in self.territory.items() if v=='red')
        changed={**self.territory,site:'blue'}
        updated=s.advance(self.fresh,changed,[])
        self.assertEqual(updated['sites'][site]['stock'],0)
        self.assertFalse(s.quote(updated,site,'ciws')['affordable'])
        self.assertTrue(s.quote(updated,s.HQ,'ciws',4)['affordable'])
        self.assertFalse(s.quote(updated,s.HQ,'ciws',5)['affordable'])
        self.assertTrue(s.quote(updated,s.HQ,'ciws')['canDeploy'])
        self.assertFalse(s.quote(updated,site,'ciws')['canDeploy'])
        with self.assertRaises(ValueError):
            s.quote(self.fresh,site,'ciws')

    def test_capacity_and_market(self):
        with self.assertRaises(ValueError):
            s.advance(self.fresh,self.territory,[order('a',8001,'complete')])
        with tempfile.TemporaryDirectory() as tmp:
            session='a'*32
            # 9,900 stored; reserve capacity for at most another 100 points.
            old=order('b',7900,'complete')
            old['cost']=0
            ledger=s.advance(self.fresh,self.territory,[old])
            bridge=SimpleNamespace(root=Path(tmp),session=session,
                book={'session':session,'orders':[old]},
                supply_view=(session,ledger,[old]))
            freight_prices.check_catalog(CONFIG)
            market03.prepare(bridge,CONFIG,dict(revision=1,kind='C-130',
                basket={'supplies':100}),'c'*32)
            receipt=bridge.book['orders'][-1]
            self.assertEqual((receipt['cost'],receipt['mass'],receipt['price_version']),(10000,500,freight_prices.CURRENT))
            self.assertEqual(market03.summary(bridge,CONFIG)['supplies']['free'],0)
            with self.assertRaises(RuntimeError):
                market03.prepare(bridge,CONFIG,dict(revision=2,kind='C-130',
                    basket={'supplies':1}),'d'*32)
            self.assertEqual(len(bridge.book['orders']),2)
            with self.assertRaises(ValueError):
                market03.prepare(bridge,CONFIG,dict(revision=2,kind='C-130',
                    basket={'truck':1}),'e'*32)


if __name__=='__main__':
    unittest.main()
