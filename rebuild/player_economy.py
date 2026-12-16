"""Player loadout accounting, using fictional campaign catalogue prices."""
import hashlib
import json
from pathlib import Path
from warehouse_catalog import CONFIG, STAGED

ROOT=Path(__file__).resolve().parent
SOURCE=ROOT/'lua/player_economy.lua'

def price_rows():
    entries={k:(v['label'],v['price']) for k,v in STAGED.items()}
    entries.update({v['item']:(v['label'],v['price']) for v in CONFIG['catalog'].values() if v['kind']=='weapon'})
    return entries

def runtime():
    rows=','.join('{'+','.join((json.dumps(k),json.dumps(label),str(price)))+'}' for k,(label,price) in sorted(price_rows().items()))
    return SOURCE.read_text().replace('__PRICES__','{'+rows+'}')

def fingerprint():
    return hashlib.sha256(runtime().encode()).hexdigest()

def patch_runtime(raw):
    anchor=b'local function tick(_,now)'
    assert raw.count(anchor)==1
    raw=raw.replace(anchor,runtime().encode()+b'\n'+anchor)
    anchor=b'        local players=roster(b)\n        local safe=reconcile(b,players)'
    assert raw.count(anchor)==1
    return raw.replace(anchor,b'        local players=roster(b)\n        playerEconomy.poll(now)\n        local safe=reconcile(b,players)')

def settle(economy, new_cost, reserved):
    """Apply confirmed loads once; unpaid costs remain liabilities."""
    if type(new_cost) is not int or new_cost < 0 or reserved < 0:
        raise ValueError('Invalid player weapon charges')
    debt=economy.get('weapon_debt',0)+new_cost
    paid=min(debt,max(0,economy['cash']-reserved))
    return dict(economy,cash=economy['cash']-paid,
                adjustment=economy.get('adjustment',0)-paid,
                weapon_debt=debt-paid,weapon_spent=economy.get('weapon_spent',0)+paid)
