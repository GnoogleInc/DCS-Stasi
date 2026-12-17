"""Fixed site geometry and opening ownership imported from Crossfire.
No ownership transitions in the catalogue release.
"""
import json
import math
from pathlib import Path

CATALOGUE=json.loads((Path(__file__).resolve().parent/'sites06.json').read_text(encoding='utf8'))
KINDS=('airbase','outpost','sam','oil','factory')
OWNERS=('blue','red','neutral')

def validate_catalogue(c):
    if c['version']!=1 or c['theatre']!='Syria' or len(c['sites'])!=201:
        raise ValueError('Invalid Syria site catalogue')
    ids=set()
    names=set()
    airbases=set()
    for s in c['sites']:
        if type(s['id']) is not int or s['id'] in ids or s['name'] in names:
            raise ValueError('Duplicate or invalid site')
        ids.add(s['id']);names.add(s['name'])
        if s['kind'] not in KINDS or s['owner'] not in OWNERS or s['shape'] not in (0,2):
            raise ValueError('Invalid site type')
        if any(type(n) not in (int,float) or not math.isfinite(n) for n in (s['x'],s['z'],s['radius'])) or s['radius']<=0:
            raise ValueError('Invalid site geometry')
        if len(s['vertices'])!=(4 if s['shape']==2 else 0) or any(len(p)!=2 or any(type(n) not in (int,float) or not math.isfinite(n) for n in p) for p in s['vertices']):
            raise ValueError('Invalid zone vertices')
        if s['kind']=='airbase':
            if not s['airbase'] or s['airbase'] in airbases:
                raise ValueError('Invalid airbase mapping')
            airbases.add(s['airbase'])
        elif s['airbase'] is not None:
            raise ValueError('Unexpected airbase mapping')
        if s['owner']=='blue' and s['name']!='RAYAK':
            raise ValueError('Unexpected opening Blue site')
        if s['kind']=='airbase' and s['owner']!=('blue' if s['name']=='RAYAK' else 'red'):
            raise ValueError('Invalid opening airbase ownership')
    if len(airbases)!=44 or sum(s['name']=='RAYAK' and s['kind']=='airbase' and s['owner']=='blue' for s in c['sites'])!=1:
        raise ValueError('Missing HQ or airbases')
    return c

validate_catalogue(CATALOGUE)
SITES=tuple(CATALOGUE['sites'])

# Versioned opening change: previously neutral sites within 50 km of Rayak.
OPENING_POLICY=4
PREVIOUS_PROFILES={
    "airbase": ["BTR-80","BTR-80","Infantry AK","Infantry AK","ZSU-23-4 Shilka"],
    "outpost": ["BTR-80","Infantry AK","Infantry AK","BTR-80","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","ZSU-23-4 Shilka","Ural-375"],
    "oil": ["Ural-375","Infantry AK","Infantry AK"],
    "factory": ["BTR-80","Ural-375","Infantry AK","Infantry AK"],
    "sam": ["Strela-10M3","ZSU-23-4 Shilka","Infantry AK","Infantry AK"],
}
GARRISON_PROFILES={
    "airbase": ["BMP-2","BMP-2","Infantry AK","Infantry AK","ZSU-23-4 Shilka","BMP-2","BMP-2","BMP-2","BMP-2","ZSU-23-4 Shilka","Tor 9A331","Tor 9A331","Ural-375","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "outpost": ["BMP-2","Infantry AK","Infantry AK","BMP-2","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","ZSU-23-4 Shilka","Ural-375","Tor 9A331","Infantry AK"],
    "oil": ["Ural-375","Infantry AK","Infantry AK","BMP-2","BMP-2","ZSU-23-4 Shilka","Tor 9A331","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "factory": ["BMP-2","Ural-375","Infantry AK","Infantry AK","BMP-2","BMP-2","BMP-2","ZSU-23-4 Shilka","Tor 9A331","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "sam": ["Tor 9A331","ZSU-23-4 Shilka","Infantry AK","Infantry AK","Tor 9A331","ZSU-23-4 Shilka","BMP-2","BMP-2","Ural-375","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
}
PROMOTED=frozenset(["1968","1969","1972","741","746","747","870","871"])

def patch_runtime(raw):
    # The immutable release MIZ predates this opening policy. Update only
    # the exact catalogue owner fields, before any native garrison initialisation.
    import re
    for key in sorted(PROMOTED):
        pattern=rb'(\{id='+key.encode('ascii')+rb',name="[^"\r\n]+",kind="[^"\r\n]+",owner=")(?:neutral|red)(")'
        raw,n=re.subn(pattern,rb'\g<1>red\g<2>',raw)
        if n!=1:
            raise ValueError('Opening territory anchor changed: '+key)
    for kind,units in GARRISON_PROFILES.items():
        def profile(values):
            return (kind+'={'+','.join(json.dumps(v) for v in values)+'}').encode('ascii')
        variants={profile(PREVIOUS_PROFILES[kind]),profile(units)}
        if kind=='outpost':
            variants.add(profile(PREVIOUS_PROFILES[kind][:3]))
        found=[v for v in variants if raw.count(v)==1]
        if len(found)!=1:
            raise ValueError('Opening garrison profile anchor changed: '+kind)
        raw=raw.replace(found[0],profile(units))
    return raw

def migrate_opening(data):
    if data.get('version')!=5 or data.get('opening_policy')==OPENING_POLICY:
        return data
    previous=data.get('opening_policy',1)
    if type(previous) is not int or previous not in (1,2,3):
        return data
    # Old campaigns may already own an originally neutral location. Preserve
    # that capture; mark newly introduced defender slots as grandfathered
    # absent, without creating new enemy observations or retroactive income.
    owners=data['territory'].copy()
    world=data['world'].copy()
    losses=set(world.get('garrisonLosses',[]))
    if previous==1:
        for key in PROMOTED:
            if owners.get(key)=='neutral':
                owners[key]='red'
            elif owners.get(key)=='blue':
                losses.update(slot for slot in GARRISON_SLOTS if slot.startswith(key+':'))
    # Append-only slot numbering: existing casualties retain their identities.
    # Grandfather captured and fully cleared old outposts, never resurrect them.
    for s in SITES:
        if s['owner']!='red':
            continue
        key=str(s['id'])
        kind=s['kind']
        previous_count=3 if kind=='outpost' and previous<3 else len(PREVIOUS_PROFILES[kind])
        if owners.get(key)=='blue' or all(f'{key}:{i}' in losses for i in range(1,previous_count+1)):
            losses.update(f'{key}:{i}' for i in range(1,GARRISON_COUNTS[kind]+1))
    world['garrisonLosses']=sorted(losses)
    return dict(data,territory=owners,world=world,opening_policy=OPENING_POLICY)

def opening():
    return {str(s['id']):s['owner'] for s in SITES}

def validate(state):
    start=opening()
    if not isinstance(state,dict) or set(state)!=set(start) or any(
        owner not in (('blue',) if start[key]=='blue' else OWNERS) for key,owner in state.items()):
        raise ValueError('Invalid territory ownership transition')
    return state

def initial(data):
    return validate(data['territory']).copy() if 'territory' in data else opening()

def owned_kinds(state):
    validate(state)
    return tuple(s['kind'] for s in SITES if state[str(s['id'])]=='blue')

# Stable game-only garrison slot counts; match foundation.lua profiles.
GARRISON_COUNTS={kind:len(units) for kind,units in GARRISON_PROFILES.items()}
EXPANSION_SLOTS=4
NEUTRAL_FIELDS={str(s['id']) for s in SITES if s['owner']=='neutral' and s['kind']!='airbase'}
GARRISON_SLOTS={f"{s['id']}:{i}" for s in SITES if s['owner']=='red' for i in range(1,GARRISON_COUNTS[s['kind']]+1)}
GARRISON_SLOTS.update(f'{k}:{i}' for k in NEUTRAL_FIELDS for i in range(1,EXPANSION_SLOTS+1))

def validate_losses(losses):
    red={str(s['id']) for s in SITES if s['owner']=='red'}
    def valid(token):
        if not isinstance(token,str):
            return False
        if token in GARRISON_SLOTS:
            return True
        key,sep,index=token.partition(':')
        return key in red and sep==':' and index.isascii() and index.isdecimal() and 1<=int(index)<=256 and str(int(index))==index
    if not isinstance(losses,list) or any(not valid(x) for x in losses) or losses!=sorted(set(losses)):
        raise ValueError('Invalid garrison loss ledger')
    return losses

def loss_wire(data):
    return '|'.join(validate_losses(data.get('world',{}).get('garrisonLosses',[]))) or 'none'

def captured_ids(state):
    validate(state)
    start=opening()
    return sorted(k for k,v in state.items() if v=='blue' and start[k]!='blue')

def capture_wire(state, counterattacks=None):
    validate(state)
    start=opening()
    parts=captured_ids(state)
    # Legacy r: marks a streamed paid garrison; d: is Red control by
    # mobile units without an extra garrison entitlement.
    paid={r['site'] for r in (counterattacks or {}).values()
          if r.get('kind')=='expand' and r['status']=='spent'
          and r.get('outcome') in (None,'won')}
    for k,owner in state.items():
        if owner==start[k] or owner=='blue':
            continue
        if owner=='neutral':
            parts.append('n:'+k)
        elif owner=='red':
            parts.append(('r:' if counterattacks is None or k in paid else 'd:')+k)
    return '|'.join(sorted(parts)) or 'none'

def from_capture_wire(raw,losses):
    ids=[] if raw=='none' else raw.split('|')
    start=opening()
    if ids!=sorted(set(ids)):
        raise ValueError('Invalid capture ledger')
    seen=set()
    for token in ids:
        prefix,k=token.split(':',1) if ':' in token else ('b',token)
        if prefix not in ('b','r','d','n') or k in seen or k not in start or start[k]=='blue' or (prefix in ('r','d') and k not in NEUTRAL_FIELDS) or (prefix=='n' and start[k]!='red'):
            raise ValueError('Invalid capture ledger')
        seen.add(k)
        start[k]={'b':'blue','r':'red','d':'red','n':'neutral'}[prefix]
    validate_capture_losses(start,losses)
    return start

def validate_capture_losses(state,losses):
    # Ownership is determined by the native ground-unit census, not by
    # whether every historical garrison slot has been destroyed.
    validate_losses(losses)
    return validate(state)

