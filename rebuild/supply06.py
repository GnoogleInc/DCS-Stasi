"""Persistent player supplies. Pure checkpoint accounting, no simulated spawn.
Verified purchase receipts are the source of purchased supply credit.
"""
import json
from pathlib import Path
import territory06
import ground06
import transport07

ROOT=Path(__file__).resolve().parents[1]
RULES=json.loads((ROOT/'src/Commander/GroundCatalogue.json').read_text(encoding='utf8'))
SKU='supplies'
HQ=str(next(s['id'] for s in territory06.SITES if s['owner']=='blue'))
SITES={str(s['id']):s for s in territory06.SITES}
RECIPES={r['id']:r for r in RULES['recipes']}
OPENING=RULES['opening_points']


def capacity(site):
    return RULES['capacity']['hq' if site==HQ else SITES[site]['kind']]


def quantity(order):
    return order['basket'].get(SKU,0) if order['action'] in ('supplier','supplies') else 0


def received(orders):
    return sum(quantity(o) for o in orders if o['status']=='complete')


def build_ledger(grant,territory,orders,ground=(),transfers=()):
    territory06.validate(territory)
    if type(grant) is not int or grant not in (0,OPENING):
        raise ValueError('Invalid opening supply grant')
    sites={key:dict(stock=0,capacity=capacity(key)) for key,owner in territory.items() if owner=='blue'}
    transfers=transport07.validate(transfers,ground)
    sites.update({'farp:'+str(i):dict(stock=n,capacity=transport07.CAPACITY) for i,n in transport07.stock(transfers,ground).items()})
    gross=grant+received(orders)-ground06.hq_spent(ground)-transport07.debit(transfers)
    refund=ground06.recovered(ground)
    sites[HQ]['stock']=gross+refund
    if sites[HQ]['stock']<0:
        raise ValueError('Construction exceeds verified supply credit')
    waiting=max(0,sites[HQ]['stock']-sites[HQ]['capacity'])
    if waiting>refund:
        raise ValueError('Supply stock exceeds HQ storage capacity')
    sites[HQ]['stock']-=waiting
    ledger=dict(version=1,grant=grant,sites=sites)
    if transfers:
        ledger['transfers']=transfers
    if waiting:
        ledger['recovery_waiting']=waiting
    return ledger


def validate(ledger,territory,orders,ground=()):
    if not isinstance(ledger,dict) or set(ledger)-{'recovery_waiting','transfers'}!={'version','grant','sites'} or type(ledger['version']) is not int or ledger['version']!=1:
        raise ValueError('Invalid supply ledger')
    expected=build_ledger(ledger['grant'],territory,orders,ground,ledger.get('transfers',[]))
    # Older FARP foundation saves had no local stock row until this release.
    legacy_sites={k:v for k,v in expected['sites'].items() if not k.startswith('farp:')}
    if 'transfers' not in ledger and ledger.get('sites')==legacy_sites:
        ledger=dict(ledger,sites=expected['sites'])
    if not isinstance(ledger['sites'],dict) or set(ledger['sites'])!=set(expected['sites']):
        raise ValueError('Supply sites do not match friendly ownership')
    for key,row in ledger['sites'].items():
        if not isinstance(row,dict) or set(row)!={'stock','capacity'} or any(type(n) is not int for n in row.values()) or row!=expected['sites'][key]:
            raise ValueError('Supply stock does not match verified receipts')
    if ledger.get('recovery_waiting',0)!=expected.get('recovery_waiting',0) or ('recovery_waiting' in ledger and (type(ledger['recovery_waiting']) is not int or ledger['recovery_waiting']<=0)):
        raise ValueError('Invalid recovery reserve')
    return expected


def initial(data):
    territory=territory06.initial(data)
    orders=data['orders']
    if 'supply_ledger' in data:
        return validate(data['supply_ledger'],territory,orders,data.get('ground',[]))
    if any(quantity(o) for o in orders):
        raise ValueError('Supply orders require a supply ledger')
    # No retroactive opening grant to existing campaigns.
    return build_ledger(OPENING if data.get('fleet')=='new' else 0,territory,orders)


def advance(previous,territory,orders,ground=(),transfers=None):
    # Derive credited points from the immutable final order IDs, rather than
    # incrementing on a log message; duplicate receipts cannot mint stock.
    return build_ledger(previous['grant'],territory,orders,ground,previous.get('transfers',[]) if transfers is None else transfers)


def pending(saved,live):
    confirmed={o['id']:o for o in saved}
    current={o['id']:o for o in live}
    result=0
    for key in set(confirmed)|set(current):
        old=confirmed.get(key)
        if old and old['status'] in ('complete','lost','rejected','collected'):
            continue
        row=old if old and old['status'] in ('restart','review') else current.get(key,old)
        if row['status'] not in ('lost','rejected','collected'):
            result+=quantity(row)
    return result


def construction_credit(ledger,ground):
    return ledger['sites'][HQ]['stock']+ground06.hq_spent(ground)+transport07.debit(ledger.get('transfers',[]))


def projection(ledger,saved,live):
    outstanding=pending(saved,live)
    hq=ledger['sites'][HQ]
    return dict(hq=HQ,sites=ledger['sites'],incoming=outstanding,
                total=sum(row['stock'] for row in ledger['sites'].values()),
                free=max(0,hq['capacity']-hq['stock']-outstanding),
                price=RULES['point_price'],mass=RULES['point_mass'],recoveryWaiting=ledger.get('recovery_waiting',0),
                transports=ledger.get('transfers',[]),fieldCaches=transport07.field_stock(ledger.get('transfers',[])),inTransit=sum(r['amount'] for r in ledger.get('transfers',[]) if r['state']=='loaded'))


def quote(ledger,site,recipe,quantity=1):
    if not isinstance(site,str) or site not in ledger['sites'] or recipe not in RECIPES:
        raise ValueError('Unknown friendly site or construction recipe')
    if type(quantity) is not int or not 1<=quantity<=100:
        raise ValueError('Invalid construction quantity')
    cost=RECIPES[recipe]['points']*quantity
    available=ledger['sites'][site]['stock']
    native=recipe in ground06.BUILD
    enabled=native and (site==HQ or (site.startswith('farp:') and recipe!='farp'))
    return dict(site=site,recipe=recipe,quantity=quantity,cost=cost,
                available=available,affordable=RECIPES[recipe].get('faction','blue') in ('blue','both') and available>=cost,canDeploy=enabled)


def reference():
    return dict(version=RULES['version'],recipes=RULES['recipes'],
                capacity=RULES['capacity'],price=RULES['point_price'],
                mass=RULES['point_mass'],opening=OPENING)

