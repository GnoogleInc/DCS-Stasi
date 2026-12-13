"""Ordered quantities for the four configured native game items."""
from manage04 import CONFIG
KEYS=('aim120','aim9x','gbu12','mk82')


def validate_stock(stock):
    if not isinstance(stock,dict) or set(stock)!=set(KEYS) or any(type(n)!=int or not 0<=n<=1000000 for n in stock.values()):
        raise ValueError('Invalid Rayak stock')
    return stock


def stock_for(data):
    if 'inventory' in data:
        return validate_stock(data['inventory'])
    stock=CONFIG['starting_weapons'].copy()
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


def restore(data):
    pending='|'.join('aircraft' if o['action']=='aircraft' else counts(o['basket']) for o in data['orders'] if o['status']=='restart')
    return [counts(stock_for(data)),pending or counts({})]
