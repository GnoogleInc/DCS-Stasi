"""Game-only persistent ground construction records and generated native runtime."""
import hashlib
import json
import re
from pathlib import Path
import territory06

ROOT=Path(__file__).resolve().parents[1]
RULES=json.loads((ROOT/'src/Commander/GroundCatalogue.json').read_text(encoding='utf8'))
RECIPES={}
PACKAGES={}
BUILD={}
for r in RULES['recipes']:
    if r.get('faction','blue') not in ('blue','both'):
        continue
    if 'native' in r:
        RECIPES[r['id']]=dict(r,member=1,size=1,parent=r['id'])
        PACKAGES[r['id']]=[r['id']]
        BUILD[r['id']]=r['id']
    elif 'components' in r:
        ids=[]
        for i,native in enumerate(r['components'],1):
            key=r['id']+'__'+str(i)
            RECIPES[key]=dict(native=native,points=r['points'] if i==1 else 0,
                              member=i,size=len(r['components']),parent=r['id'])
            ids.append(key)
        PACKAGES[r['id']]=ids
        BUILD[r['id']]=r['id']
        # New logistics-equipped builds use versioned identities. Legacy
        # component count and cost shares must remain exactly unchanged.
        if r.get('ammo_trucks'):
            parent=r['id']+'_supply'
            models=r['components']+[RULES['resupply']['blue_model']]*r['ammo_trucks']
            keys=[]
            for i,native in enumerate(models,1):
                key=parent+'__'+str(i)
                RECIPES[key]=dict(native=native,points=r['points'] if i==1 else 0,
                                  member=i,size=len(models),parent=parent,ammo_supplier=i>len(r['components']))
                keys.append(key)
            PACKAGES[parent]=keys
            BUILD[r['id']]=parent
RECIPES['farp_field']=dict(RECIPES['farp'],id='farp_field',parent='farp_field',points=0)
PACKAGES['farp_field']=['farp_field']
HQ=str(next(s['id'] for s in territory06.SITES if s['name']=='RAYAK'))
LIMIT=RULES['deployment']['max_records']
FIELDS=('id','site','recipe','alive','x','z','heading','health')


def component_share(recipe):
    entry=RECIPES[recipe]
    parent=RECIPES[PACKAGES[entry['parent']][0]]
    share,rem=divmod(parent['points'],entry['size'])
    return share+(entry['member']<=rem)


def recovery_value(recipe,health):
    return component_share(recipe)*health//20000


def repair_value(recipe,health):
    return (component_share(recipe)*(10000-health)+19999)//20000


def recovered(records):
    return sum(r.get('salvage',0) for r in records)


def validate(records,territory):
    if not isinstance(records,list) or len(records)>LIMIT:
        raise ValueError('Invalid ground record count')
    for i,r in enumerate(records,1):
        if not isinstance(r,dict) or set(r)-{'salvage','repair_spent'}!=set(FIELDS) or type(r['id']) is not int or r['id']!=i:
            raise ValueError('Invalid ground identity')
        if r['site']!=HQ or territory.get(r['site'])!='blue' or not isinstance(r['recipe'],str) or r['recipe'] not in RECIPES:
            raise ValueError('Invalid construction origin or recipe')
        if type(r['alive']) is not bool or any(type(r[k]) is not int for k in ('x','z','heading','health')):
            raise ValueError('Invalid ground state')
        if not (-1000000<=r['x']<=1000000 and -1000000<=r['z']<=1000000 and
                0<=r['heading']<=6283 and 0<=r['health']<=10000 and r['alive']==(r['health']>0)):
            raise ValueError('Invalid ground position or condition')
        if RECIPES[r['recipe']].get('static_farp') and ('salvage' in r or 'repair_spent' in r):
            raise ValueError('FARP servicing not enabled')
        if 'salvage' in r and (type(r['salvage']) is not int or r['alive'] or not 0<r['salvage']<=recovery_value(r['recipe'],10000)):
            raise ValueError('Invalid ground recovery credit')
        if 'repair_spent' in r and (type(r['repair_spent']) is not int or not 0<r['repair_spent']<=1000000000):
            raise ValueError('Invalid repair expenditure')
    i=0
    while i<len(records):
        entry=RECIPES[records[i]['recipe']]
        package=PACKAGES[entry['parent']]
        if [r['recipe'] for r in records[i:i+len(package)]]!=package:
            raise ValueError('Incomplete or reordered construction package')
        i+=len(package)
    return [dict(r) for r in records]


def advance(previous,records,territory):
    records=validate(records,territory)
    if len(records)<len(previous):
        raise ValueError('Ground records disappeared')
    for old,new in zip(previous,records):
        if any(old[k]!=new[k] for k in ('id','site','recipe')) or (not old['alive'] and new['alive']):
            raise ValueError('Ground identity, losses or damage changed illegally')
        if RECIPES[old['recipe']].get('static_farp') and any(old[k]!=new[k] for k in ('x','z','heading')):
            raise ValueError('FARP position cannot change')
        paid=new.get('repair_spent',0)-old.get('repair_spent',0)
        if paid<0 or (not old['alive'] and paid) or (new['health']>old['health'] and paid<repair_value(old['recipe'],10000-(new['health']-old['health']))):
            raise ValueError('Unpaid or invalid repair')
        before,after=old.get('salvage',0),new.get('salvage',0)
        if (not old['alive'] and before!=after) or (old['alive'] and after>recovery_value(old['recipe'],10000 if paid else old['health'])):
            raise ValueError('Invalid or duplicate equipment recovery')
    return records


def spent(records):
    return sum(RECIPES[r['recipe']]['points']+r.get('repair_spent',0) for r in records)


def wire(records):
    return '|'.join(':'.join(str(int(r[k])) if k=='alive' else str(r[k]) for k in FIELDS)
                    +(':'+str(r.get('salvage',0))+':'+str(r['repair_spent']) if 'repair_spent' in r else ':'+str(r['salvage']) if 'salvage' in r else '') for r in records) or 'none'


def parse(raw,territory):
    if raw=='none':
        return []
    rows=raw.split('|')
    if len(rows)>LIMIT:
        raise ValueError('Too many ground records')
    records=[]
    for row in rows:
        fields=row.split(':')
        if len(fields) not in (len(FIELDS),len(FIELDS)+1,len(FIELDS)+2) or fields[3] not in ('0','1'):
            raise ValueError('Invalid ground wire')
        r=dict(zip(FIELDS,fields))
        for key in ('id','x','z','heading','health'):
            r[key]=int(r[key])
        r['alive']=r['alive']=='1'
        if len(fields)>len(FIELDS) and int(fields[8]):
            r['salvage']=int(fields[8])
        if len(fields)==len(FIELDS)+2:
            r['repair_spent']=int(fields[9])
        records.append(r)
    records=validate(records,territory)
    if wire(records)!=raw:
        raise ValueError('Noncanonical ground snapshot')
    return records


def runtime():
    recipes='{'+','.join('['+json.dumps(k)+']={native='+json.dumps(r['native'])+
                        ',points='+str(r['points'])+',member='+str(r['member'])+
                        ',size='+str(r['size'])+',parent='+json.dumps(r['parent'])+
                        ',sharedAmmo='+str(bool(r.get('shared_ammo'))).lower()+
                        ',staticFarp='+str(bool(r.get('static_farp'))).lower()+'}'
                        for k,r in sorted(RECIPES.items()))+'}'
    packages='{'+','.join('['+json.dumps(k)+']={'+','.join(json.dumps(x) for x in ids)+'}'
                         for k,ids in sorted(PACKAGES.items()))+'}'
    build='{'+','.join('['+json.dumps(k)+']='+json.dumps(v) for k,v in sorted(BUILD.items()))+'}'
    carriers='{'+','.join('['+json.dumps(k)+']={'+','.join(map(str,v))+'}' for k,v in RULES['transport']['load_options'].items())+'}'
    amounts='{'+','.join('['+str(n)+']=true' for n in RULES['transport']['amounts'])+'}'
    return ((ROOT/'rebuild/lua/ground_construction.lua').read_text(encoding='ascii')
            .replace('__RECIPES__',recipes).replace('__PACKAGES__',packages).replace('__BUILD__',build).replace('__HQ__',HQ)
            .replace('__LIMIT__',str(LIMIT)).replace('__RADIUS__',str(RULES['deployment']['radius_m']))) + '\n' + (ROOT/'rebuild/lua/supply_transport.lua').read_text(encoding='ascii').replace('__CARRIERS__',carriers).replace('__AMOUNTS__',amounts)


def fingerprint():
    return hashlib.sha256(runtime().encode('ascii')).hexdigest()


def patch_runtime(raw):
    text=raw.decode('utf8')
    patches=(
        ('function StasiDebug.restore(packet)',runtime()+'\nfunction StasiDebug.restore(packet)'),
        ('    local supplies,secondary=depot.parseSnapshot(inventory,restoredCaptures)',
         '    local ammo,credit,groundWire=inventory:match("^([^/]+)/(%d+)/([^/]+)$")\n'
         '    local transportWire\n'
         '    if groundWire then groundWire,transportWire=transport.split(groundWire) end\n'
         '    local restoredGround=ground.parse(groundWire,tonumber(credit))\n'
         '    if not restoredGround then return "invalid" end\n'
         '    local restoredTransport=transport.parse(transportWire,restoredGround,tonumber(credit))\n'
         '    if not restoredTransport then return "invalid" end\n'
         '    local supplies,secondary=depot.parseSnapshot(ammo,restoredCaptures)'),
        ('    depot.secondary=secondary','    depot.secondary=secondary\n    ground.records=restoredGround;ground.credit=tonumber(credit)\n    transport.records=restoredTransport'),
        ('..depot.snapshot()','..depot.snapshot()..";"..ground.snapshot().."~"..transport.snapshot()'),
        ('        -- Preserve the normal bridge heartbeat while tests are active.',
         '        if ground.poll(b,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n'
         '        transport.poll(b,now)\n'
         '        ground.publishMap(now)\n'
         '        -- Preserve the normal bridge heartbeat while tests are active.'),
    )
    for before,after in patches:
        if text.count(before)!=1:
            raise ValueError('Ground runtime anchor changed')
        text=text.replace(before,after)
    return text.encode('utf8')
