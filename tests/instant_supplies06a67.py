"""Instant map supply receipts: price, capacity, reservations and final credit."""
import sys,tempfile
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import market03, supply06, economy05, territory06
from manage04 import CONFIG, verify_orders
territory=territory06.opening()
data=dict(seconds=0,fleet='new',orders=[])
ledger=supply06.initial(data)
econ=economy05.initial(data,CONFIG)
with tempfile.TemporaryDirectory() as path:
    b=SimpleNamespace(root=Path(path),session='a'*32,book=dict(session='a'*32,orders=[]),economy_view=('a'*32,econ,[],0),supply_view=('a'*32,ledger,[]),territory_view=('a'*32,territory))
    q=dict(kind='Supplies',basket={'supplies':100},revision=0)
    assert market03.prepare(b,CONFIG,q,'1'*32)==('supplies','Supplies-100')
    order=b.book['orders'][0]
    assert order['cost']==100*CONFIG['catalog']['supplies']['price'] and order['mass']==0
    assert market03.summary(b,CONFIG)['supplies']['free']==ledger['sites'][supply06.HQ]['capacity']-ledger['sites'][supply06.HQ]['stock']-100
    for invalid in (dict(q,revision=1,basket={'supplies':100000}),dict(q,revision=1,kind='C-130')):
        try: market03.prepare(b,CONFIG,invalid,'2'*32)
        except (ValueError,RuntimeError): pass
        else: raise AssertionError('Invalid order accepted')
    order['status']='complete'
    new=supply06.advance(ledger,territory,[order])
    assert new['sites'][supply06.HQ]['stock']==ledger['sites'][supply06.HQ]['stock']+100
    assert supply06.advance(new,territory,[order])==new
    paid=economy05.advance(econ,0,0,[order],CONFIG)
    assert paid['cash']==econ['cash']-order['cost']
    verify_orders(dict(version=5,theatre='Syria',seconds=0,fleet='a:Su-25T',orders=[order],world={},inventory={},economy=paid,territory=territory,supply_ledger=new))
print('Instant supply purchase, capacity, charge and unique receipt passed')
