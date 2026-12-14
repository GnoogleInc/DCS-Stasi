"""First paid native DCS loadout handshake (simulation only).

Static store/pylon references from pydcs, dcs/planes.py and weapons_data.py.
The native DCS build still has to verify the payload after spawning.
"""
import hashlib
import json
import re

import enemy_ammo08 as ammo

PROFILES={
    'r3s':dict(model='MiG-21Bis',sku='r3s',clsid='{R-3S}',pylons=(1,5)),
    'r60':dict(model='MiG-21Bis',sku='r60',clsid='{R-60}',pylons=(1,5)),
}
REQUEST=re.compile(r'([0-9]{1,12}):([0-9]{1,9})',re.ASCII)
MAX_PENDING=2


def source():
    rows=[]
    for key,p in sorted(PROFILES.items()):
        rows.append('[%s]={model=%s,clsid=%s,pylons={%s}}'%(
            json.dumps(key),json.dumps(p['model']),json.dumps(p['clsid']),
            ','.join(str(n) for n in p['pylons'])))
    return ('{'+','.join(rows)+'}').encode('ascii')


def fingerprint():
    return hashlib.sha256(source()).hexdigest()


def split(raw):
    if raw is None or '~' not in raw:
        return raw,{}
    states,requests=raw.split('~',1)
    result={}
    if requests!='none':
        for token in requests.split('|'):
            match=REQUEST.fullmatch(token)
            if not match:
                raise ValueError('Malformed Red loadout request')
            ident,nonce=match.groups()
            if ident in result or int(nonce)<1:
                raise ValueError('Duplicate or invalid Red loadout request')
            result[ident]=nonce
    if len(result)>MAX_PENDING:
        raise ValueError('Too many Red loadout requests')
    return states,result


def authorize(state,requests,previous,territory,config):
    """Return next ledger and session-local grants; publish only after save.

    Retain an existing grant while the identical request is outstanding.
    Failed or abandoned grants are not refunded or replayed after rehost.
    """
    next_state=state
    grants={}
    aircraft={str(row['at']):row for row in state.get('airframes',[])}
    for ident,nonce in sorted(requests.items(),key=lambda item:int(item[0])):
        row=aircraft.get(ident)
        if not row or row['role']!='fighter' or territory.get(row['base'])!='red' or ident in state.get('operations',{}):
            continue
        if ident in previous and previous[ident]['nonce']==nonce:
            grants[ident]=previous[ident]
            continue
        # The mission has a single pending request per airframe. Reject a
        # changed request until the previous one has disappeared at checkpoint.
        if ident in previous:
            continue
        local=next_state.get('ammo',ammo.empty())['bases'].get(row['base'],{})
        goods=ammo.prices(config)
        options=[(goods[p['sku']]['price'],key,p) for key,p in PROFILES.items()
                 if p['model']==row['model'] and p['sku'] in ammo.compatible(row['model'],config)
                 and ammo.stock(local.get(p['sku'],{'bought':0,'issued':0}))>=len(p['pylons'])]
        if not options:
            continue
        _,key,p=min(options,key=lambda choice:(choice[0],choice[1]))
        old=next_state.get('ammo',ammo.empty())['issues'].get(ident)
        serial=old['serial']+1 if old else 1
        next_state=ammo.issue(next_state,ident,serial,{p['sku']:len(p['pylons'])},territory,config)
        grants[ident]=dict(nonce=nonce,profile=key)
    return next_state,grants


def wire(grants):
    if not grants:
        return 'none'
    return '|'.join(':'.join((ident,row['nonce'],row['profile']))
                    for ident,row in sorted(grants.items(),key=lambda item:int(item[0])))
