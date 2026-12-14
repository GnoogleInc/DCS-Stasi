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

def opening():
    return {str(s['id']):s['owner'] for s in SITES}

def validate(state):
    if not isinstance(state,dict) or state!=opening():
        raise ValueError('Territory differs from the supported opening layout')
    return state

def initial(data):
    return validate(data['territory']).copy() if 'territory' in data else opening()

def owned_kinds(state):
    validate(state)
    return tuple(s['kind'] for s in SITES if state[str(s['id'])]=='blue')

# Stable game-only garrison slot counts; match foundation.lua profiles.
GARRISON_COUNTS={'airbase':5,'outpost':3,'oil':3,'factory':4,'sam':4}
GARRISON_SLOTS={f"{s['id']}:{i}" for s in SITES if s['owner']=='red' for i in range(1,GARRISON_COUNTS[s['kind']]+1)}

def validate_losses(losses):
    if not isinstance(losses,list) or any(not isinstance(x,str) or x not in GARRISON_SLOTS for x in losses) or losses!=sorted(set(losses)):
        raise ValueError('Invalid garrison loss ledger')
    return losses

def loss_wire(data):
    return '|'.join(validate_losses(data.get('world',{}).get('garrisonLosses',[]))) or 'none'
