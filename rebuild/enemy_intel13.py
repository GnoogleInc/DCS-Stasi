"""Persistent, positive-only observations from native DCS Red aircraft and surface sensors."""
import re
import territory06

SITES={str(s['id']):s for s in territory06.SITES}
TTL=1800
SURFACE_SOURCE="000000000000"
MAX_CONTACTS=100
TOKEN=re.compile(r'([0-9]{1,6}):([0-9]{1,12}):([0-9]{1,9}):([0-9]{1,3}):([0-9]{1,3}):([0-9]{1,3})',re.ASCII)
FIELDS={'airframe','seconds','air','ground','airDefence'}


def validate(intel,airframes,seconds):
    known={str(r['at']):r for r in airframes}
    if not isinstance(intel,dict) or not set(intel)<=set(SITES):
        raise ValueError('Invalid Red reconnaissance sites')
    for site,row in intel.items():
        if not isinstance(row,dict) or set(row)!=FIELDS:
            raise ValueError('Invalid Red reconnaissance row')
        ident=row['airframe']
        if not isinstance(ident,str) or (ident!=SURFACE_SOURCE and (ident not in known or known[ident]['role'] not in ('fighter','recon','strike','bomber'))):
            raise ValueError('Unknown Red reconnaissance source')
        if type(row['seconds']) is not int or not (0 if ident==SURFACE_SOURCE else known[ident]['at'])<=row['seconds']<=seconds:
            raise ValueError('Invalid reconnaissance clock')
        if any(type(row[k]) is not int or not 0<=row[k]<=MAX_CONTACTS for k in ('air','ground','airDefence')):
            raise ValueError('Invalid reconnaissance counts')
        if row['air']+row['ground']==0 or row['airDefence']>row['ground']:
            raise ValueError('Invalid positive reconnaissance contact')
    return intel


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
            result[site]=row
        elif row['seconds']==old['seconds'] and row!=old:
            raise ValueError('Conflicting Red reconnaissance timestamp')
    return validate(result,airframes,seconds)


def fresh(intel,seconds):
    return {k:v for k,v in intel.items() if 0<=seconds-v['seconds']<TTL}


def summary(intel,seconds):
    return [dict(row,site=key,name=SITES[key]['name'],age=seconds-row['seconds'],
                 fresh=0<=seconds-row['seconds']<TTL)
            for key,row in sorted(intel.items(),key=lambda pair:(-pair[1]['seconds'],int(pair[0])))]

