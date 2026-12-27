"""Fixed site geometry and opening ownership imported from Crossfire.
No ownership transitions in the catalogue release.
"""
import json
import ctypes
import release
import native_campaign as native
import math
import hashlib
import enemy_air_defence
from pathlib import Path

CATALOGUE=json.loads((Path(__file__).resolve().parent/('caucasus.json' if release.CAUCASUS else 'sites06.json')).read_text(encoding='utf8'))
KINDS=('airbase','outpost','sam','oil','factory')
OWNERS=('blue','red','neutral')

def validate_catalogue(c):
    if c['version']!=1 or c['theatre']!=release.THEATRE or len(c['sites'])!=(69 if release.CAUCASUS else 201):
        raise ValueError('Invalid campaign site catalogue')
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
        if s['owner']=='blue' and s['name']!=release.HQ.upper():
            raise ValueError('Unexpected opening Blue site')
        if s['kind']=='airbase' and s['owner']!=('blue' if s['name']==release.HQ.upper() else 'red'):
            raise ValueError('Invalid opening airbase ownership')
    if len(airbases)!=(21 if release.CAUCASUS else 44) or sum(s['name']==release.HQ.upper() and s['kind']=='airbase' and s['owner']=='blue' for s in c['sites'])!=1:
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
# Stable slots: older models at opening, modern equivalents become eligible
# per coherent package as campaign playtime increases. Support/infantry slots
# do not change technology. No additional slots arise from modernization.
GROUND_PROFILES={
    "airbase": ["T-72B"]*3+["BMP-3"]*4+["BMP-2"]*3+["Infantry AK"]*12+["Ural-375"]*3,
    "outpost": ["BMP-2"]*2+["Infantry AK"]*8+["Ural-375"],
    "oil": ["BMP-2"]*2+["Infantry AK"]*8+["Ural-375"]*2,
    "factory": ["BMP-2"]*3+["Infantry AK"]*10+["Ural-375"]*2,
    "sam": ["BMP-3"]*2+["BMP-2"]*2+["Infantry AK"]*8+["Ural-375"]*3,
}
OLDER_GROUND={"T-72B":"T-55","BMP-3":"BMP-1","BMP-2":"BTR-80"}
MODERNIZATION_SECONDS_PER_PERCENT=360

SMALL_SITE_ROLES={
    "Light": ("aaa",),
    "Moderate": ("short","aaa"),
    "Heavy": ("short","short","aaa"),
    "Fortified": ("short","short","aaa","aaa"),
}

def difficulty(site):
    if site['kind'] not in ('outpost','oil','factory'):
        return 'Major' if site['kind']=='airbase' else 'Dedicated'
    roll=int.from_bytes(hashlib.sha256(f"game-difficulty:{site['id']}".encode()).digest()[:4],"big")%100
    return 'Light' if roll<20 else 'Moderate' if roll<60 else 'Heavy' if roll<90 else 'Fortified'

def packages(kind,site=None):
    roles=SMALL_SITE_ROLES.get(difficulty(site)) if site is not None else None
    return list(enemy_air_defence.defence_packages(kind,roles))+[
        ((OLDER_GROUND.get(model,model),),(model,)) for model in GROUND_PROFILES[kind]]

GARRISON_PROFILES={
    kind:[model for old,_ in packages(kind) for model in old]
    for kind in GROUND_PROFILES
}

def modernization_percent(seconds):
    return 100

def modernization_plan(site):
    # Same threshold for every native component of a game defence package.
    rows=[]
    for i,(old,new) in enumerate(packages(site['kind'],site)):
        threshold=1+int.from_bytes(hashlib.sha256(f"{site['id']}:{i}".encode()).digest()[:4],"big")%100
        rows.extend((new_model,threshold if old_model!=new_model else 0)
                    for old_model,new_model in zip(old,new))
    return rows

def opening_roster(site):
    return [model for _,modern in packages(site['kind'],site) for model in modern]

def garrison_roster(site,seconds):
    percent=modernization_percent(seconds)
    base=opening_roster(site)
    plan=modernization_plan(site)
    return [modern if threshold and threshold<=percent else old
            for old,(modern,threshold) in zip(base,plan)]

def radar_models():
    ad=enemy_air_defence
    result=set(ad.EARLY_WARNING_RADARS.values())
    for role,(old,new) in ad.PAIRINGS.items():
        for system in (old,new):
            for component,models in ad.native_unit_types(system).items():
                if 'radar' in component or component in ('search_radar','tracking_radar') or role in ('short','aaa'):
                    result.update(models)
            if system=='buk_m1':
                result.update(ad.native_unit_types(system)['launchers'])
    return sorted(result)

def streaming_classes():
    """Game streaming tiers, not weapon performance specifications."""
    ad=enemy_air_defence
    classes={model:0 for model in ad.EARLY_WARNING_RADARS.values()}
    for role,tier in (('long',1),('medium',2),('short',3),('aaa',3)):
        for system in ad.PAIRINGS[role]:
            for component,models in ad.native_unit_types(system).items():
                for model in models:
                    classes[model]=0 if component in ('search_radar','search_radar_alternate','radar') else tier
    return classes

def modernization_wire():
    # Generated once into the native runtime: the host and Lua share exact
    # thresholds/model IDs, avoiding cross-language hash divergence.
    parts=[]
    openings=[]
    for site in SITES:
        if site['owner']!='red':
            continue
        rows=','.join("{"+json.dumps(model)+","+str(threshold)+"}" for model,threshold in modernization_plan(site))
        parts.append(f"[{site['id']}]={{"+rows+"}")
        models=','.join(json.dumps(model) for model in opening_roster(site))
        openings.append(f"[{site['id']}]={{"+models+"}")
    return ("garrison.modernizationSeconds="+str(MODERNIZATION_SECONDS_PER_PERCENT)+"\n"+
            "garrison.modernization={"+",".join(parts)+"}\n"+
            "garrison.siteOpening={"+",".join(openings)+"}\n"+
            "garrison.radarModels={"+",".join("["+json.dumps(model)+"]=true" for model in radar_models())+"}\n"+
            "garrison.streamingClasses={"+",".join("["+json.dumps(model)+"]="+str(tier) for model,tier in sorted(streaming_classes().items()))+"}\n"+
            "for id,models in pairs(garrison.siteOpening) do local r=garrison.sites[id]; if r then r.units=models end end\n").encode('ascii')

PROMOTED=frozenset() if release.CAUCASUS else frozenset(["1968","1969","1972","741","746","747","870","871"])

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
    anchor=b'function garrison.parse(raw)'
    if raw.count(anchor)!=1:
        raise ValueError('Garrison modernization runtime anchor changed')
    return raw.replace(anchor,modernization_wire()+anchor)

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
            losses.update(f'{key}:{i}' for i in range(1,len(opening_roster(s))+1))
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
GARRISON_SLOTS={f"{s['id']}:{i}" for s in SITES if s['owner']=='red' for i in range(1,len(opening_roster(s))+1)}
GARRISON_SLOTS.update(f'{k}:{i}' for k in NEUTRAL_FIELDS for i in range(1,EXPANSION_SLOTS+1))

_keys=sorted((str(s['id']) for s in SITES),key=int)
_ids=(ctypes.c_int*len(_keys))(*map(int,_keys))
_start=opening()
_owners=bytes(OWNERS.index(_start[k]) for k in _keys)
_limits=(ctypes.c_int*len(_keys))(*(256 if _start[k]=='red' else EXPANSION_SLOTS if k in NEUTRAL_FIELDS else 0 for k in _keys))

def validate_losses(losses):
    if native.lib:
        if not isinstance(losses,list) or any(not isinstance(x,str) or not x or '|' in x for x in losses):
            raise ValueError('Invalid garrison loss ledger')
        wire='|'.join(losses).encode('ascii')
        if not native.lib.garrison_losses(_ids,_limits,len(_keys),wire,len(wire)):
            raise ValueError('Invalid garrison loss ledger')
        return losses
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
    # Legacy r: marks a streamed paid garrison; d: is Red control by
    # mobile units without an extra garrison entitlement.
    paid={r['site'] for r in (counterattacks or {}).values()
          if r.get('kind')=='expand' and r['status']=='spent'
          and r.get('outcome') in (None,'won')}
    if native.lib:
        current=bytes(OWNERS.index(state[k]) for k in _keys)
        funded=bytes(counterattacks is None or k in paid for k in _keys)
        out=ctypes.create_string_buffer(13*len(_keys))
        size=native.lib.restore_territory(_ids,_owners,current,funded,len(_keys),out,len(out))
        if size<0:
            raise ValueError('Invalid capture ledger')
        return out.raw[:size].decode('ascii')
    parts=captured_ids(state)
    for k,owner in state.items():
        if owner==start[k] or owner=='blue':
            continue
        if owner=='neutral':
            parts.append('n:'+k)
        elif owner=='red':
            parts.append(('r:' if counterattacks is None or k in paid else 'd:')+k)
    return '|'.join(sorted(parts)) or 'none'

def from_capture_wire(raw,losses):
    if native.lib:
        data=raw.encode('ascii')
        result=(ctypes.c_ubyte*len(_keys))()
        if not native.lib.capture_ledger(data,len(data),_ids,_owners,len(_keys),result):
            raise ValueError('Invalid capture ledger')
        state={k:OWNERS[v] for k,v in zip(_keys,result)}
        return validate_capture_losses(state,losses)
    ids=[] if raw=='none' else raw.split('|')
    start=opening()
    if ids!=sorted(set(ids)):
        raise ValueError('Invalid capture ledger')
    seen=set()
    for token in ids:
        prefix,k=token.split(':',1) if ':' in token else ('b',token)
        if (prefix=='b' and ':' in token) or prefix not in ('b','r','d','n') or k in seen or k not in start or start[k]=='blue' or (prefix in ('r','d') and k not in NEUTRAL_FIELDS) or (prefix=='n' and start[k]!='red'):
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

