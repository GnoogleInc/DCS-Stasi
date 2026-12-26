"""Persistent, positive-only observations from native DCS Red aircraft and surface sensors."""
import re
import territory06

SITES={str(s['id']):s for s in territory06.SITES}
TTL=1800
SURFACE_SOURCE="000000000000"
MAX_CONTACTS=100
TOKEN=re.compile(r'([0-9]{1,6}):([0-9]{1,12}):([0-9]{1,9}):([0-9]{1,3}):([0-9]{1,3}):([0-9]{1,3})',re.ASCII)
FIELDS={'airframe','seconds','air','ground','airDefence'}
CLASSES=('air','ground','airDefence')
CONTINUITY=900


def validate(intel,airframes,seconds):
    known={str(r['at']):r for r in airframes}
    if not isinstance(intel,dict) or not set(intel)<=set(SITES):
        raise ValueError('Invalid Red reconnaissance sites')
    for site,row in intel.items():
        if not isinstance(row,dict) or set(row) not in (FIELDS,FIELDS|{'memory'}):
            raise ValueError('Invalid Red reconnaissance row')
        ident=row['airframe']
        if not isinstance(ident,str) or (ident!=SURFACE_SOURCE and (ident not in known or known[ident]['role'] not in ('fighter','recon','strike','bomber','transport','awacs'))):
            raise ValueError('Unknown Red reconnaissance source')
        if type(row['seconds']) is not int or not (0 if ident==SURFACE_SOURCE or known[ident].get('opening') else known[ident]['at'])<=row['seconds']<=seconds:
            raise ValueError('Invalid reconnaissance clock')
        if any(type(row[k]) is not int or not 0<=row[k]<=MAX_CONTACTS for k in ('air','ground','airDefence')):
            raise ValueError('Invalid reconnaissance counts')
        if row['air']+row['ground']==0 or row['airDefence']>row['ground']:
            raise ValueError('Invalid positive reconnaissance contact')
        memory=row.get('memory',{})
        if not isinstance(memory,dict) or not set(memory)<=set(CLASSES):
            raise ValueError('Invalid Red evidence memory')
        for kind,item in memory.items():
            if (not isinstance(item,dict) or set(item)!={'count','first','last'}
                or any(type(item[k]) is not int for k in item)
                or not 1<=item['count']<=MAX_CONTACTS
                or not 0<=item['first']<=item['last']<=row['seconds']
                or (row[kind]>0 and (item['count']!=row[kind] or item['last']!=row['seconds']))):
                raise ValueError('Invalid Red evidence clock or count')
    return intel


def evidence(row,kind):
    """Latest independently positive class report; old saves remain readable."""
    item=row.get('memory',{}).get(kind)
    if item:
        return item.copy()
    if row.get(kind,0)>0:
        at=row['seconds']
        return dict(count=row[kind],first=at,last=at)
    return None


def evidence_memory(previous,row):
    result={}
    for kind in CLASSES:
        old=evidence(previous,kind)
        if row[kind]>0:
            at=row['seconds']
            first=old['first'] if old and 0<=at-old['last']<CONTINUITY else at
            result[kind]=dict(count=row[kind],first=first,last=at)
        elif old and row['seconds']-old['last']<TTL:
            result[kind]=old
    return result


def split(raw):
    # Old flight snapshots remain valid; reconnaissance is an optional
    # third tilde-separated field inside the existing flight field.
    if raw is None or raw.count('~')<2:
        return raw,None
    flights,wire=raw.rsplit('~',1)
    if flights.count('~')!=1:
        raise ValueError('Invalid reconnaissance checkpoint fields')
    return flights,wire


def merge(previous,wire,airframes,seconds):
    result={k:v.copy() for k,v in previous.items()}
    if wire is None or wire=='none':
        return validate(result,airframes,seconds)
    incoming={}
    for token in wire.split('|'):
        m=TOKEN.fullmatch(token)
        if not m:
            raise ValueError('Malformed Red reconnaissance checkpoint')
        site,ident,at,air,ground,defence=m.groups()
        if site in incoming:
            raise ValueError('Duplicate Red reconnaissance site')
        incoming[site]=dict(airframe=ident,seconds=int(at),air=int(air),
                            ground=int(ground),airDefence=int(defence))
    validate(incoming,airframes,seconds)
    for site,row in incoming.items():
        old=result.get(site)
        if old is None or row['seconds']>old['seconds']:
            result[site]=dict(row,memory=evidence_memory(old or {},row))
        elif row['seconds']==old['seconds'] and row!={k:old[k] for k in FIELDS}:
            raise ValueError('Conflicting Red reconnaissance timestamp')
    return validate(result,airframes,seconds)


def contact(row,seconds,kind,ttl=TTL):
    item=evidence(row,kind)
    return item if item and 0<=seconds-item['last']<ttl else None


def fresh(intel,seconds):
    result={}
    for key,row in intel.items():
        active={kind:contact(row,seconds,kind) for kind in CLASSES}
        if not any(active.values()):
            continue
        counts={kind:item['count'] if item else 0 for kind,item in active.items()}
        # An older classified defence report also implies ground presence;
        # never imply a remembered defence has vanished because of a partial scan.
        counts['ground']=max(counts['ground'],counts['airDefence'])
        result[key]=dict(row,**counts)
    return result


def defence_wire(intel,seconds):
    reports=[]
    for key,row in sorted(intel.items(),key=lambda item:int(item[0])):
        item=contact(row,seconds,'airDefence')
        if item:
            reports.append(f"{key}:{item['last']}")
    return '|'.join(reports) or 'none'


def summary(intel,seconds):
    active=fresh(intel,seconds)
    return [dict(active.get(key,row),site=key,name=SITES[key]['name'],age=seconds-row['seconds'],
                 fresh=key in active,
                 **{kind+'Age':seconds-item['last'] if (item:=evidence(row,kind)) else None for kind in CLASSES})
            for key,row in sorted(intel.items(),key=lambda pair:(-pair[1]['seconds'],int(pair[0])))]
