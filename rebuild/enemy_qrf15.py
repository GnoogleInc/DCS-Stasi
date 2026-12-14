"""Game-only reactive air sortie queue from verified own-site losses."""
import territory06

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
    return sorted(result,key=lambda r:(-r['seconds'],-r['losses'],int(r['site'])))[:LIMIT]


def wire(rows):
    return '|'.join(f"{r['site']}:{r['seconds']}" for r in rows) or 'none'
