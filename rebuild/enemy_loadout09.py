"""First paid native DCS loadout handshake (simulation only).

Static store/pylon references from pydcs, dcs/planes.py and weapons_data.py.
The native DCS build still has to verify the payload after spawning.
"""
import hashlib
import json
import re
from collections import Counter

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
# DCS-only store IDs/pylon references from the same pinned PyDCS source
# blobs recorded in WeaponCompatibility.json. Each entry is still subject
# to the native registration readback and the campaign compatibility ledger.
def mixed(model, base, extra_sku, extra_clsid, extra_pylons):
    return dict(model=model,quality=2,stores=(
        dict(sku=base['sku'],clsid=base['clsid'],pylons=base['pylons']),
        dict(sku=extra_sku,clsid=extra_clsid,pylons=extra_pylons)))

PROFILES.update({
    'mig29a_game_full':mixed('MiG-29A',PROFILES['mig29a_r73'],'w_p_27p','{9B25D316-0434-4954-868F-D51DB1A38DF0}',(3,5)),
    'mig29s_game_full':mixed('MiG-29S',PROFILES['mig29s_r73'],'z6m045','{B4C01D60-A8A3-4237-BD72-CA7655BC0FE9}',(3,5)),
    'su27_game_full':mixed('Su-27',PROFILES['su27_r73'],'w_p_27p','{9B25D316-0434-4954-868F-D51DB1A38DF0}',(4,7)),
    'j11_game_full':mixed('J-11A',PROFILES['j11_r73'],'z6m045','{B4C01D60-A8A3-4237-BD72-CA7655BC0FE9}',(4,7)),
    'su25t_game_alt':dict(model='Su-25T',sku='w_kab_500kr',clsid='{E2C426E3-8B10-4E09-B733-9CDC26520F48}',pylons=(5,7),role='strike',category='bomb',quality=2),
})
PROFILES['r60']['quality']=2

# Sparse game presets use a subset of the existing native store references.
# Full means the complete existing preset, not every physical station on the
# aircraft. A single indivisible rack has no sparse variant.
for key,profile in tuple(PROFILES.items()):
    original=profile.get('stores',(profile,))
    if len(original)>1:
        reduced=original[-1:]
    elif len(original[0]['pylons'])>1:
        reduced=(dict(original[0],pylons=original[0]['pylons'][:1]),)
    else:
        continue
    PROFILES[key+'_sparse']=dict(model=profile['model'],role=profile.get('role','fighter'),
        category=profile.get('category','missile'),quality=profile.get('quality',1),
        size='sparse',stores=reduced)

# Native simulator stores from pydcs Su_25T and weapons_data. The utility
# pod has no ammunition debit. This preset is never a routine strike option.
PROFILES['su25t_sead']=dict(model='Su-25T',role='strike',category='missile',
    sku='w_x_25mp',clsid='{Kh-25MP}',pylons=(4,8),sead=True,
    equipment={6:'{0519A264-0AB6-11d6-9193-00A0249B6F00}'})
REQUEST=re.compile(r'([0-9]{1,12}):([0-9]{1,9})(:s)?',re.ASCII)


def role(p):
    return p.get('role','fighter')


def stores(p):
    return p.get('stores',(p,))

def basket(p):
    result=Counter()
    for store in stores(p):
        result[store['sku']]+=len(store['pylons'])*store.get('units',1)
    return dict(result)

def count(p):
    return sum(basket(p).values())

def source():
    rows=[]
    for key,p in sorted(PROFILES.items()):
        pylons=dict(p.get('equipment',{}))
        for store in stores(p):
            for n in store['pylons']:
                if n in pylons:
                    raise ValueError("Duplicate DCS pylon in game preset "+key)
                pylons[n]=store['clsid']
        payload='{'+','.join('[%d]=%s'%(n,json.dumps(clsid)) for n,clsid in sorted(pylons.items()))+'}'
        rows.append('[%s]={model=%s,payload=%s,role=%s,category=%s,count=%d,sead=%s}'%(
            json.dumps(key),json.dumps(p['model']),payload,json.dumps(role(p)),
            json.dumps(p.get('category','missile')),count(p),'true' if p.get('sead') else 'false'))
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
            ident,nonce,special=match.groups()
            if ident in result or int(nonce)<1:
                raise ValueError('Duplicate or invalid Red loadout request')
            result[ident]=nonce+('s' if special else '')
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
        sead=nonce.endswith('s')
        if sead: nonce=nonce[:-1]
        row=aircraft.get(ident)
        if not row or row['role'] not in ('fighter','strike','bomber') or territory.get(row.get('home',row['base']))!='red' or ident in state.get('operations',{}):
            continue
        if ident in previous and previous[ident]['nonce']==nonce:
            if bool(PROFILES[previous[ident]['profile']].get('sead'))==sead:
                grants[ident]=previous[ident]
            continue
        # The mission has a single pending request per airframe. Reject a
        # changed request until the previous one has disappeared at checkpoint.
        if ident in previous:
            continue
        local=next_state.get('ammo',ammo.empty())['bases'].get(row.get('home',row['base']),{})
        goods=ammo.prices(config)
        allowed=ammo.compatible(row['model'],config)
        options=[]
        for key,p in PROFILES.items():
            if bool(p.get('sead'))!=sead or p['model']!=row['model'] or role(p)!=row['role']:
                continue
            items=basket(p)
            if not set(items)<=allowed or not set(items)<=goods.keys():
                continue
            if seconds is None:
                affordable=all(ammo.stock(local.get(sku,{'bought':0,'issued':0}))>=n for sku,n in items.items())
            else:
                affordable=seconds>0 and ammo.load_cost(next_state,row,items,config)<=max(0,next_state['cash']-config.get('cash_reserve',0))
            if affordable:
                options.append((sum(goods[sku]['price']*n for sku,n in items.items()),key,p,items))
        if not options:
            continue
        old=next_state.get('ammo',ammo.empty())['issues'].get(ident)
        serial=old['serial']+1 if old else 1
        # Apply the game equipment policy to every implemented preset, with
        # an affordable compatible fallback rather than blocking a sortie.
        if commitment is not None:
            newer=(int(ident)*17+serial*37)%100<commitment['advancedWeapons']
            preferred=[choice for choice in options if (choice[2].get('quality',1)>1)==newer]
            options=preferred or options
        # Both game sizes are valid. Routine sorties alternate between the
        # two; with time, larger game presets become more frequent. An
        # unaffordable preferred size falls back to the one we can buy.
        if commitment is not None:
            full_percent=40+commitment['advancedWeapons']*40//100
            full=(int(ident)*29+serial*53)%100<full_percent
            size_options=[choice for choice in options if (choice[2].get('size','full')=='full')==full]
            options=size_options or options
        else:
            options=[choice for choice in options if choice[2].get('size','full')=='full'] or options
        _,key,p,items=min(options,key=lambda choice:(choice[0],choice[1]))
        if seconds is None:
            next_state=ammo.issue(next_state,ident,serial,items,territory,config)
        else:
            next_state=ammo.purchase_issue(next_state,ident,serial,items,territory,config,seconds)
        grants[ident]=dict(nonce=nonce,profile=key)
    return next_state,grants


def wire(grants):
    if not grants:
        return 'none'
    return '|'.join(':'.join((ident,row['nonce'],row['profile']))
                    for ident,row in sorted(grants.items(),key=lambda item:int(item[0])))

