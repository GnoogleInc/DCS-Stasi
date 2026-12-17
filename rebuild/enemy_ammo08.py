"""Finite Red ammunition accounting. No native weapon grants or synthetic shots."""
import json
from copy import deepcopy
from pathlib import Path

import territory06

ROOT=Path(__file__).resolve().parents[1]
COMPAT=json.loads((ROOT/'src/Commander/WeaponCompatibility.json').read_text(encoding='utf8'))['aircraft']
BASES={str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and s['owner']=='red'}
BUY_INTERVAL=60
BATCH=24
TOTAL_BATCH=96
TARGET_PER_AIRFRAME=24
SECONDARY_PER_AIRFRAME=12
MAX_STOCK=192
MAX_COUNT=10**9


def empty():
    return dict(lastBuy=0,bases={},issues={})


def prices(config):
    return {k:v for k,v in config.get('catalog',{}).items()
            if v.get('kind')=='weapon' and type(v.get('price')) is int and v['price']>0}


def compatible(model,config):
    ids=set(COMPAT.get(model,()))
    # Explicit native-profile reference for AI-only bomber stores, which the
    # player compatibility index does not cover.
    ids.update({'Tu-95MS':('weapons.missiles.X_555',),
                'Tu-160':('weapons.missiles.X_65',)}.get(model,()))
    return {k for k,v in prices(config).items() if v['item'] in ids}


def stock(row):
    return row['bought']-row['issued']


def validate(ledger,rows,config,seconds):
    """Return historical purchase cost; all stock is derived, never granted."""
    if not isinstance(ledger,dict) or set(ledger)!={'lastBuy','bases','issues'}:
        raise ValueError('Invalid Red ammunition ledger')
    last=ledger['lastBuy']
    if type(last) is not int or not 0<=last<=seconds:
        raise ValueError('Invalid Red ammunition purchase clock')
    goods=prices(config)
    bases=ledger['bases']
    if not isinstance(bases,dict) or not set(bases)<=BASES:
        raise ValueError('Invalid Red ammunition airbase')
    total=0
    for base,basket in bases.items():
        if not isinstance(basket,dict) or not basket or not set(basket)<=set(goods):
            raise ValueError('Invalid Red ammunition catalogue')
        for sku,row in basket.items():
            if (not isinstance(row,dict) or set(row)!={'bought','issued'}
                    or type(row['bought']) is not int or type(row['issued']) is not int
                    or not 0<=row['issued']<=row['bought']<=MAX_COUNT
                    or stock(row)>MAX_STOCK):
                raise ValueError('Invalid Red ammunition balance')
            total+=row['bought']*goods[sku]['price']
    if (bool(bases) != bool(last)) or (last and last<1):
        raise ValueError('Invalid Red ammunition purchase history')
    ids={str(row['at']):row for row in rows}
    issues=ledger['issues']
    if not isinstance(issues,dict) or not set(issues)<=set(ids):
        raise ValueError('Invalid Red ammunition issue identity')
    for ident,receipt in issues.items():
        if (not isinstance(receipt,dict) or set(receipt) not in ({'serial','basket'},{'serial','basket','base'})
                or type(receipt['serial']) is not int or not 1<=receipt['serial']<=MAX_COUNT):
            raise ValueError('Invalid Red ammunition issue sequence')
        basket=receipt['basket']
        base=receipt.get('base',ids[ident]['base'])
        if (base not in BASES or not isinstance(basket,dict) or not basket
                or not set(basket)<=compatible(ids[ident]['model'],config)
                or any(type(n) is not int or not 1<=n<=MAX_STOCK
                       or n>bases.get(base,{}).get(k,{}).get('issued',0)
                       for k,n in basket.items())):
            raise ValueError('Invalid Red ammunition issue')
    # Last receipt quantities across aircraft must fit cumulative issued stock.
    last_totals={}
    for ident,receipt in issues.items():
        for k,n in receipt['basket'].items():
            key=(receipt.get('base',ids[ident]['base']),k)
            last_totals[key]=last_totals.get(key,0)+n
    if any(n>bases[b][k]['issued'] for (b,k),n in last_totals.items()):
        raise ValueError('Red ammunition issue exceeds recorded consumption')
    return total


def procure(state,seconds,territory,config,reserve_percent):
    """Buy bounded batches across needy home bases, respecting cash and compatibility."""
    ledger=state.get('ammo',empty())
    if seconds<1 or (ledger['lastBuy'] and seconds-ledger['lastBuy']<BUY_INTERVAL):
        return state
    goods=prices(config)
    # Exceptional reserve spending should make at least one already-owned
    # fighter usable, not buy a full stockpile while the game is under pressure.
    import enemy_qrf15
    import enemy_loadout09 as loadout
    if enemy_qrf15.queue(state,territory,seconds):
        emergency=[]
        armed=False
        for aircraft in state.get('airframes',[]):
            base=aircraft.get('home',aircraft['base'])
            op=state.get('operations',{}).get(str(aircraft['at']))
            if aircraft['role']!='fighter' or territory.get(base)!='red' or op in ('l','h'):
                continue
            if op in ('p','q'):
                armed=True
                break
            allowed=compatible(aircraft['model'],config)
            for profile in loadout.PROFILES.values():
                if 'sku' not in profile:  # emergency reserve uses the basic single-store game preset
                    continue
                sku=profile['sku']
                if profile['model']!=aircraft['model'] or loadout.role(profile)!='fighter' or sku not in allowed:
                    continue
                old=ledger['bases'].get(base,{}).get(sku,{'bought':0,'issued':0})
                need=max(0,loadout.count(profile)-stock(old))
                if not need:
                    armed=True
                    break
                cost=need*goods[sku]['price']
                if old['bought']+need<=MAX_COUNT and state['cash']-cost>=config.get('cash_reserve',0):
                    emergency.append((cost,int(base),sku,need))
            if armed:
                break
        if not armed and emergency:
            cost,base,sku,need=min(emergency)
            next_ledger=deepcopy(ledger)
            row=next_ledger['bases'].setdefault(str(base),{}).setdefault(sku,dict(bought=0,issued=0))
            row['bought']+=need
            next_ledger['lastBuy']=seconds
            return dict(state,ammo=next_ledger,cash=state['cash']-cost)
    demand={}
    for aircraft in state.get('airframes',[]):
        base=aircraft.get('home',aircraft['base'])
        if territory.get(base)!='red' or state.get('operations',{}).get(str(aircraft['at'])) in ('l','h'):
            continue
        role=aircraft['role']
        # Purchase only stores with implemented native simulator profiles.
        import enemy_loadout09 as loadout
        allowed=compatible(aircraft['model'],config)
        options=sorted({sku for p in loadout.PROFILES.values()
                        if p['model']==aircraft['model'] and loadout.role(p)==role
                        for sku in loadout.basket(p) if sku in allowed},key=lambda k:(goods[k]['price'],k))
        for index,sku in enumerate(options[:2]):
            key=(base,sku)
            target=TARGET_PER_AIRFRAME if index==0 else SECONDARY_PER_AIRFRAME
            demand[key]=min(MAX_STOCK,demand.get(key,0)+target)
    floor=max(config.get('cash_reserve',0),config['starting_cash']*reserve_percent//100)
    candidates=[]
    for (base,sku),target in demand.items():
        current=stock(ledger['bases'].get(base,{}).get(sku,{'bought':0,'issued':0}))
        if current<target:
            candidates.append((current/target,int(base),sku,target-current))
    if not candidates:
        return state
    next_ledger=deepcopy(ledger)
    cash=state['cash']
    remaining=TOTAL_BATCH
    for _,base_id,sku,need in sorted(candidates):
        if remaining<=0:
            break
        base=str(base_id)
        previous=next_ledger['bases'].get(base,{}).get(sku,{'bought':0,'issued':0})
        price=goods[sku]['price']
        n=min(BATCH,remaining,need,MAX_COUNT-previous['bought'],max(0,cash-floor)//price)
        if n<=0:
            continue
        row=next_ledger['bases'].setdefault(base,{}).setdefault(sku,dict(bought=0,issued=0))
        row['bought']+=n
        cash-=n*price
        remaining-=n
    if remaining==TOTAL_BATCH:
        return state
    next_ledger['lastBuy']=seconds
    return dict(state,ammo=next_ledger,cash=cash)


def issue(state,airframe_id,serial,basket,territory,config):
    """Debit a future sortie load once, before granting native weapons.

    An issued load is conservatively spent, including lost or unused stores.
    Native authorisation calls this before publishing a prepaid loadout grant.
    """
    if not isinstance(airframe_id,str) or type(serial) is not int or not 1<=serial<=MAX_COUNT:
        raise ValueError('Invalid Red ammunition issue identity')
    rows={str(row['at']):row for row in state.get('airframes',[])}
    aircraft=rows.get(airframe_id)
    if not aircraft or aircraft['role'] not in ('fighter','strike','bomber'):
        raise ValueError('Red airframe not eligible for ammunition')
    allowed=compatible(aircraft['model'],config)
    if (not isinstance(basket,dict) or not basket or not set(basket)<=allowed
            or any(type(n) is not int or not 1<=n<=MAX_STOCK for n in basket.values())):
        raise ValueError('Incompatible Red sortie load')
    ledger=state.get('ammo',empty())
    old=ledger['issues'].get(airframe_id)
    if old and serial==old['serial'] and basket==old['basket']:
        return state
    if serial!=(old['serial']+1 if old else 1):
        raise ValueError('Stale or repeated Red sortie issue')
    base=aircraft.get('home',aircraft['base'])
    if territory.get(base)!='red' or state.get('operations',{}).get(airframe_id) in ('l','h'):
        raise ValueError('Red airframe or home base unavailable')
    local=ledger['bases'].get(base,{})
    if any(k not in local or stock(local[k])<n for k,n in basket.items()):
        raise ValueError('Insufficient local Red ammunition')
    next_ledger=deepcopy(ledger)
    for k,n in basket.items():
        next_ledger['bases'][base][k]['issued']+=n
    next_ledger['issues'][airframe_id]=dict(serial=serial,basket=basket.copy())
    if base!=aircraft['base']:
        next_ledger['issues'][airframe_id]['base']=base
    return dict(state,ammo=next_ledger)


def load_cost(state, aircraft, basket, config):
    """Cost of additional game ammunition needed for this single load."""
    home=aircraft.get('home',aircraft['base'])
    local=state.get('ammo',empty())['bases'].get(home,{})
    goods=prices(config)
    return sum(max(0,n-stock(local.get(sku,{'bought':0,'issued':0})))*goods[sku]['price']
               for sku,n in basket.items())


def purchase_issue(state,airframe_id,serial,basket,territory,config,seconds):
    """Buy exactly the missing stores and issue once, as one saved transaction."""
    row=next((a for a in state['airframes'] if str(a['at'])==airframe_id),None)
    if row is None or type(seconds) is not int or seconds<1:
        raise ValueError('Invalid game rearm request')
    ledger=state.get('ammo',empty())
    prior=ledger['issues'].get(airframe_id)
    if prior and prior['serial']==serial and prior['basket']==basket:
        return state
    if not basket or not set(basket)<=compatible(row['model'],config) or any(
            type(n) is not int or not 1<=n<=MAX_STOCK for n in basket.values()):
        raise ValueError('Invalid game loadout')
    cost=load_cost(state,row,basket,config)
    if cost>max(0,state['cash']-config.get('cash_reserve',0)):
        raise ValueError('Insufficient Red funds for game loadout')
    next_ledger=deepcopy(ledger)
    base=row.get('home',row['base'])
    local=next_ledger['bases'].setdefault(base,{})
    for sku,n in basket.items():
        entry=local.setdefault(sku,dict(bought=0,issued=0))
        missing=max(0,n-stock(entry))
        if entry['bought']+missing>MAX_COUNT:
            raise ValueError('Red ammunition history limit')
        entry['bought']+=missing
    if cost:
        next_ledger['lastBuy']=seconds
    prepared=dict(state,ammo=next_ledger,cash=state['cash']-cost)
    return issue(prepared,airframe_id,serial,basket,territory,config)


def summary(state,territory,config):
    goods=prices(config)
    ledger=state.get('ammo',empty())
    names={str(s['id']):s['name'] for s in territory06.SITES}
    rows=[dict(base=base,baseName=names[base],sku=sku,label=goods[sku].get('label',sku),
               bought=row['bought'],issued=row['issued'],stock=stock(row),
               available=territory.get(base)=='red')
          for base,basket in sorted(ledger['bases'].items(),key=lambda row:int(row[0]))
          for sku,row in sorted(basket.items())]
    return dict(spent=sum(r['bought']*goods[r['sku']]['price'] for r in rows),
                stock=sum(r['stock'] for r in rows if r['available']),
                issued=sum(r['issued'] for r in rows),
                inaccessible=sum(r['stock'] for r in rows if not r['available']),
                rows=rows,lastBuy=ledger['lastBuy'],nativeEnabled=True)

