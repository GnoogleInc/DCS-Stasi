"""Game-only reactive air sortie queue from verified own-site losses."""
import territory06
import enemy_regions25

TTL=900
LIMIT=8
SITES={str(s['id']):s for s in territory06.SITES}


def queue(state,territory,seconds):
    if seconds is None:
        return []
    result=[]
    for key,row in state.get('observations',{}).items():
        if key not in SITES or territory.get(key)!='red':
            continue
        age=seconds-row['seconds']
        if 0<=age<TTL:
            result.append(dict(site=key,seconds=row['seconds'],losses=row['losses'],
                               name=SITES[key]['name'],age=age))
    # Round-robin between active game regions, with freshest report first
    # within each region. One cluster cannot occupy the entire reaction list.
    activity=enemy_regions25.scores(state,seconds)
    groups={}
    for row in sorted(result,key=lambda r:(-r['seconds'],-r['losses'],int(r['site']))):
        groups.setdefault(enemy_regions25.region(row['site']),[]).append(row)
    cells=sorted(groups,key=lambda c:(-groups[c][0]['seconds'],-activity.get(c,0),c))
    ordered=[]
    while cells and len(ordered)<LIMIT:
        for c in cells:
            if len(ordered)>=LIMIT:
                break
            ordered.append(groups[c].pop(0))
        cells=[c for c in cells if groups[c]]
    return ordered


def wire(rows):
    return '|'.join(f"{r['site']}:{r['seconds']}" for r in rows) or 'none'
