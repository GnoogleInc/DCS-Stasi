"""Ordered quantities for the four configured native game items."""
from manage04 import CONFIG
from warehouse_catalog import KEYS, CORE_KEYS


def validate_stock(stock):
    if not isinstance(stock,dict) or set(stock) not in (set(CORE_KEYS),set(KEYS)) or any(type(n)!=int or not 0<=n<=1000000 for n in stock.values()):
        raise ValueError('Invalid Rayak stock')
    return {key:stock.get(key,0) for key in KEYS}


def stock_for(data):
    if 'inventory' in data:
        return validate_stock(data['inventory'])
    opening=CONFIG['starting_weapons'] if data.get('fleet')=='new' else CONFIG['legacy_starting_weapons']
    stock={key:opening.get(key,0) for key in KEYS}
    for order in data['orders']:
        if order['status']=='complete':
            for key in KEYS:
                stock[key]+=order['basket'].get(key,0)
    return validate_stock(stock)


def counts(basket):
    return ':'.join(str(basket.get(k,0)) for k in KEYS)


def parse(raw):
    values=list(map(int,raw.split(':')))
    if len(values)!=len(KEYS):
        raise ValueError('Incomplete warehouse report')
    return validate_stock(dict(zip(KEYS,values)))


def parse_report(raw):
    # Live reports have an explicit per-item support mask. Checkpoints retain
    # intended counts even for native items not available in this installation.
    counts_raw,sep,mask=raw.partition('|')
    if not sep or len(mask)!=len(KEYS) or set(mask)-{'0','1'}:
        raise ValueError('Missing native warehouse support mask')
    return parse(counts_raw),{key for key,flag in zip(KEYS,mask) if flag=='0'}


def restore(data):
    pending='|'.join('aircraft' if o['action']=='aircraft' else counts(o['basket']) for o in data['orders'] if o['status']=='restart')
    return [counts(stock_for(data)),pending or counts({})]
