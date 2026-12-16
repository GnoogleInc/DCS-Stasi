"""Persistent paid DCS counterattack requests and reversible field-site ownership."""
import territory06
import enemy_regions25
import enemy_intel13

SITES={str(s['id']):s for s in territory06.SITES}
ELIGIBLE={k for k,s in SITES.items() if s['owner']=='red' and s['kind']!='airbase'}
COST=10000
INTERVAL=900
MAX_RECORDS=512


def validate(rows,seconds):
    if not isinstance(rows,dict) or len(rows)>MAX_RECORDS:
        raise ValueError('Invalid Red counterattack ledger')
    times=[]
    for ident,row in rows.items():
        if not isinstance(ident,str) or not ident.isascii() or not ident.isdecimal() or len(ident)>9 or str(int(ident))!=ident:
            raise ValueError('Invalid Red counterattack identity')
        at=int(ident)
        if not INTERVAL<=at<=seconds or not isinstance(row,dict) or set(row)!={'site','status'} or row['site'] not in ELIGIBLE or row['status'] not in ('pending','spent'):
            raise ValueError('Invalid Red counterattack record')
        times.append(at)
    times.sort()
    if any(b-a<INTERVAL for a,b in zip(times,times[1:])):
        raise ValueError('Red counterattack purchase interval violated')
    return len(rows)*COST


def procure(state,seconds,territory,config,reserve_percent):
    rows={k:v.copy() for k,v in state.get('counterattacks',{}).items()}
    validate(rows,seconds)
    if seconds<INTERVAL or len(rows)>=MAX_RECORDS or (rows and seconds-max(map(int,rows))<INTERVAL):
        return state
    if any(r['status']=='pending' for r in rows.values()):
        return state
    floor=max(config.get('cash_reserve',0),config['starting_cash']*reserve_percent//100)
    if state['cash']-COST<floor:
        return state
    # Only formerly owned field sites with confirmed loss reports.
    options=[k for k in ELIGIBLE if territory[k]=='blue' and k in state.get('observations',{})]
    if not options:
        return state
    intel=enemy_intel13.fresh(state.get('intel',{}),seconds)
    attempts={k:[int(i) for i,r in rows.items() if r['site']==k] for k in options}
    # Repeated failed game objectives are not retried immediately. A fresh
    # strong hostile presence makes the AI wait for another opportunity.
    options=[k for k in options if seconds-max(attempts[k],default=-1800)>=1800
             and intel.get(k,{}).get('ground',0)<8
             and intel.get(k,{}).get('airDefence',0)<2]
    if not options:
        return state
    def score(k):
        age=seconds-state['observations'][k]['seconds']
        report=intel.get(k,{})
        return (enemy_regions25.importance(k)+20*max(0,1-age/1800)
                -len(attempts[k])*12-report.get('ground',0)*3
                -report.get('airDefence',0)*8)
    site=min(options,key=lambda k:(-score(k),int(k)))
    rows[str(seconds)]=dict(site=site,status='pending')
    return dict(state,cash=state['cash']-COST,counterattacks=rows)


def wire(rows):
    return '|'.join(f"{i}:{r['site']}:{'p' if r['status']=='pending' else 's'}" for i,r in sorted(rows.items(),key=lambda item:int(item[0]))) or 'none'


def split(raw):
    if raw is None or raw.count('~')<4:
        return raw,None
    if raw.count('~')!=4:
        raise ValueError('Invalid counterattack checkpoint')
    return tuple(raw.rsplit('~',1))


def confirm(rows,raw,seconds,territory):
    result={k:v.copy() for k,v in rows.items()}
    if raw is not None and raw!='none':
        seen=set()
        for ident in raw.split('|'):
            if ident not in result or ident in seen:
                raise ValueError('Unpaid or duplicate counterattack receipt')
            seen.add(ident)
            result[ident]['status']='spent'
    # Requests whose site already changed hands cannot dispatch again.
    for row in result.values():
        if territory[row['site']]!='blue':
            row['status']='spent'
    validate(result,seconds)
    return result


def validate_reversion(previous,territory,rows):
    reverted=set(territory06.captured_ids(previous))-set(territory06.captured_ids(territory))
    paid={r['site'] for r in rows.values() if r['status']=='spent'}
    if not reverted<=ELIGIBLE & paid:
        raise ValueError('Blue territory reverted without a supported paid counterattack')
    return territory


def summary(rows,territory):
    return [dict(id=i,site=r['site'],name=SITES[r['site']]['name'],cost=COST,
                 status='Recaptured' if territory[r['site']]=='red' else 'Awaiting transport' if r['status']=='pending' else 'Force deployed / request spent')
            for i,r in sorted(rows.items(),key=lambda item:-int(item[0]))[:30]]
