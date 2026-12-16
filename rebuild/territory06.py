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
    "airbase": ["BTR-80","BTR-80","Infantry AK","Infantry AK","ZSU-23-4 Shilka","BTR-80","BTR-80","BMP-2","BMP-2","ZSU-23-4 Shilka","Strela-10M3","Strela-10M3","Ural-375","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "outpost": ["BTR-80","Infantry AK","Infantry AK","BTR-80","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","ZSU-23-4 Shilka","Ural-375","Strela-10M3","Infantry AK"],
    "oil": ["Ural-375","Infantry AK","Infantry AK","BTR-80","BTR-80","ZSU-23-4 Shilka","Strela-10M3","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "factory": ["BTR-80","Ural-375","Infantry AK","Infantry AK","BTR-80","BTR-80","BMP-2","ZSU-23-4 Shilka","Strela-10M3","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
    "sam": ["Strela-10M3","ZSU-23-4 Shilka","Infantry AK","Infantry AK","Strela-10M3","ZSU-23-4 Shilka","BTR-80","BTR-80","Ural-375","Ural-375","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK"],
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
        owner not in ((start[key],'blue','red') if start[key]=='neutral' else (start[key],'blue')) for key,owner in state.items()):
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
    if not isinstance(losses,list) or any(not isinstance(x,str) or x not in GARRISON_SLOTS for x in losses) or losses!=sorted(set(losses)):
        raise ValueError('Invalid garrison loss ledger')
    return losses

def loss_wire(data):
    return '|'.join(validate_losses(data.get('world',{}).get('garrisonLosses',[]))) or 'none'

def captured_ids(state):
    validate(state)
    start=opening()
    return sorted(k for k,v in state.items() if v=='blue' and start[k]!='blue')

def capture_wire(state):
    return '|'.join(sorted(captured_ids(state)+['r:'+k for k in NEUTRAL_FIELDS if state[k]=='red'])) or 'none'

def from_capture_wire(raw,losses):
    ids=[] if raw=='none' else raw.split('|')
    start=opening()
    if ids!=sorted(set(ids)):
        raise ValueError('Invalid capture ledger')
    seen=set()
    for token in ids:
        red=token.startswith('r:')
        k=token[2:] if red else token
        if k in seen or k not in start or start[k]=='blue' or (red and k not in NEUTRAL_FIELDS):
            raise ValueError('Invalid capture ledger')
        seen.add(k)
        start[k]='red' if red else 'blue'
    validate_capture_losses(start,losses)
    return start


def validate_capture_losses(state,losses):
    lost=set(validate_losses(losses))
    captured=set(captured_ids(state))
    expanded={slot.split(':')[0] for slot in lost}&NEUTRAL_FIELDS
    if any(slot.split(':')[0] in captured and (slot.split(':')[0] not in NEUTRAL_FIELDS or slot.split(':')[0] in expanded) and slot not in lost for slot in GARRISON_SLOTS):
        raise ValueError('Captured Red site retains defenders')
    return state
