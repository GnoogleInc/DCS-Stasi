"""Host-only session market. Caller holds the bridge lock throughout."""
import json
import os
import economy05
import release
import freight_prices
import warehouse_catalog
import supply06

LIMITS = {'C-130':18000, 'IL-76MD':40000}
FINAL = {'complete','lost','rejected','collected','review'}


def save(bridge):
    target = bridge.root / ('market-' + bridge.session + '.json')
    tmp = target.with_suffix('.tmp')
    with tmp.open('w',encoding='utf8') as f:
        json.dump(bridge.book, f, allow_nan=False)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp,target)


def refresh(bridge):
    if not bridge.session:
        return
    if getattr(bridge,'book',{}).get('session') != bridge.session:
        path = bridge.root / ('market-' + bridge.session + '.json')
        bridge.book = json.loads(path.read_text(encoding='utf8')) if path.exists() else {
            'session':bridge.session,'orders':[]}
    changed = False
    saved_session,saved=getattr(bridge,'saved_orders',(None,{}))
    for order in bridge.book['orders']:
        if saved_session==bridge.session and saved.get(order['id']) in FINAL:
            stage=saved[order['id']]
            if stage!=order['status']:
                order['status']=stage;changed=True
            continue
        if order['status'] in FINAL:
            continue
        key = order['id']
        stage = order['status']
        if bridge.last and bridge.last['id']==key:
            result = bridge.last['result']
            if result=='applied':
                stage = 'collected' if order['action'] in ('receipt','capture') else 'dispatched'
            else:
                stage = result
        if key in bridge.flights:
            stage = bridge.flights[key]['state']
        if stage != order['status']:
            order['status'] = stage
            changed = True
    if changed:
        save(bridge)
        campaign=getattr(bridge,"campaign",None)
        if campaign and campaign.session==bridge.session: campaign.publish_player_budget()


def summary(bridge,config):
    orders = bridge.book['orders']
    stock = {}
    available = config['starting_cash']-config['cash_reserve']
    for order in orders:
        if order['status']!='rejected':
            available -= order['cost']
        if order['status']=='complete':
            for k,n in order['basket'].items():
                stock[k] = stock.get(k,0)+n
    view=getattr(bridge,'economy_view',None)
    if view and view[0]==bridge.session:
        _,economy,saved,seconds=view
        reader=getattr(bridge,'reader',None)
        snapshot=reader.snapshot() if reader else {}
        elapsed=int(snapshot.get('elapsed',seconds)) if snapshot.get('release')==release.CURRENT and snapshot.get('status')=='recent' else seconds
        territory_view=getattr(bridge,'territory_view',(None,None))
        territory=territory_view[1] if territory_view[0]==bridge.session else None
        territory=economy05.productive(territory,getattr(getattr(bridge,"campaign",None),"outages",{})) if territory else None
        totals=economy05.projection(economy,saved,orders,config,elapsed-seconds,territory)
    else:
        # Earlier reports can still be displayed, but cannot authorise spending.
        totals=dict(cash=available,availableCash=available,reserved=0,defeated=False,nextIncome=None,rate=0,factory_discount=0)
    supply=getattr(bridge,'supply_view',None)
    supplies=supply06.projection(supply[1],supply[2],orders) if supply and supply[0]==bridge.session else None
    campaign=getattr(bridge,'campaign',None)
    if campaign and campaign.session==bridge.session:
        totals['availableCash']=max(0,totals['availableCash']-max(0,campaign.weapon_total-campaign.weapon_committed-(campaign.weapon_refunded-campaign.weapon_refund_committed)))
    if totals.get('weapon_debt',0):
        totals['availableCash']=0
    totals['availableCash']=max(0,totals['availableCash']-getattr(getattr(bridge,'campaign',None),'services',{}).get('blueDue',0))
    return dict(orders=orders,stock=stock,revision=len(orders),supplies=supplies,**totals)


def prepare(bridge,config,q,key,free=False):
    if not isinstance(q,dict) or set(q) not in ({'revision','kind','basket'},{'revision','kind','basket','discount'}):
        raise ValueError('Bad manifest')
    totals=summary(bridge,config)
    if type(q['revision']) is not int or q['revision']!=totals['revision']:
        raise RuntimeError('Orders changed. Refresh the map.')
    discount=0 if free else totals['factory_discount']
    if 'discount' in q and (type(q['discount']) is not int or q['discount']!=discount):
        raise RuntimeError('Factory ownership changed. Refresh the map quote.')
    kind,items=q['kind'],q['basket']
    if not isinstance(kind,str) or not isinstance(items,dict):
        raise ValueError('Invalid model or cargo')
    mass=0
    repairs=getattr(getattr(bridge,'campaign',None),'services',{}).get('repairs',{})
    if not free and kind=='Supplies' and 'w'+supply06.HQ in repairs:
        raise RuntimeError('Rayak warehouse under repair')
    if not free and kind!='Supplies' and 'r'+supply06.HQ in repairs:
        raise RuntimeError('Rayak runway under repair')
    if kind=='Supplies':
        if set(items)!={supply06.SKU} or type(items[supply06.SKU]) is not int or items[supply06.SKU]<1:
            raise ValueError('Invalid supply quantity')
        view=totals['supplies']
        if view is None:
            raise RuntimeError('Wait for the verified HQ supply ledger.')
        n=items[supply06.SKU]
        if n>view['free']:
            raise RuntimeError('Insufficient HQ storage.')
        action='supplies'
        kind='Supplies-'+str(n)
        cost=economy05.discounted_price(config['catalog'][supply06.SKU]['price'],discount)*n
    elif items:
        raise ValueError('Cargo purchases are disabled. Buy general supplies directly at HQ on the map.')
    else:
        action='aircraft'
        cost=config['aircraft_prices'].get(kind)
        if not cost or config['aircraft_parking'].get(kind) not in ('plane','large','helicopter'):
            raise ValueError('Physical delivery model unavailable')
        cost=economy05.discounted_price(cost,discount)
    # Free mode is selected exclusively by the authenticated host debug route,
    # never by a price or flag in the submitted Market manifest.
    if free:
        cost=0
    if cost>totals['availableCash']:
        raise RuntimeError('Insufficient campaign funds (confirmed cash minus pending reservations).')
    record=dict(id=key,action=action,status='submitted',kind=kind,basket=items,cost=cost,mass=mass)
    if discount:
        record['discount']=discount
    if action=='supplier':
        record['price_version']=freight_prices.CURRENT
    bridge.book['orders'].append(record)
    try:
        save(bridge)
    except OSError:
        bridge.book['orders'].pop()
        raise
    return action,kind



def prepare_capture(bridge,config,q,key):
    from ground06 import CAPTURE_COST
    totals=summary(bridge,config)
    mode=str(q['mode'])
    site=str(q['site'])
    territory=getattr(bridge,'territory_view',(None,{}))
    if territory[0]!=bridge.session or territory[1].get(site)!='neutral':
        raise RuntimeError('Select a currently neutral site.')
    cost=CAPTURE_COST[mode]
    if cost>totals['availableCash']:
        raise RuntimeError('Insufficient faction funds for this capture charter.')
    kind='Capture'+('Air' if mode=='air' else 'Ground')+'-'+site
    if any(o['action']=='capture' and o['kind'].endswith('-'+site) and o['status'] not in FINAL for o in bridge.book['orders']):
        raise RuntimeError('A capture charter is awaiting confirmation at this site.')
    bridge.book['orders'].append(dict(id=key,action='capture',status='submitted',kind=kind,basket={},mass=0,cost=cost))
    try: save(bridge)
    except OSError:
        bridge.book['orders'].pop()
        raise
