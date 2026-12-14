"""Versioned native ammunition quantities and friendly airbase snapshots."""
from manage04 import CONFIG
from freight_prices import EDITION_5, EDITION_6, EDITION_7, EDITION_8
from warehouse_catalog import KEYS, CORE_KEYS
import territory06


EDITION_8_KEYS=set(KEYS).intersection(EDITION_8)
EDITION_7_KEYS=set(KEYS).intersection(EDITION_7)
EDITION_6_KEYS=set(KEYS).intersection(EDITION_6)
PRE_EXPANSION_KEYS=set(KEYS).intersection(EDITION_5)
PRE_F104_KEYS=PRE_EXPANSION_KEYS-{'w_aim_9j','w_mk_82snakeye'}

def validate_stock(stock):
    if not isinstance(stock,dict) or set(stock) not in (set(CORE_KEYS),PRE_F104_KEYS,PRE_EXPANSION_KEYS,EDITION_6_KEYS,EDITION_7_KEYS,EDITION_8_KEYS,set(KEYS)) or any(type(n)!=int or not 0<=n<=1000000 for n in stock.values()):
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


def validate_sites(sites, territory):
    eligible={str(s['id']) for s in territory06.SITES if s['kind']=='airbase'
              and s['name']!='RAYAK' and territory.get(str(s['id']))=='blue'}
    if not isinstance(sites,dict) or not set(sites)<=eligible:
        raise ValueError('Invalid friendly airbase inventory')
    return {site:validate_stock(stock) for site,stock in sites.items()}


def snapshot_wire(stock, sites):
    return '|'.join([counts(stock)]+[site+':'+counts(sites[site]) for site in sorted(sites)])


def parse_snapshot(raw):
    fields=raw.split('|')
    if len(fields)>44:
        raise ValueError('Too many airbase inventories')
    sites={}
    for field in fields[1:]:
        site,sep,wire=field.partition(':')
        if not sep or not site.isascii() or not site.isdigit() or len(site)>6 or site!=str(int(site)) or site in sites:
            raise ValueError('Invalid or duplicate airbase stock')
        sites[site]=parse(wire)
    return parse(fields[0]),sites


def restore(data):
    pending='|'.join('aircraft' if o['action']=='aircraft' else counts(o['basket']) for o in data['orders'] if o['status']=='restart')
    sites=validate_sites(data.get('airbase_inventory',{}),territory06.initial(data))
    return [snapshot_wire(stock_for(data),sites),pending or counts({})]
