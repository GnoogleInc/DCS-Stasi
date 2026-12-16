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
        base=a.get('home',a['base'])
        if territory.get(base)!='red':
            continue
        row=cells[region(base)]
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

# Abstract campaign importance, not native sensor information.
SITE_VALUE={'airbase':30,'factory':24,'oil':24,'sam':18,'outpost':12}

def importance(key):
    return SITE_VALUE[SITES[key]['kind']]


def nearby(key, other):
    a,b=SITES[key],SITES[other]
    return (a['x']-b['x'])**2+(a['z']-b['z'])**2


def reconnaissance_targets(state, seconds, territory):
    """Rotate among known campaign events, opening HQ and nearby unscouted sites."""
    if seconds is None:
        seconds=0
    reports=state.get('observations',{})
    intel=state.get('intel',{})
    hq=next(k for k,s in SITES.items() if s['owner']=='blue')
    known={hq}|{k for k in reports if k in SITES}|{k for k in intel if k in SITES}
    pending={r['site'] for r in state.get('counterattacks',{}).values() if r.get('kind')=='expand' and r['status']=='pending'}
    known.update(pending)
    recent={k for k,v in reports.items() if k in SITES and 0<=seconds-v['seconds']<TTL}
    # Neutral opening locations near a known event merit reconnaissance;
    # the actual current owner of a previously neutral site is not consulted.
    for k,s in SITES.items():
        if s['owner']=='neutral' and any(nearby(k,r)<50000**2 for r in recent):
            known.add(k)
    def score(k):
        row=reports.get(k,{})
        obs_age=seconds-row.get('seconds',-TTL)
        age=seconds-intel.get(k,{}).get('seconds',-TTL)
        urgency=max(0,1-obs_age/TTL)*40
        coverage=min(TTL,max(0,age))/TTL*30
        # Revisit locations with current reports of danger rather than
        # spending all recon time on empty or merely old objectives.
        contact=intel.get(k,{})
        pressure=max(0,1-age/TTL)*(min(20,contact.get('air',0)*4)+min(24,contact.get('airDefence',0)*12))
        return urgency+coverage+pressure+importance(k)*.5+(10 if k==hq else 0)+(45 if k in pending else 0)
    return sorted(known,key=lambda k:(-score(k),int(k)))[:13]

