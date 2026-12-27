"""Player loadout accounting, using fictional campaign catalogue prices."""
import hashlib
from ctypes import c_int64
import native_campaign as native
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

def settle(economy, new_cost, reserved, refund=0):
    """Settle cumulative receipt deltas: cancel unpaid weapon debt first,
    then return previously paid game currency without touching reservations."""
    if any(type(n) is not int or n<0 for n in (new_cost,reserved,refund)):
        raise ValueError('Invalid player weapon ledger delta')
    if native.lib:
        args=(economy['cash'],reserved,economy.get('weapon_debt',0),economy.get('weapon_spent',0),
              economy.get('weapon_refunded',0),new_cost,refund)
        if all(type(n) is int and 0<=n<10**12 for n in args):
            output=(c_int64*4)()
            status=native.lib.weapon_account(*args,output)
            if status<0:
                raise ValueError('Refund exceeds paid weapon ledger')
            if status:
                delta,due,spent,returned=output
                result=dict(economy,cash=economy['cash']+delta,
                            adjustment=economy.get('adjustment',0)+delta,weapon_debt=due,weapon_spent=spent)
                if returned or 'weapon_refunded' in economy:
                    result['weapon_refunded']=returned
                return result
    debt=economy.get('weapon_debt',0)+new_cost
    spent=economy.get('weapon_spent',0)
    returned=economy.get('weapon_refunded',0)
    cancelled=min(debt,refund)
    debt-=cancelled
    credit=refund-cancelled
    if credit>spent-returned:
        raise ValueError('Refund exceeds paid weapon ledger')
    paid=min(debt,max(0,economy['cash']+credit-reserved))
    result=dict(economy,cash=economy['cash']+credit-paid,
                adjustment=economy.get('adjustment',0)+credit-paid,
                weapon_debt=debt-paid,weapon_spent=spent+paid)
    if credit or 'weapon_refunded' in economy:
        result['weapon_refunded']=returned+credit
    return result
