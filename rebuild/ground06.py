"""Game-only persistent ground construction records and generated native runtime."""
import hashlib
import json
import re
from pathlib import Path
import territory06

ROOT=Path(__file__).resolve().parents[1]
RULES=json.loads((ROOT/'src/Commander/GroundCatalogue.json').read_text(encoding='utf8'))
RECIPES={r['id']:r for r in RULES['recipes'] if 'native' in r and r.get('faction','blue') in ('blue','both')}
HQ=str(next(s['id'] for s in territory06.SITES if s['name']=='RAYAK'))
LIMIT=RULES['deployment']['max_records']
FIELDS=('id','site','recipe','alive','x','z','heading','health')


def validate(records,territory):
    if not isinstance(records,list) or len(records)>LIMIT:
        raise ValueError('Invalid ground record count')
    for i,r in enumerate(records,1):
        if not isinstance(r,dict) or set(r)!=set(FIELDS) or type(r['id']) is not int or r['id']!=i:
            raise ValueError('Invalid ground identity')
        if r['site']!=HQ or territory.get(r['site'])!='blue' or not isinstance(r['recipe'],str) or r['recipe'] not in RECIPES:
            raise ValueError('Invalid construction origin or recipe')
        if type(r['alive']) is not bool or any(type(r[k]) is not int for k in ('x','z','heading','health')):
            raise ValueError('Invalid ground state')
        if not (-1000000<=r['x']<=1000000 and -1000000<=r['z']<=1000000 and
                0<=r['heading']<=6283 and 0<=r['health']<=10000 and r['alive']==(r['health']>0)):
            raise ValueError('Invalid ground position or condition')
    return [dict(r) for r in records]


def advance(previous,records,territory):
    records=validate(records,territory)
    if len(records)<len(previous):
        raise ValueError('Ground records disappeared')
    for old,new in zip(previous,records):
        if any(old[k]!=new[k] for k in ('id','site','recipe')) or (not old['alive'] and new['alive']) or new['health']>old['health']:
            raise ValueError('Ground identity, losses or damage changed illegally')
    return records


def spent(records):
    return sum(RECIPES[r['recipe']]['points'] for r in records)


def wire(records):
    return '|'.join(':'.join(str(int(r[k])) if k=='alive' else str(r[k]) for k in FIELDS)
                    for r in records) or 'none'


def parse(raw,territory):
    if raw=='none':
        return []
    rows=raw.split('|')
    if len(rows)>LIMIT:
        raise ValueError('Too many ground records')
    records=[]
    for row in rows:
        fields=row.split(':')
        if len(fields)!=len(FIELDS) or fields[3] not in ('0','1'):
            raise ValueError('Invalid ground wire')
        r=dict(zip(FIELDS,fields))
        for key in ('id','x','z','heading','health'):
            r[key]=int(r[key])
        r['alive']=r['alive']=='1'
        records.append(r)
    records=validate(records,territory)
    if wire(records)!=raw:
        raise ValueError('Noncanonical ground snapshot')
    return records


def runtime():
    recipes='{'+','.join('['+json.dumps(k)+']={native='+json.dumps(r['native'])+',points='+str(r['points'])+'}'
                        for k,r in sorted(RECIPES.items()))+'}'
    return ((ROOT/'rebuild/lua/ground_construction.lua').read_text(encoding='ascii')
            .replace('__RECIPES__',recipes).replace('__HQ__',HQ)
            .replace('__LIMIT__',str(LIMIT)).replace('__RADIUS__',str(RULES['deployment']['radius_m'])))


def fingerprint():
    return hashlib.sha256(runtime().encode('ascii')).hexdigest()


def patch_runtime(raw):
    text=raw.decode('utf8')
    patches=(
        ('function StasiDebug.restore(packet)',runtime()+'\nfunction StasiDebug.restore(packet)'),
        ('    local supplies,secondary=depot.parseSnapshot(inventory,restoredCaptures)',
         '    local ammo,credit,groundWire=inventory:match("^([^/]+)/(%d+)/([^/]+)$")\n'
         '    local restoredGround=ground.parse(groundWire,tonumber(credit))\n'
         '    if not restoredGround then return "invalid" end\n'
         '    local supplies,secondary=depot.parseSnapshot(ammo,restoredCaptures)'),
        ('    depot.secondary=secondary','    depot.secondary=secondary\n    ground.records=restoredGround;ground.credit=tonumber(credit)'),
        ('..depot.snapshot()','..depot.snapshot()..";"..ground.snapshot()'),
        ('        -- Preserve the normal bridge heartbeat while tests are active.',
         '        if ground.poll(b,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n'
         '        -- Preserve the normal bridge heartbeat while tests are active.'),
    )
    for before,after in patches:
        if text.count(before)!=1:
            raise ValueError('Ground runtime anchor changed')
        text=text.replace(before,after)
    return text.encode('utf8')
