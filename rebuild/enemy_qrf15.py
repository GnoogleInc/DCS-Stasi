"""Game-only reactive air sortie queue from verified own-site losses."""
import territory06
import enemy_regions25
import enemy_intel13

TTL=300
LIMIT=8
SITES={str(s['id']):s for s in territory06.SITES}


def queue(state,territory,seconds):
    if seconds is None:
        return []
    result=[]
    observations=state.get('observations',{})
    intel=state.get('intel',{})
    regions=enemy_regions25.pressure(state,seconds)
    for key in observations.keys()|intel.keys():
        if key not in SITES or territory.get(key)!='red':
            continue
        row=observations.get(key,{})
        contact=intel.get(key,{})
        loss_age=seconds-row.get('seconds',-TTL)
        evidence=enemy_intel13.contact(contact,seconds,'air',TTL)
        air_age=seconds-evidence['last'] if evidence else TTL
        losses=row.get('losses',0) if 0<=loss_age<TTL else 0
        air=evidence['count'] if evidence else 0
        if not (losses or air):
            continue
        at=max(row.get('seconds',-1) if losses else -1,
               evidence['last'] if air else -1)
        priority=(min(air,8)*8*(1-air_age/TTL) if air else 0)
        priority+=(min(losses,12)*3*(1-loss_age/TTL) if losses else 0)
        posture=regions.get(enemy_regions25.region(key),{}).get('posture','new')
        priority+=enemy_regions25.importance(key)*.5+(8 if posture=='sustained' else 0)
        plan=state.get('commander',{})
        if plan.get('mode')=='defend' and plan['site']==key:
            priority+=20
        elif plan.get('probe')==key and not losses and air==1:
            priority*=.5
            posture='new'
        result.append(dict(site=key,seconds=at,losses=losses,air=air,
                           name=SITES[key]['name'],age=seconds-at,priority=round(priority,1),posture=posture))
    # Round-robin between active game regions, with greatest reported pressure first
    # within each region. One cluster cannot occupy the entire reaction list.
    activity=enemy_regions25.scores(state,seconds)
    groups={}
    for row in sorted(result,key=lambda r:(-r['priority'],-r['seconds'],int(r['site']))):
        groups.setdefault(enemy_regions25.region(row['site']),[]).append(row)
    cells=sorted(groups,key=lambda c:(-groups[c][0]['priority'],-activity.get(c,0),c))
    ordered=[]
    while cells and len(ordered)<LIMIT:
        for c in cells:
            if len(ordered)>=LIMIT:
                break
            ordered.append(groups[c].pop(0))
        cells=[c for c in cells if groups[c]]
    return ordered


def wire(rows):
    return '|'.join(f"{r['site']}:{r['seconds']}"+(":s" if r.get("posture")=="sustained" else "") for r in rows) or 'none'

