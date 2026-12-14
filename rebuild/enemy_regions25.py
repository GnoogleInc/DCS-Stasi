"""Fictional DCS campaign activity and reserve distribution.

Derived entirely from existing persisted game reports and own reserve records.
No player position census, no new save format, no synthetic combat outcomes.
The coarse regions are UI/game scheduling buckets, not territorial boundaries.
"""
import territory06

SITES={str(s['id']):s for s in territory06.SITES}
SIZE=100000
TTL=1800
ORIGIN_X=min(s['x'] for s in SITES.values())
ORIGIN_Z=min(s['z'] for s in SITES.values())


def region(key):
    s=SITES[key]
    return int((s['x']-ORIGIN_X)//SIZE),int((s['z']-ORIGIN_Z)//SIZE)


def label(cell):
    return f'R{cell[0]+1}-{cell[1]+1}'


def scores(state,seconds):
    if seconds is None:
        return {}
    result={}
    # Recent confirmed game events attract attention; old events fade out.
    # Cap contributions so a single large garrison does not dominate forever.
    for key,row in state.get('observations',{}).items():
        age=seconds-row['seconds']
        if key in SITES and 0<=age<TTL:
            cell=region(key)
            result[cell]=result.get(cell,0)+(12+min(24,row['losses']*3))*(1-age/TTL)
    for key,row in state.get('intel',{}).items():
        age=seconds-row['seconds']
        if key in SITES and 0<=age<TTL:
            cell=region(key)
            result[cell]=result.get(cell,0)+min(20,2*row['air']+row['ground'])*(1-age/TTL)
    return {k:min(100,v) for k,v in result.items()}


def summary(state,seconds,territory):
    activity=scores(state,seconds)
    cells={}
    for key,s in SITES.items():
        cell=region(key)
        row=cells.setdefault(cell,dict(region=label(cell),activity=round(activity.get(cell,0)),
                                       redSites=0,reserves=0,active=0))
        if territory.get(key)=='red':
            row['redSites']+=1
    ops=state.get('operations',{})
    for a in state.get('airframes',[]):
        if territory.get(a['base'])!='red':
            continue
        row=cells[region(a['base'])]
        status=ops.get(str(a['at']))
        if status in ('f','p','q','r','t'):
            row['active']+=1
        elif status not in ('l','h'):
            row['reserves']+=1
    return sorted((r for r in cells.values() if r['redSites'] or r['activity'] or r['active']),
                  key=lambda r:(-r['activity'],-r['redSites'],r['region']))


def base_rank(key,active,activity):
    # Game allocation only: concentrate a modest reserve at each operating
    # base, with a small activity adjustment rather than unlimited expansion.
    count=sum(a['base']==key for a in active)
    regional=sum(region(a['base'])==region(key) for a in active)
    return (count*2+regional*.25-min(2,activity.get(region(key),0)/40),int(key))
