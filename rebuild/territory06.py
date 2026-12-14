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
OPENING_POLICY=3
LEGACY_OUTPOST=b'outpost={"BTR-80","Infantry AK","Infantry AK"},'
OUTPOST_PROFILE=b'outpost={"BTR-80","Infantry AK","Infantry AK","BTR-80","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","Infantry AK","ZSU-23-4 Shilka","Ural-375"},'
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
    if raw.count(LEGACY_OUTPOST)+raw.count(OUTPOST_PROFILE)!=1:
        raise ValueError('Opening outpost profile anchor changed')
    return raw.replace(LEGACY_OUTPOST,OUTPOST_PROFILE)

def migrate_opening(data):
    if data.get('version')!=5 or data.get('opening_policy')==OPENING_POLICY:
        return data
    previous=data.get('opening_policy',1)
    if type(previous) is not int or previous not in (1,2):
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
        if s['owner']!='red' or s['kind']!='outpost':
            continue
        key=str(s['id'])
        if owners.get(key)=='blue' or all(f'{key}:{i}' in losses for i in range(1,4)):
            losses.update(f'{key}:{i}' for i in range(1,GARRISON_COUNTS['outpost']+1))
    world['garrisonLosses']=sorted(losses)
    return dict(data,territory=owners,world=world,opening_policy=OPENING_POLICY)

def opening():
    return {str(s['id']):s['owner'] for s in SITES}

def validate(state):
    start=opening()
    if not isinstance(state,dict) or set(state)!=set(start) or any(
        owner not in (start[key],'blue') for key,owner in state.items()):
        raise ValueError('Invalid territory ownership transition')
    return state

def initial(data):
    return validate(data['territory']).copy() if 'territory' in data else opening()

def owned_kinds(state):
    validate(state)
    return tuple(s['kind'] for s in SITES if state[str(s['id'])]=='blue')

# Stable game-only garrison slot counts; match foundation.lua profiles.
GARRISON_COUNTS={'airbase':5,'outpost':12,'oil':3,'factory':4,'sam':4}
GARRISON_SLOTS={f"{s['id']}:{i}" for s in SITES if s['owner']=='red' for i in range(1,GARRISON_COUNTS[s['kind']]+1)}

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
    return '|'.join(captured_ids(state)) or 'none'

def from_capture_wire(raw,losses):
    ids=[] if raw=='none' else raw.split('|')
    start=opening()
    if ids!=sorted(set(ids)) or any(k not in start or start[k]=='blue' for k in ids):
        raise ValueError('Invalid capture ledger')
    for k in ids:
        start[k]='blue'
    validate_capture_losses(start,losses)
    return start

def validate_capture_losses(state,losses):
    lost=set(validate_losses(losses))
    captured=set(captured_ids(state))
    if any(slot.split(':')[0] in captured and slot not in lost for slot in GARRISON_SLOTS):
        raise ValueError('Captured Red site retains defenders')
    return state
