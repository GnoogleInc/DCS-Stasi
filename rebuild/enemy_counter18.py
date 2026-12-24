"""Persistent paid DCS counterattack requests and reversible field-site ownership."""
import territory06
import enemy_regions25
import enemy_intel13

SITES={str(s['id']):s for s in territory06.SITES}
ELIGIBLE={k for k,s in SITES.items() if s['owner']=='red'} | territory06.NEUTRAL_FIELDS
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
        if not INTERVAL<=at<=seconds or not isinstance(row,dict) or not {'site','status'}<=set(row)<={'site','status','kind','outcome','deployedAt','resolvedAt','support'} or ('outcome' in row and (row['status']!='spent' or row['outcome'] not in ('won','inconclusive','cancelled'))) or row['site'] not in ELIGIBLE or ('kind' in row and (row['kind']!='expand' or row['site'] not in EXPANSION)) or row['status'] not in ('pending','spent'):
            raise ValueError('Invalid Red counterattack record')
        if 'support' in row:
            s=row['support']
            if (not isinstance(s,dict) or set(s)!={'attempts','finished','returned'}
                    or type(s['attempts']) is not int or not 1<=s['attempts']<=2
                    or type(s['finished']) is not int or not at<=s['finished']<=seconds
                    or type(s['returned']) is not bool):
                raise ValueError('Invalid operation support history')
        if 'deployedAt' in row and (row['status']!='spent' or type(row['deployedAt']) is not int or not at<=row['deployedAt']<=seconds):
            raise ValueError('Invalid Red deployment clock')
        if 'resolvedAt' in row and ('outcome' not in row or type(row['resolvedAt']) is not int or not row.get('deployedAt',at)<=row['resolvedAt']<=seconds):
            raise ValueError('Invalid Red operation resolution clock')
        times.append(at)
    times.sort()
    if any(b-a<INTERVAL for a,b in zip(times,times[1:])):
        raise ValueError('Red counterattack purchase interval violated')
    return len(rows)*COST


def outcome_at(ident,row):
    # Older checkpoints lack a separate completion clock.
    return row.get('resolvedAt',row.get('deployedAt',int(ident)))

def procure(state,seconds,territory,config,reserve_percent):
    rows={k:v.copy() for k,v in state.get('counterattacks',{}).items()}
    validate(rows,seconds)
    if seconds<INTERVAL or len(rows)>=MAX_RECORDS or (rows and seconds-max(map(int,rows))<INTERVAL):
        return state
    plan=state.get('commander',{})
    if plan.get('mode')=='recover':
        return state
    active_sites={r['site'] for r in rows.values() if r['status']=='pending' or 'outcome' not in r}
    if plan and plan['mode']=='defend':
        return state
    floor=max(config.get('cash_reserve',0),config['starting_cash']*reserve_percent//100)
    if state['cash']-COST<floor:
        return state
    intel=enemy_intel13.fresh(state.get('intel',{}),seconds)
    # Reclaim previously owned objectives first, subject to the existing
    # campaign cooldown and observed-strength policy.
    options=[k for k in ELIGIBLE if territory[k] in ('blue','neutral') and k in state.get('observations',{})]
    attempts={k:[outcome_at(i,r) for i,r in rows.items() if r['site']==k] for k in ELIGIBLE}
    # Do not permanently blacklist a site after a failed game objective.
    # Recent verified failed outcomes weigh more, and repeated failures
    # increase the retry interval rather than wasting every available team.
    penalties={k:sum((4 if r.get('outcome')=='cancelled' else 12 if r.get('outcome')=='inconclusive' else 0)
                     *max(0,1-(seconds-outcome_at(i,r))/7200)
                     for i,r in rows.items() if r['site']==k) for k in ELIGIBLE}
    def ready(k):
        if k in active_sites:
            return False
        recent_failures=sum(r['site']==k and r.get('outcome')=='inconclusive' and seconds-outcome_at(i,r)<7200 for i,r in rows.items())
        return seconds-max(attempts[k],default=-3600)>=1800+min(2,recent_failures)*900
    options=[k for k in options if ready(k)
             and intel.get(k,{}).get('ground',0)<8 and intel.get(k,{}).get('airDefence',0)==0]
    if options:
        def score(k):
            age=seconds-state['observations'][k]['seconds']
            report=intel.get(k,{})
            return (enemy_regions25.importance(k)+20*max(0,1-age/1800)
                    +(35 if plan.get('site')==k else 0)-penalties[k]-report.get('ground',0)*3-report.get('airDefence',0)*8)
        site=min(options,key=lambda k:(-score(k),int(k)))
        rows[str(seconds)]=dict(site=site,status='pending')
    else:
        # Select an actual neutral game objective adjacent to existing Red
        # territory. No player census is used; fresh hostile observations
        # postpone expansion until another opportunity.
        if plan and plan['mode']!='expand':
            return state
        if not enemy_regions25.strategic_posture(state,seconds,floor)['expansion']:
            return state
        owned=[k for k,v in territory.items() if v=='red']
        if not owned:
            return state
        candidates=[]
        activity=enemy_regions25.scores(state,seconds)
        for k in EXPANSION:
            if territory[k]!='neutral' or not ready(k):
                continue
            report=intel.get(k,{})
            if report.get('ground',0) or report.get('airDefence',0):
                continue
            distance=min(enemy_regions25.nearby(k,r) for r in owned)**.5
            if distance>100000:
                continue
            score=enemy_regions25.importance(k)+activity.get(enemy_regions25.region(k),0)*.25-distance/5000-penalties[k]
            if plan.get('site')==k:
                score+=35
            candidates.append((-score,int(k),k))
        if not candidates:
            return state
        site=min(candidates)[2]
        rows[str(seconds)]=dict(site=site,status='pending',kind='expand')
    return dict(state,cash=state['cash']-COST,counterattacks=rows)


def wire(rows,intel=None,seconds=None):
    remembered=enemy_intel13.fresh(intel or {},seconds) if seconds is not None else {}
    parts=[]
    for i,r in sorted(rows.items(),key=lambda item:int(item[0])):
        token=f"{i}:{r['site']}:{'p' if r['status']=='pending' else 's'}"+(':e' if r.get('kind')=='expand' else '')
        if r['status']=='pending':
            report=remembered.get(r['site'],{})
            if report.get('airDefence',0) or report.get('ground',0)>=8:
                token+=':h'
            elif report.get('ground',0):
                token+=':g'
            if 'support' in r:
                s=r['support']
                token+=f":a:{s['attempts']}:{s['finished']}:{int(s['returned'])}"
        parts.append(token)
    return '|'.join(parts) or 'none'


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
            if len(fields)==5 and fields[1]=='a':
                if (ident not in result or ident in seen
                        or fields[2] not in ('1','2') or not fields[3].isascii()
                        or not fields[3].isdigit() or fields[4] not in ('0','1')):
                    raise ValueError('Invalid support receipt')
                seen.add(ident)
                incoming=dict(attempts=int(fields[2]),finished=int(fields[3]),returned=fields[4]=='1')
                if result[ident]['status']=='spent':
                    # A late report cannot reopen a cancelled or resolved order.
                    continue
                old=result[ident].get('support')
                if old and incoming!=old and (incoming['attempts']<=old['attempts'] or incoming['finished']<old['finished']):
                    raise ValueError('Regressed support receipt')
                result[ident]['support']=incoming
                continue
            if len(fields)>2 or ident not in result or ident in seen or (len(fields)==2 and fields[1] not in ('w','u')):
                raise ValueError('Unpaid or duplicate counterattack receipt')
            seen.add(ident)
            row=result[ident]
            was_pending=row['status']=='pending'
            row['status']='spent'
            if (len(fields)==1 and was_pending) or (len(fields)==2 and fields[1]=='w'):
                row.setdefault('deployedAt',row.get('resolvedAt',seconds))
            if len(fields)==2 and fields[1]=='w' and row.get('outcome')!='won':
                if (next_territory or territory)[row['site']]!='red':
                    raise ValueError('Red objective receipt without ownership')
                row['outcome']='won'
                row['resolvedAt']=seconds
            elif len(fields)==2 and fields[1]=='u' and row.get('outcome') not in ('won','inconclusive'):
                row['outcome']='inconclusive'
                row['resolvedAt']=seconds
    # A pending purchase cannot dispatch after its objective changes hands.
    for row in result.values():
        if row['status']=='pending' and territory[row['site']] not in (('neutral',) if row.get('kind')=='expand' else ('blue','neutral')):
            row['status']='spent'
            row['outcome']='cancelled'
            row['resolvedAt']=seconds
    for row in result.values():
        if row['status']=='spent' and 'outcome' not in row and 'deployedAt' in row and seconds-row['deployedAt']>=1800:
            row['outcome']='inconclusive'
            row['resolvedAt']=seconds
    validate(result,seconds)
    return result


def validate_reversion(previous,territory,rows,losses=None):
    # Native controlling ground units may capture or abandon any field.
    # Paid requests account for the delivered teams, not all ownership changes.
    territory06.validate(territory)
    if losses is not None:
        territory06.validate_losses(losses)
    return territory

def validate_ownership(territory,rows,losses):
    territory06.validate(territory)
    territory06.validate_losses(losses)

def summary(rows,territory):
    return [dict(id=i,site=r['site'],name=SITES[r['site']]['name'],cost=COST,support=r.get('support'),kind=r.get('kind','recapture'),resolvedAt=r.get('resolvedAt'),
                 status=('Expanded' if r.get('kind')=='expand' else 'Recaptured') if r.get('outcome')=='won' else 'Cancelled' if r.get('outcome')=='cancelled' else 'Inconclusive' if r.get('outcome')=='inconclusive' else 'Awaiting transport' if r['status']=='pending' else 'Force deployed / result unknown')
            for i,r in sorted(rows.items(),key=lambda item:-int(item[0]))[:30]]



def outcome_summary(rows):
    return {kind:sum(r.get('outcome')==kind for r in rows.values()) for kind in ('won','inconclusive','cancelled')}
