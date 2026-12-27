"""Fictional DCS campaign activity and reserve distribution.

Derived entirely from existing persisted game reports and own reserve records.
No player position census, no new save format, no synthetic combat outcomes.
The coarse regions are UI/game scheduling buckets, not territorial boundaries.
"""
from ctypes import c_int
import native_campaign as native
import territory06
import enemy_intel13
import enemy_tracks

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


def pressure(state,seconds):
    """Classify the remembered game report pattern, not hidden enemy intent."""
    if seconds is None:
        return {}
    cells={}
    def note(key,first,last):
        if key not in SITES or not 0<=seconds-last<900:
            return
        row=cells.setdefault(region(key),dict(sites=set(),first=last,last=last))
        row['sites'].add(key)
        row['first']=min(row['first'],max(seconds-900,first))
        row['last']=max(row['last'],last)
    for key,row in state.get('observations',{}).items():
        note(key,row.get('first',row['seconds']),row['seconds'])
    for key,row in state.get('intel',{}).items():
        for kind in ('air','ground'):
            item=enemy_intel13.contact(row,seconds,kind,900)
            if item:
                note(key,item['first'],item['last'])
    return {k:dict(posture='sustained' if v['last']-v['first']>=120 else 'new',
                   sites=len(v['sites']),first=v['first'],last=v['last'])
            for k,v in cells.items()}


def scores(state,seconds):
    if seconds is None:
        return {}
    result={}
    # Recent confirmed game events attract attention; old events fade out.
    for key,row in state.get('observations',{}).items():
        age=seconds-row['seconds']
        if key in SITES and 0<=age<TTL:
            cell=region(key)
            result[cell]=result.get(cell,0)+(12+min(24,row['losses']*3))*(1-age/TTL)
    for key,row in state.get('intel',{}).items():
        if key not in SITES:
            continue
        score=0
        for kind,weight in (('air',2),('ground',1)):
            contact=enemy_intel13.contact(row,seconds,kind)
            if contact:
                score+=weight*contact['count']*(1-(seconds-contact['last'])/TTL)
        if score:
            cell=region(key)
            result[cell]=result.get(cell,0)+min(20,score)
    return {k:min(100,v) for k,v in result.items()}


def strategic_posture(state, seconds, floor):
    """Adjust game procurement from existing checkpoint evidence, not player census."""
    disturbed=sum(0<=seconds-r['seconds']<900 for r in state.get('observations',{}).values())
    failed=sum(r.get('outcome')=='inconclusive' and 0<=seconds-r.get('resolvedAt',r.get('deployedAt',int(i)))<3600
               for i,r in state.get('counterattacks',{}).items())
    pressure_cells=len(pressure(state,seconds))
    low_cash=state['cash']-floor<20000
    if low_cash and (failed or disturbed>=2):
        return dict(mode='recovery',reason='Low discretionary cash after recent campaign setbacks',expansion=False)
    if disturbed>=2 or pressure_cells>=2:
        return dict(mode='defensive',reason='Multiple reports, reserve funds for defence',expansion=state['cash']>=floor+40000)
    if any(r['status']=='pending' for r in state.get('counterattacks',{}).values()):
        return dict(mode='committed',reason='An existing paid operation is awaiting completion',expansion=True)
    if not disturbed and not pressure_cells and not failed and not low_cash:
        return dict(mode='expansion',reason='Quiet recent reports and funds above reserve',expansion=True)
    return dict(mode='balanced',reason='Retaining ordinary purchase priorities',expansion=True)

def summary(state,seconds,territory):
    activity=scores(state,seconds)
    observed=pressure(state,seconds)
    cells={}
    for key,s in SITES.items():
        cell=region(key)
        row=cells.setdefault(cell,dict(region=label(cell),activity=round(activity.get(cell,0)),
                                       redSites=0,reserves=0,active=0,fighterReserves=0,reconReserves=0,transportReserves=0,
                                       posture=observed.get(cell,{}).get('posture','quiet'),
                                       pressureSites=observed.get(cell,{}).get('sites',0)))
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
            field={'fighter':'fighterReserves','recon':'reconReserves','transport':'transportReserves'}.get(a.get('role'))
            if field:
                row[field]+=1
    return sorted((r for r in cells.values() if r['redSites'] or r['activity'] or r['active']),
                  key=lambda r:(-r['activity'],-r['redSites'],r['region']))


_map=enemy_tracks.GEOGRAPHY
_cells=tuple(region(k) for k in _map.ids)
_cell_ids={c:i for i,c in enumerate(sorted(set(_cells)))}
_indices=(c_int*len(_cells))(*(_cell_ids[c] for c in _cells))


def choose_base(pool,active,activity,role):
    if native.lib:
        key=_map.reserve(pool,active,activity,role,_cells,_indices)
        if key is not None:
            return key
    return min(pool,key=lambda k:base_rank(k,active,activity,role))


def frontier_scores(candidates,owned,activity):
    if not candidates or not owned:
        return {}
    if native.lib:
        def weight(k):
            return importance(k)+min(12,activity.get(region(k),0)*.25)
        return _map.frontier(set(candidates),set(owned),weight)
    return {k:value for k in candidates if (value:=frontier_score(k,owned,activity)) is not None}


def base_rank(key,active,activity,role=None):
    """Spread new paid game aircraft by role as well as total home inventory."""
    cell=region(key)
    count=sum(a['base']==key for a in active)
    regional=sum(region(a['base'])==cell for a in active)
    matching=sum(region(a['base'])==cell and a.get('role')==role for a in active) if role else 0
    # A bounded game activity bonus breaks near ties; crowded bases and
    # duplicate role inventory still cost score, avoiding unlimited clustering.
    return (count*2+regional*.25+matching*.8-min(2,activity.get(cell,0)/40),int(key))

# Abstract campaign importance, not native sensor information.
SITE_VALUE={'airbase':30,'factory':24,'oil':24,'sam':18,'outpost':12}

def importance(key):
    return SITE_VALUE[SITES[key]['kind']]


def nearby(key, other):
    a,b=SITES[key],SITES[other]
    return (a['x']-b['x'])**2+(a['z']-b['z'])**2


def frontier_score(key,owned,activity):
    """Shared expansion utility for strategic selection and actual dispatch."""
    links=[nearby(key,r) for r in owned]
    nearest=min(links,default=float('inf'))**.5
    if nearest>100000:
        return None
    # A cluster of supporting positions offers more departure options.
    support=min(3,sum(d<=16000**2 for d in links))
    return (importance(key)+min(12,activity.get(region(key),0)*.25)
            +support*3-nearest/5000)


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
    reviews=enemy_tracks.review_sites(state.get("tracks",{}),seconds)
    known.update(reviews)
    recent={k for k,v in reports.items() if k in SITES and 0<=seconds-v['seconds']<TTL}
    if native.lib and known<=SITES.keys():
        contacts=enemy_intel13.fresh(intel,seconds)
        def report(k):
            contact=contacts.get(k,{})
            return (k in known,SITES[k]['owner']=='neutral',k in recent,
                    seconds-reports.get(k,{}).get('seconds',-TTL),
                    seconds-intel.get(k,{}).get('seconds',-TTL),
                    min(20,contact.get('air',0)*4)+min(24,contact.get('airDefence',0)*12),
                    reviews.get(k,0),importance(k),k==hq,k in pending)
        return enemy_tracks.GEOGRAPHY.targets(report)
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
        contact=enemy_intel13.fresh({k:intel[k]},seconds).get(k,{}) if k in intel else {}
        threat=min(20,contact.get('air',0)*4)+min(24,contact.get('airDefence',0)*12)
        return urgency+coverage+threat+reviews.get(k,0)+importance(k)*.5+(10 if k==hq else 0)+(45 if k in pending else 0)
    return sorted(known,key=lambda k:(-score(k),int(k)))[:13]

