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
    # DCS simulator store references from PyDCS plane and weapon tables.
    'mig29a_r73':dict(model='MiG-29A',sku='r73',clsid='{FBC29BFE-3D24-4C64-B81D-941239D12249}',pylons=(1,7)),
    'mig29s_r73':dict(model='MiG-29S',sku='r73',clsid='{FBC29BFE-3D24-4C64-B81D-941239D12249}',pylons=(1,7)),
    'su27_r73':dict(model='Su-27',sku='r73',clsid='{FBC29BFE-3D24-4C64-B81D-941239D12249}',pylons=(1,10)),
    'j11_r73':dict(model='J-11A',sku='r73',clsid='{FBC29BFE-3D24-4C64-B81D-941239D12249}',pylons=(1,10)),
    'l39_bomb':dict(model='L-39ZA',sku='fab250m62',clsid='{FAB_250_M62}',pylons=(1,5),role='strike',category='bomb'),
    'su25_bomb':dict(model='Su-25',sku='fab250m62',clsid='{FAB_250_M62}',pylons=(3,8),role='strike',category='bomb'),
    'su25t_bomb':dict(model='Su-25T',sku='fab250m62',clsid='{FAB_250_M62}',pylons=(4,8),role='strike',category='bomb'),
    'tu95_store':dict(model='Tu-95MS',sku='z7m086',clsid='{Kh-555}',pylons=(2,9),role='bomber',category='missile'),
    'tu160_store':dict(model='Tu-160',sku='z7m089',clsid='{0290F5DE-014A-4BB1-9843-D717749B1DED}',pylons=(1,),units=6,role='bomber',category='missile'),
}
REQUEST=re.compile(r'([0-9]{1,12}):([0-9]{1,9})',re.ASCII)
MAX_PENDING=2


def role(p):
    return p.get('role','fighter')


def count(p):
    return len(p['pylons'])*p.get('units',1)


def source():
    rows=[]
    for key,p in sorted(PROFILES.items()):
        rows.append('[%s]={model=%s,clsid=%s,pylons={%s},role=%s,category=%s,count=%d}'%(
            json.dumps(key),json.dumps(p['model']),json.dumps(p['clsid']),
            ','.join(str(n) for n in p['pylons']),json.dumps(role(p)),
            json.dumps(p.get('category','missile')),count(p)))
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


def authorize(state,requests,previous,territory,config,*,commitment=None,seconds=None):
    """Return next ledger and session-local grants; publish only after save.

    Retain an existing grant while the identical request is outstanding.
    Failed or abandoned grants are not refunded or replayed after rehost.
    """
    next_state=state
    grants={}
    aircraft={str(row['at']):row for row in state.get('airframes',[])}
    for ident,nonce in sorted(requests.items(),key=lambda item:int(item[0])):
        row=aircraft.get(ident)
        if not row or row['role'] not in ('fighter','strike','bomber') or territory.get(row.get('home',row['base']))!='red' or ident in state.get('operations',{}):
            continue
        if ident in previous and previous[ident]['nonce']==nonce:
            grants[ident]=previous[ident]
            continue
        # The mission has a single pending request per airframe. Reject a
        # changed request until the previous one has disappeared at checkpoint.
        if ident in previous:
            continue
        local=next_state.get('ammo',ammo.empty())['bases'].get(row.get('home',row['base']),{})
        goods=ammo.prices(config)
        options=[(goods[p['sku']]['price'],key,p) for key,p in PROFILES.items()
                 if p['model']==row['model'] and role(p)==row['role'] and p['sku'] in goods
                 and p['sku'] in ammo.compatible(row['model'],config)
                 and (ammo.stock(local.get(p['sku'],{'bought':0,'issued':0}))>=count(p)
                      if seconds is None else seconds>0 and ammo.load_cost(next_state,row,{p['sku']:count(p)},config)<=max(0,next_state['cash']-config.get('cash_reserve',0)))]
        if not options:
            continue
        old=next_state.get('ammo',ammo.empty())['issues'].get(ident)
        serial=old['serial']+1 if old else 1
        # Only the MiG-21 has two existing implemented selectable profiles.
        # Prefer the upgraded profile on a deterministic share of its paid
        # sorties; if it is out of stock, use the available compatible one.
        if commitment is not None and row['model']=='MiG-21Bis':
            percent=commitment['advancedWeapons']
            newer=(int(ident)*17+serial*37)%100<percent
            preferred=[choice for choice in options if (choice[1]=='r60')==newer]
            options=preferred or options
        _,key,p=min(options,key=lambda choice:(choice[0],choice[1]))
        if seconds is None:
            next_state=ammo.issue(next_state,ident,serial,{p['sku']:count(p)},territory,config)
        else:
            next_state=ammo.purchase_issue(next_state,ident,serial,{p['sku']:count(p)},territory,config,seconds)
        grants[ident]=dict(nonce=nonce,profile=key)
    return next_state,grants


def wire(grants):
    if not grants:
        return 'none'
    return '|'.join(':'.join((ident,row['nonce'],row['profile']))
                    for ident,row in sorted(grants.items(),key=lambda item:int(item[0])))

