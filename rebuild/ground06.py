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
# Public Commander items are individual units, never automatically arranged
# packages. Components retain a proportional game supply price.
MANUAL={}
AIR_DEFENCE=set()
for entry in RULES['recipes']:
    if entry['category']=='Air defence' and entry.get('faction','blue') in ('blue','both'):
        prefix=entry['id']
        AIR_DEFENCE.update(k for k in RECIPES if k==prefix or (k.startswith(prefix+'__') and not RECIPES[k].get('ammo_supplier')) or (k.startswith(prefix+'_supply__') and not RECIPES[k].get('ammo_supplier')))

for entry in RULES['recipes']:
    if entry.get('faction','blue') not in ('blue','both'):
        continue
    key=entry['id']
    if 'native' in entry:
        MANUAL[key]=dict(id=key,label=entry['label'],native=entry['native'],points=entry['points'],category=entry['category'],fireSupport=bool(entry.get('fire_support')))
    elif entry.get('components'):
        share,rem=divmod(entry['points'],len(entry['components']))
        for i,native in enumerate(entry['components'],1):
            name=key+'_item_'+str(i)
            points=share+(i<=rem)
            RECIPES[name]=dict(native=native,points=points,member=1,size=1,parent=name)
            PACKAGES[name]=[name];BUILD[name]=name
            MANUAL[name]=dict(id=name,label=entry['label']+' / '+native,native=native,points=points,category=entry['category'],preset=key)
            if entry['category']=='Air defence': AIR_DEFENCE.add(name)
# Deduplicate repeated models (e.g. infantry squad) at the same unit price.
seen=set()
for key in list(MANUAL):
    item=MANUAL[key];identity=(item['native'],item['points'])
    if identity in seen: del MANUAL[key]
    else: seen.add(identity)

# Paid game capture charters include a small persistent infantry team.
# These records are not public manual-purchase items.
CAPTURE_COST={'ground':5000,'air':15000}
PACKAGES['capture_team']=[]
for i in range(1,5):
    key=f'capture_team__{i}'
    RECIPES[key]=dict(native=RECIPES['infantry']['native'],points=0,member=i,size=4,parent='capture_team')
    PACKAGES['capture_team'].append(key)

def validate_charters(raw, orders):
    """Only confirmed paid charters may return, once per target."""
    if raw == 'none':
        return raw
    if not isinstance(raw, str) or len(raw) > 4096 or raw.count('|') >= 4:
        raise ValueError('Invalid charter queue')
    paid = {o['id']:capture_kind(o['kind']) for o in orders
            if o['action']=='capture' and o['status']=='collected'}
    sites = set()
    for row in raw.split('|'):
        key,site,mode,age,*coords = row.split(':')
        if (mode not in ('air','ground') or paid.get(key)!=(mode,site) or site in sites
                or not re.fullmatch('[0-9]{1,5}',age) or int(age)>14400
                or not 2<=len(coords)<=26 or len(coords)%2
                or (mode=='ground' and len(coords)!=2)
                or any(not re.fullmatch('-?[0-9]{1,7}',v) or abs(int(v))>1000000 for v in coords)):
            raise ValueError('Invalid capture journey')
        sites.add(site)
    return raw


def capture_kind(kind):
    m=re.fullmatch(r'Capture(Ground|Air)-(\d+)',kind)
    if not m or m[2] not in territory06.opening():
        raise ValueError('Invalid capture charter')
    return m[1].lower(),m[2]

RECIPES['farp_field']=dict(RECIPES['farp'],id='farp_field',parent='farp_field',points=0)
PACKAGES['farp_field']=['farp_field']
# Included native service vehicles: not public purchases or refundable assets.
PACKAGES['farp_support']=[]
for i,model in enumerate(RULES['farp']['native_service']['included_support'],1):
    key='farp_support__'+str(i)
    PACKAGES['farp_support'].append(key)
    RECIPES[key]=dict(native=model['native'],points=0,member=i,size=3,parent='farp_support',farp_support=True)
    manual='farp_service_'+str(i)
    RECIPES[manual]=dict(native=model['native'],points=0,member=1,size=1,parent=manual,farp_support=True,service_role=i)
    PACKAGES[manual]=[manual];BUILD[manual]=manual
    MANUAL[manual]=dict(id=manual,label='FARP service: '+model['role'],native=model['native'],points=0,category='FARP service')
TERRITORY_SITES={str(s["id"]) for s in territory06.SITES}
HQ=str(next(s['id'] for s in territory06.SITES if s['name']=='RAYAK'))
LIMIT=RULES['deployment']['max_records']
FARP_SITE_OFFSET=5000
FARP_RADIUS=1000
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
        if not isinstance(r,dict) or set(r)-{'salvage','repair_spent','manual_group','zone','relocation'}!=set(FIELDS) or type(r['id']) is not int or r['id']!=i:
            raise ValueError('Invalid ground identity')
        if not isinstance(r['recipe'],str) or r['recipe'] not in RECIPES or not isinstance(r['site'],str):
            raise ValueError('Invalid construction origin or recipe')
        if 'manual_group' in r and (type(r['manual_group']) is not int or not 1<=r['manual_group']<=i or r['recipe'] not in MANUAL):
            raise ValueError('Invalid manual group')
        if 'zone' in r and (type(r['zone']) is not int or not 1<=r['zone']<=128 or 'manual_group' not in r or RECIPES[r['recipe']].get('static_farp')):
            raise ValueError('Invalid deployment zone identity')
        if r['site'] in TERRITORY_SITES:
            if RECIPES[r['recipe']].get('farp_support') or (r['site']!=HQ and RECIPES[r['recipe']].get('static_farp')): raise ValueError('Invalid territory construction origin')
        else:
            if not re.fullmatch(r'\d{4}',r['site']): raise ValueError('Invalid FARP construction origin')
            origin=int(r['site'])-FARP_SITE_OFFSET
            if not 1<=origin<i or records[origin-1].get('recipe') not in ('farp','farp_field') or RECIPES[r['recipe']].get('static_farp'):
                raise ValueError('Unknown FARP construction origin')
        if type(r['alive']) is not bool or any(type(r[k]) is not int for k in ('x','z','heading','health')):
            raise ValueError('Invalid ground state')
        if not (-1000000<=r['x']<=1000000 and -1000000<=r['z']<=1000000 and
                0<=r['heading']<=6283 and 0<=r['health']<=10000 and r['alive']==(r['health']>0)):
            raise ValueError('Invalid ground position or condition')
        if (RECIPES[r['recipe']].get('static_farp') or RECIPES[r['recipe']].get('farp_support')) and ('salvage' in r or 'repair_spent' in r):
            raise ValueError('FARP servicing not enabled')
        if 'relocation' in r:
            m=r['relocation']
            if (not r['alive'] or RECIPES[r['recipe']].get('static_farp') or RECIPES[r['recipe']].get('farp_support')
                or not isinstance(m,dict) or set(m)!={'x','z','heading'} or any(type(m[k]) is not int for k in m)
                or not (-1000000<=m['x']<=1000000 and -1000000<=m['z']<=1000000 and 0<=m['heading']<=6283)):
                raise ValueError('Invalid staged relocation')
        if 'salvage' in r and (type(r['salvage']) is not int or r['alive'] or not 0<r['salvage']<=recovery_value(r['recipe'],10000)):
            raise ValueError('Invalid ground recovery credit')
        if 'repair_spent' in r and (type(r['repair_spent']) is not int or not 0<r['repair_spent']<=1000000000):
            raise ValueError('Invalid repair expenditure')
    i=0
    support_sites=set()
    while i<len(records):
        entry=RECIPES[records[i]['recipe']]
        if 'manual_group' in records[i]:
            ident=records[i]['manual_group']
            if ident!=i+1: raise ValueError('Invalid manual group start')
            end=i+1
            while end<len(records) and records[end].get('manual_group')==ident: end+=1
            if end-i>24 or any(r['site']!=records[i]['site'] or r.get('zone')!=records[i].get('zone') for r in records[i:end]) or (end-i>1 and any(RECIPES[r['recipe']].get('static_farp') for r in records[i:end])):
                raise ValueError('Invalid manual group composition')
            for r in records[i:end]:
                if RECIPES[r["recipe"]].get("farp_support"):
                    key=(r["site"],r["recipe"])
                    if key in support_sites: raise ValueError("Duplicate included FARP service item")
                    support_sites.add(key)
            i=end;continue
        package=PACKAGES[entry['parent']]
        if [r['recipe'] for r in records[i:i+len(package)]]!=package or any(r['site']!=records[i]['site'] for r in records[i:i+len(package)]):
            raise ValueError('Incomplete or reordered construction package')
        if entry.get('farp_support'):
            if records[i]['site'] in support_sites: raise ValueError('Duplicate FARP service package')
            support_sites.add(records[i]['site'])
        i+=len(package)
    zone_members={}
    for r in records:
        if r['alive'] and 'zone' in r:
            zone_members.setdefault((r['site'],r['zone']),[]).append(r)
    for members in zone_members.values():
        if sum(r['recipe']!='ammo_truck' for r in members)>1 and any(RECIPES[r['recipe']].get('fire_support') for r in members):
            raise ValueError('Dedicated fire support requires its own zone')
    return [dict(r) for r in records]


def advance(previous,records,territory):
    records=validate(records,territory)
    if len(records)<len(previous):
        raise ValueError('Ground records disappeared')
    for old,new in zip(previous,records):
        if (any(old[k]!=new[k] for k in ('id','site','recipe')) or old.get('manual_group')!=new.get('manual_group') or old.get('zone')!=new.get('zone')) or (not old['alive'] and new['alive']):
            raise ValueError('Ground identity, losses or damage changed illegally')
        if RECIPES[old['recipe']].get('static_farp') and any(old[k]!=new[k] for k in ('x','z','heading')):
            raise ValueError('FARP position cannot change')
        paid=new.get('repair_spent',0)-old.get('repair_spent',0)
        if paid<0 or (not old['alive'] and paid) or (new['health']>old['health'] and paid<repair_value(old['recipe'],10000-(new['health']-old['health']))):
            raise ValueError('Unpaid or invalid repair')
        before,after=old.get('salvage',0),new.get('salvage',0)
        if (not old['alive'] and before!=after) or (old['alive'] and after>recovery_value(old['recipe'],10000 if paid else old['health'])):
            raise ValueError('Invalid or duplicate equipment recovery')
    for r in records[len(previous):]:
        if r['site'] in TERRITORY_SITES:
            if territory.get(r['site'])!='blue': raise ValueError('Construction at non-friendly location')
        else:
            origin=int(r['site'])-FARP_SITE_OFFSET
            if origin<=len(previous) and not previous[origin-1]['alive']:
                raise ValueError('Construction at previously destroyed FARP')
    return records


def hq_spent(records):
    # Servicing is still at HQ, regardless of where a vehicle was built.
    return sum((RECIPES[r['recipe']]['points'] if r['site'] in TERRITORY_SITES else 0)+r.get('repair_spent',0) for r in records)


def local_spent(records,origin):
    site=str(FARP_SITE_OFFSET+origin)
    return sum(RECIPES[r['recipe']]['points'] for r in records if r['site']==site)


def spent(records):
    return sum(RECIPES[r['recipe']]['points']+r.get('repair_spent',0) for r in records)


def wire(records):
    return '|'.join(':'.join(str(int(r[k])) if k=='alive' else str(r[k]) for k in FIELDS)
                    +(':'+str(r.get('salvage',0))+':'+str(r['repair_spent']) if 'repair_spent' in r else ':'+str(r['salvage']) if 'salvage' in r else '')  + ('@'+str(r['manual_group']) if 'manual_group' in r else '') + ('Z'+str(r['zone']) if 'zone' in r else '') + ('!'+':'.join(str(r['relocation'][k]) for k in ('x','z','heading')) if 'relocation' in r else '') for r in records) or 'none'


def parse(raw,territory):
    if raw=='none':
        return []
    rows=raw.split('|')
    if len(rows)>LIMIT:
        raise ValueError('Too many ground records')
    records=[]
    for row in rows:
        row,has_move,move=row.partition('!')
        core,sep,group=row.partition('@')
        fields=core.split(':')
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
        if sep:
            batch,zsep,zone=group.partition('Z')
            r['manual_group']=int(batch)
            if zsep: r['zone']=int(zone)
        if has_move:
            parts=move.split(':')
            if len(parts)!=3: raise ValueError('Invalid relocation wire')
            r['relocation']=dict(zip(('x','z','heading'),map(int,parts)))
        records.append(r)
    records=validate(records,territory)
    if wire(records)!=raw:
        raise ValueError('Noncanonical ground snapshot')
    return records


def runtime():
    recipes='{'+','.join('['+json.dumps(k)+']={native='+json.dumps(r['native'])+
                        ',points='+str(r['points'])+',member='+str(r['member'])+
                        ',size='+str(r['size'])+',parent='+json.dumps(r['parent'])+
                        ',airDefence='+str(k in AIR_DEFENCE).lower()+',sharedAmmo='+str(bool(r.get('shared_ammo'))).lower()+
                        ',fireSupport='+str(bool(r.get('fire_support'))).lower()+',staticFarp='+str(bool(r.get('static_farp'))).lower()+
                        ',farpSupport='+str(bool(r.get('farp_support'))).lower()+',serviceRole='+str(r.get('service_role',0))+'}'
                        for k,r in sorted(RECIPES.items()))+'}'
    packages='{'+','.join('['+json.dumps(k)+']={'+','.join(json.dumps(x) for x in ids)+'}'
                         for k,ids in sorted(PACKAGES.items()))+'}'
    build='{'+','.join('['+json.dumps(k)+']='+json.dumps(v) for k,v in sorted(BUILD.items()))+'}'
    carriers='{'+','.join('['+json.dumps(k)+']={'+','.join(map(str,v))+'}' for k,v in RULES['transport']['load_options'].items())+'}'
    amounts='{'+','.join('['+str(n)+']=true' for n in RULES['transport']['amounts'])+'}'
    unit_cargo='{'+','.join('['+json.dumps(k)+']={mass='+str(v['mass'])+',label='+json.dumps(v['label'])+'}' for k,v in RULES['transport']['unit_cargo'].items())+'}'
    unit_caps='{'+','.join('['+json.dumps(k)+']='+str(v) for k,v in RULES['transport']['unit_capacity_kg'].items())+'}'
    return ((ROOT/'rebuild/lua/ground_construction.lua').read_text(encoding='ascii')
            .replace('__MANUAL__','{'+','.join('['+json.dumps(k)+']=true' for k in sorted(MANUAL))+'}').replace('__RECIPES__',recipes).replace('__PACKAGES__',packages).replace('__BUILD__',build).replace('__HQ__',HQ)
            .replace('__AMMO_RANGE__',str(RULES['resupply']['coverage_hint_m'])).replace('__LIMIT__',str(LIMIT)).replace('__RADIUS__',str(RULES['deployment']['radius_m'])).replace('-- DEPLOY_ZONES', (ROOT/'rebuild/lua/deploy_zones.lua').read_text(encoding='ascii'))) + '\n' + (ROOT/'rebuild/lua/supply_transport.lua').read_text(encoding='ascii').replace('__CARRIERS__',carriers).replace('__AMOUNTS__',amounts).replace('__UNIT_CARGO__',unit_cargo).replace('__UNIT_CAPS__',unit_caps) + '\n' + (ROOT/'rebuild/lua/field_services.lua').read_text(encoding='ascii')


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
         '    local restoredServices\n'
         '    transportWire,restoredServices=Fleet.services.split(transportWire)\n'
         '    if not restoredServices then return "invalid" end\n'
         '    local restoredOutages\n'
         '    transportWire,restoredOutages=garrison.parseOutages(transportWire,tonumber(seconds),territoryCapture.byId)\n'
         '    if not restoredOutages then return "invalid" end\n'
         '    local restoredCharters\n'
         '    transportWire,restoredCharters=ground.splitCharters(transportWire)\n'
         '    if not restoredCharters then return "invalid" end\n'
         '    local restoredGround=ground.parse(groundWire,tonumber(credit))\n'
         '    if not restoredGround then return "invalid" end\n'
         '    local restoredTransport=transport.parse(transportWire,restoredGround,tonumber(credit))\n'
         '    if not restoredTransport then return "invalid" end\n'
         '    if not Fleet.services.restoreFlight(restoredServices,restoredTransport,restoredGround) then return "invalid" end\n'
         '    local supplies,secondary=depot.parseSnapshot(ammo,restoredCaptures)'),
        ('    depot.secondary=secondary','    depot.secondary=secondary\n    ground.records=restoredGround;ground.credit=tonumber(credit)\n    transport.records=restoredTransport\n    ground.resumeJobs=restoredCharters\n    garrison.outages=restoredOutages\n    Fleet.services.state=restoredServices'),
        ('..depot.snapshot()','..depot.snapshot()..";"..ground.snapshot().."~"..transport.snapshot()'),
        ('        -- Preserve the normal bridge heartbeat while tests are active.',
         '        if ground.poll(b,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n'
         '        if Fleet.services.poll(players,safe and not busy and now>=pauseSyncUntil) then busy=true end\n'
         '        transport.poll(b,now)\n'
         '        ground.pollFarpService(now)\n'
         '        ground.publishMap(now)\n'
         '        ground.publishCharterRoutes(now)\n'
         '        ground.publishFireOrders(now)\n'
         '        -- Preserve the normal bridge heartbeat while tests are active.'),
    )
    for before,after in patches:
        if text.count(before)!=1:
            raise ValueError('Ground runtime anchor changed')
        text=text.replace(before,after)
    return text.encode('utf8')


def commander_order(q):
    """Typed map command, with exact coordinates and an explicit group draft."""
    if not isinstance(q,dict): raise ValueError('Invalid map command')
    action=q.get('action')
    def integer(n,lo,hi):
        if type(n) is not int or not lo<=n<=hi: raise ValueError('Invalid map coordinate or identity')
        return n
    if action=='resupply' and set(q)=={'action','unit','enabled'} and type(q['enabled']) is bool:
        return action,'A%d:%d'%(integer(q['unit'],1,LIMIT),int(q['enabled']))
    if action=='zone_edit' and set(q)=={'action','zone','revision','points'}:
        zone=integer(q['zone'],1,128);revision=integer(q['revision'],0,1000000000)
        points=q['points']
        if not isinstance(points,list) or len(points)>16: raise ValueError('Invalid zone corner count')
        rows=[]
        for point in points:
            if not isinstance(point,dict) or set(point)!={'x','z'}: raise ValueError('Invalid zone corner')
            rows.append('%d:%d'%(integer(point['x'],-1000000,1000000),integer(point['z'],-1000000,1000000)))
        return action,'Z%d:%d;%s'%(zone,revision,';'.join(rows) or 'none')
    if action=='fire_order' and set(q)=={'action','unit','points'}:
        unit=integer(q['unit'],1,LIMIT)
        points=q['points']
        if not isinstance(points,list) or len(points)>8: raise ValueError('Invalid game fire order')
        rows=[]
        for point in points:
            if not isinstance(point,dict) or set(point)!={'x','z'}: raise ValueError('Invalid game map position')
            rows.append('%d:%d'%(integer(point['x'],-1000000,1000000),integer(point['z'],-1000000,1000000)))
        return action,'F%d;%s'%(unit,';'.join(rows) or 'none')
    if action=='capture_route' and set(q)=={'action','site','job','revision','nextPoint','waypoints'}:
        site=integer(q['site'],1,10000)
        job=q['job'];revision=integer(q['revision'],1,LIMIT);next_point=integer(q['nextPoint'],2,14)
        if str(site) not in territory06.opening() or not isinstance(job,str) or not re.fullmatch('[a-f0-9]{32}',job):
            raise ValueError('Invalid charter identity')
        points=q['waypoints']
        if not isinstance(points,list) or len(points)>12: raise ValueError('Invalid waypoint count')
        rows=[]
        for point in points:
            if not isinstance(point,dict) or set(point)!={'x','z'}: raise ValueError('Invalid waypoint')
            rows.append('%d:%d'%(integer(point['x'],-1000000,1000000),integer(point['z'],-1000000,1000000)))
        return action,'W%d:%s:%d:%d;%s'%(site,job,revision,next_point,';'.join(rows) or 'none')
    if action=='capture' and set(q)=={'action','site','mode'}:
        site=integer(q['site'],1,10000)
        if q['mode'] not in CAPTURE_COST or str(site) not in territory06.opening(): raise ValueError('Invalid neutral site charter')
        return action,'C%d:%s'%(site,'A' if q['mode']=='air' else 'G')
    if action=='place' and set(q)=={'action','zone','revision','site','components'}:
        zone=integer(q['zone'],1,128);revision=integer(q['revision'],1,1000000000)
        site=integer(q['site'],0,FARP_SITE_OFFSET+LIMIT)
        if site and site<FARP_SITE_OFFSET and str(site) not in TERRITORY_SITES: raise ValueError('Unknown construction location')
        components=q['components']
        if not isinstance(components,list) or not 1<=len(components)<=24: raise ValueError('Invalid component list')
        rows=[];total=0
        for item in components:
            if not isinstance(item,dict) or set(item)!={'recipe','count'} or item['recipe'] not in MANUAL:
                raise ValueError('Invalid component')
            count=integer(item['count'],1,24);total+=count
            rows.append(f"{item['recipe']}:{count}")
        if total>24: raise ValueError('At most 24 additions per order')
        return action,f'PZ{zone}:{revision}:{site};'+';'.join(rows)
    if action=='place' and set(q)=={'action','site','items'}:
        site=integer(q['site'],0,LIMIT)
        items=q['items']
        if not isinstance(items,list) or not 1<=len(items)<=24: raise ValueError('Invalid group size')
        rows=[]
        for item in items:
            if not isinstance(item,dict) or set(item)!={'recipe','x','z','heading'} or item['recipe'] not in MANUAL:
                raise ValueError('Invalid individual item')
            if RECIPES[item['recipe']].get('static_farp') and (len(items)!=1 or site!=0): raise ValueError('FARP must be placed individually')
            x=integer(item['x'],-1000000,1000000);z=integer(item['z'],-1000000,1000000)
            heading=integer(item['heading'],0,359)
            rows.append(f"{item['recipe']}:{x}:{z}:{heading}")
        return action,'P'+str(site)+';'+';'.join(rows)
    if action=='relocate' and set(q)=={'action','unit','x','z','heading','drive'}:
        if type(q['drive']) is not bool: raise ValueError('Invalid relocation mode')
        return action,'R%d:%d:%d:%d:%d'%(integer(q['unit'],1,LIMIT),integer(q['x'],-1000000,1000000),integer(q['z'],-1000000,1000000),integer(q['heading'],0,359),int(q['drive']))
    if action=='move' and set(q)=={'action','group','x','z'}:
        return action,'M%d:%d:%d'%(integer(q['group'],1,LIMIT),integer(q['x'],-1000000,1000000),integer(q['z'],-1000000,1000000))
    raise ValueError('Invalid map command')
