"""Bounded game contact memory. Native object IDs are session-local only."""
import native_campaign as native
import re
import territory06

SITES={str(s['id']):s for s in territory06.SITES}
GEOGRAPHY=native.Geography(SITES)
LIMIT=128
TTL=1800
KINDS={'a':'Aircraft','g':'Ground','d':'Air defence','u':'Unidentified'}
SURFACE='000000000000'
KEY=re.compile(r'[0-9a-f]{32}:[0-9]{1,12}',re.ASCII)
TOKEN=re.compile(r'([0-9]{1,12}):([0-9]{1,12}):([0-9]{1,9}):([agdu]):([01]):([0-9]{1,6}):(-?[0-9]{1,7}):(-?[0-9]{1,7})',re.ASCII)


def split(raw):
    if raw is not None and raw.count('~')==6:
        return tuple(raw.rsplit('~',1))
    return raw,None


def validate(rows,airframes,seconds):
    ids={str(r['at']) for r in airframes}
    if not isinstance(rows,dict) or len(rows)>LIMIT:
        raise ValueError('Invalid Red game contact memory')
    for key,r in rows.items():
        if (not isinstance(key,str) or not KEY.fullmatch(key) or not isinstance(r,dict)
            or set(r)!={'source','seconds','kind','visible','site','x','z'}
            or not isinstance(r['source'],str) or (r['source']!=SURFACE and r['source'] not in ids)
            or type(r['seconds']) is not int or not 0<=r['seconds']<=seconds
            or not isinstance(r['kind'],str) or r['kind'] not in KINDS or type(r['visible']) is not bool
            or not isinstance(r['site'],str) or (r['site']!='0' and r['site'] not in SITES)
            or any(type(r[k]) is not int or abs(r[k])>=10000000 for k in ('x','z'))):
            raise ValueError('Invalid Red game contact')
    return rows


def merge(old,wire,session,airframes,seconds):
    validate(old,airframes,seconds)
    out={k:v.copy() for k,v in old.items() if seconds-v['seconds']<TTL}
    seen=set()
    if wire not in (None,'none'):
        if len(wire)>16000:
            raise ValueError('Red game contact memory too large')
        for token in wire.split('|'):
            m=TOKEN.fullmatch(token)
            if not m or len(seen)>=LIMIT:
                raise ValueError('Malformed Red game contact observation')
            ident,source,at,kind,visible,site,x,z=m.groups()
            key=session+':'+ident
            if key in seen:
                raise ValueError('Duplicate Red game contact')
            seen.add(key)
            row=dict(source=source,seconds=int(at),kind=kind,visible=visible=='1',site=site,x=int(x),z=int(z))
            validate({key:row},airframes,seconds)
            if seconds-row['seconds']>=TTL:
                continue
            if key not in out or row['seconds']>=out[key]['seconds']:
                out[key]=row
    out=dict(sorted(out.items(),key=lambda kv:(-kv[1]['seconds'],kv[0]))[:LIMIT])
    return validate(out,airframes,seconds)


def summary(rows,seconds):
    return [dict(r,key=k,age=seconds-r['seconds'],label=KINDS[r['kind']],
                 siteName=SITES[r['site']]['name'] if r['site'] in SITES else None,
                 confidence='recent' if seconds-r['seconds']<=60 else 'remembered')
            for k,r in sorted(rows.items(),key=lambda kv:(-kv[1]['seconds'],kv[0]))
            if 0<=seconds-r['seconds']<TTL]


def review_sites(rows,seconds):
    """Nearest named *search area*, never a claim the contact is in that site."""
    result={}
    if native.lib:
        reports=[r for r in rows.values() if r['site']=='0' and 0<=seconds-r['seconds']<900]
        if reports:
            for r,key in zip(reports,GEOGRAPHY.nearest(reports)):
                result[key]=max(result.get(key,0),25*(1-(seconds-r['seconds'])/900))
        return result
    for r in rows.values():
        age=seconds-r['seconds']
        if r['site']!='0' or not 0<=age<900:
            continue
        key=min(SITES,key=lambda k:((SITES[k]['x']-r['x'])**2+(SITES[k]['z']-r['z'])**2,int(k)))
        result[key]=max(result.get(key,0),25*(1-age/900))
    return result


def review_wire(rows,seconds):
    """Historical game coordinate samples, without reusable native object IDs."""
    if seconds is None:
        return 'none'
    seen=set();out=[]
    for _,r in sorted(rows.items(),key=lambda kv:(-kv[1]['seconds'],kv[0])):
        if r['site']!='0' or r['kind']=='a' or not 0<=seconds-r['seconds']<900:
            continue
        cell=(r['x']//10000,r['z']//10000)
        if cell in seen:
            continue
        seen.add(cell)
        out.append(f"{r['x']}:{r['z']}:{r['seconds']}:{r['kind']}")
        if len(out)>=16:
            break
    return '|'.join(out) or 'none'
