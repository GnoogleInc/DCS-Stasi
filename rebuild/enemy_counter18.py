"""Persistent paid DCS counterattack requests and reversible field-site ownership."""
import territory06
import enemy_regions25
import enemy_intel13

SITES={str(s['id']):s for s in territory06.SITES}
ELIGIBLE={k for k,s in SITES.items() if s['owner']=='red' and s['kind']!='airbase'} | territory06.NEUTRAL_FIELDS
EXPANSION=territory06.NEUTRAL_FIELDS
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
        if not INTERVAL<=at<=seconds or not isinstance(row,dict) or not {'site','status'}<=set(row)<={'site','status','kind','outcome'} or ('outcome' in row and (row['status']!='spent' or row['outcome'] not in ('won','inconclusive','cancelled'))) or row['site'] not in ELIGIBLE or ('kind' in row and (row['kind']!='expand' or row['site'] not in EXPANSION)) or row['status'] not in ('pending','spent'):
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
    intel=enemy_intel13.fresh(state.get('intel',{}),seconds)
    # Reclaim previously owned objectives first, subject to the existing
    # campaign cooldown and observed-strength policy.
    options=[k for k in ELIGIBLE if territory[k]=='blue' and k in state.get('observations',{})]
    attempts={k:[int(i) for i,r in rows.items() if r['site']==k] for k in ELIGIBLE}
    penalties={k:sum(0 if r.get('outcome')=='won' else 4 if r.get('outcome')=='cancelled' else 12 for r in rows.values() if r['site']==k) for k in ELIGIBLE}
    options=[k for k in options if seconds-max(attempts[k],default=-1800)>=1800
             and intel.get(k,{}).get('ground',0)<8 and intel.get(k,{}).get('airDefence',0)<2]
    if options:
        def score(k):
            age=seconds-state['observations'][k]['seconds']
            report=intel.get(k,{})
            return (enemy_regions25.importance(k)+20*max(0,1-age/1800)
                    -penalties[k]-report.get('ground',0)*3-report.get('airDefence',0)*8)
        site=min(options,key=lambda k:(-score(k),int(k)))
        rows[str(seconds)]=dict(site=site,status='pending')
    else:
        # Select an actual neutral game objective adjacent to existing Red
        # territory. No player census is used; fresh hostile observations
        # postpone expansion until another opportunity.
        owned=[k for k,v in territory.items() if v=='red']
        if not owned:
            return state
        candidates=[]
        activity=enemy_regions25.scores(state,seconds)
        for k in EXPANSION:
            if territory[k]!='neutral' or seconds-max(attempts[k],default=-1800)<1800:
                continue
            report=intel.get(k,{})
            if report.get('ground',0) or report.get('airDefence',0):
                continue
            distance=min(enemy_regions25.nearby(k,r) for r in owned)**.5
            if distance>100000:
                continue
            score=enemy_regions25.importance(k)+activity.get(enemy_regions25.region(k),0)*.25-distance/5000-penalties[k]
            candidates.append((-score,int(k),k))
        if not candidates:
            return state
        site=min(candidates)[2]
        rows[str(seconds)]=dict(site=site,status='pending',kind='expand')
    return dict(state,cash=state['cash']-COST,counterattacks=rows)


def wire(rows):
    return '|'.join(f"{i}:{r['site']}:{'p' if r['status']=='pending' else 's'}"+(':e' if r.get('kind')=='expand' else '') for i,r in sorted(rows.items(),key=lambda item:int(item[0]))) or 'none'


def split(raw):
    if raw is None or raw.count('~')<4:
        return raw,None
    if raw.count('~')!=4:
        raise ValueError('Invalid counterattack checkpoint')
    return tuple(raw.rsplit('~',1))


def confirm(rows,raw,seconds,territory,*,next_territory=None):
    result={k:v.copy() for k,v in rows.items()}
    if raw is not None and raw!='none':
        seen=set()
        for token in raw.split('|'):
            fields=token.split(':')
            ident=fields[0]
            if len(fields)>2 or ident not in result or ident in seen or (len(fields)==2 and fields[1] not in ('w','u')):
                raise ValueError('Unpaid or duplicate counterattack receipt')
            seen.add(ident)
            row=result[ident]
            row['status']='spent'
            if len(fields)==2 and fields[1]=='w' and row.get('outcome')!='won':
                if (next_territory or territory)[row['site']]!='red':
                    raise ValueError('Red objective receipt without ownership')
                row['outcome']='won'
            elif len(fields)==2 and fields[1]=='u' and row.get('outcome')!='won':
                row['outcome']='inconclusive'
    # A pending purchase cannot dispatch after its objective changes hands.
    for row in result.values():
        if row['status']=='pending' and territory[row['site']]!=('neutral' if row.get('kind')=='expand' else 'blue'):
            row['status']='spent'
            row['outcome']='cancelled'
    validate(result,seconds)
    return result


def validate_reversion(previous,territory,rows,losses=None):
    paid_recap={r['site'] for r in rows.values() if r['status']=='spent' and r.get('kind')!='expand'}
    paid_expand={r['site'] for r in rows.values() if r['status']=='spent' and r.get('kind')=='expand'}
    lost=set(losses) if losses is not None else None
    for k,old in previous.items():
        new=territory[k]
        if lost is not None and old=='red' and new=='blue' and k in EXPANSION and any(f'{k}:{i}' not in lost for i in range(1,territory06.EXPANSION_SLOTS+1)):
            raise ValueError('Captured expansion site retains Red defenders')
        if old=='blue' and new!='blue' and (new!='red' or k not in ELIGIBLE & paid_recap):
            raise ValueError('Blue territory reverted without a supported paid counterattack')
        if old=='neutral' and new=='red' and k not in paid_expand:
            raise ValueError('Neutral territory gained without a paid expansion')
        if new=='neutral' and old!='neutral':
            raise ValueError('Owned site cannot revert to neutral')
    return territory


def validate_ownership(territory,rows,losses):
    paid={r['site'] for r in rows.values() if r.get('kind')=='expand' and r['status']=='spent'}
    expanded={k for k in EXPANSION if territory[k]=='red'} | ({token.split(':')[0] for token in losses}&EXPANSION)
    if not expanded<=paid:
        raise ValueError('Expanded territory or garrison without a paid team')


def summary(rows,territory):
    return [dict(id=i,site=r['site'],name=SITES[r['site']]['name'],cost=COST,kind=r.get('kind','recapture'),
                 status=('Expanded' if r.get('kind')=='expand' else 'Recaptured') if r.get('outcome')=='won' else 'Cancelled' if r.get('outcome')=='cancelled' else 'Inconclusive' if r.get('outcome')=='inconclusive' else 'Awaiting transport' if r['status']=='pending' else 'Force deployed / result unknown')
            for i,r in sorted(rows.items(),key=lambda item:-int(item[0]))[:30]]
