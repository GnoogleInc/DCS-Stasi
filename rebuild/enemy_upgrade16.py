"""Paid single-tier defensive garrison upgrades for the DCS campaign.

Existing stable garrison slots are retained. A paid purchase is not an
installation until the mission confirms it. Never regenerate destroyed slots.
"""
import territory06
import enemy_regions25
import enemy_intel13

SITES={str(s['id']):s for s in territory06.SITES}
COST=20000
INTERVAL=900


def validate(rows,seconds):
    if not isinstance(rows,dict) or len(rows)>len(SITES):
        raise ValueError('Invalid Red defence upgrades')
    for key,row in rows.items():
        if key not in SITES or SITES[key]['owner']!='red' or not isinstance(row,dict) or set(row)!={'at','status'}:
            raise ValueError('Invalid Red defence upgrade site')
        if type(row['at']) is not int or not INTERVAL<=row['at']<=seconds or row['status'] not in ('pending','applied'):
            raise ValueError('Invalid Red defence upgrade state')
    times=sorted(row['at'] for row in rows.values())
    if any(b-a<INTERVAL for a,b in zip(times,times[1:])):
        raise ValueError('Red defence upgrade purchase interval violated')
    return COST*len(rows)


def procure(state,seconds,territory,losses,config,reserve_percent):
    rows=state.get('upgrades',{})
    validate(rows,seconds)
    if seconds<INTERVAL or (rows and seconds-max(r['at'] for r in rows.values())<INTERVAL):
        return state
    floor=max(config.get('cash_reserve',0),config['starting_cash']*reserve_percent//100)
    if state['cash']-COST<floor or any(r['status']=='pending' and territory[k]=='red' for k,r in rows.items()):
        return state
    damaged={slot.split(':')[0] for slot in losses}
    # Spread purchases across game site categories rather than upgrading
    # every airbase before considering an outpost or industry.
    order={'airbase':0,'sam':1,'outpost':2,'factory':3,'oil':4}
    counts={kind:sum(SITES[k]['kind']==kind and territory[k]=='red' for k in rows) for kind in order}
    candidates=[k for k in SITES if SITES[k]['owner']=='red' and territory[k]=='red' and k not in rows and k not in damaged]
    if not candidates:
        return state
    activity=enemy_regions25.scores(state,seconds)
    remembered=enemy_intel13.fresh(state.get('intel',{}),seconds)
    def score(k):
        # Stronger game defences where action has actually been observed;
        # diminishing returns prevent all the upgrades going to one category.
        report=remembered.get(k,{})
        age=seconds-report.get('seconds',-1800)
        pressure=0 if not 0<=age<1800 else min(30,report.get('air',0)*5+report.get('ground',0)*3)*(1-age/1800)
        return (activity.get(enemy_regions25.region(k),0)+pressure
                +enemy_regions25.importance(k)-counts[SITES[k]['kind']]*12)
    site=min(candidates,key=lambda k:(-score(k),order[SITES[k]['kind']],int(k)))
    return dict(state,cash=state['cash']-COST,upgrades={**rows,site:dict(at=seconds,status='pending')})


def wire(rows):
    return '|'.join(k+':'+('a' if r['status']=='applied' else 'p') for k,r in sorted(rows.items())) or 'none'


def split(raw):
    if raw is None or raw.count('~')<3:
        return raw,None
    if raw.count('~')!=3:
        raise ValueError('Invalid defence upgrade checkpoint')
    return tuple(raw.rsplit('~',1))


def confirm(rows,raw,seconds):
    result={k:v.copy() for k,v in rows.items()}
    if raw is not None and raw!='none':
        seen=set()
        for key in raw.split('|'):
            if key not in result or key in seen:
                raise ValueError('Unpaid or repeated defence upgrade acknowledgement')
            seen.add(key)
            result[key]['status']='applied'
    validate(result,seconds)
    return result


def summary(rows,territory):
    return [dict(site=k,name=SITES[k]['name'],at=r['at'],cost=COST,
                 status='Base captured' if territory[k]!='red' else 'Installed' if r['status']=='applied' else 'Awaiting safe installation / delivery')
            for k,r in sorted(rows.items(),key=lambda item:item[1]['at'])]

