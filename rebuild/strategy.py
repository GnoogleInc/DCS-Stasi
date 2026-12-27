"""Persistent Red campaign priorities. All times use the saved mission clock."""
import native_campaign as native
from collections import Counter
import enemy_regions25 as regions
import enemy_intel13 as intel
import territory06

SITES = regions.SITES
MODES = ('recover', 'defend', 'reclaim', 'expand', 'observe')
MEMORY = 4 * 3600
REVIEW = 60
TERM = 900
MAX_EVENTS = 192
MAX_HISTORY = 12
REASONS = {
    'regroup': 'Air losses triggered a recovery period',
    'funds': 'Protect the remaining reserve after setbacks',
    'damage': 'Recent confirmed damage at a friendly site',
    'presence': 'Persistent or multiple contacts at a friendly site',
    'paid': 'Support an existing paid ground operation',
    'lost': 'Review a previously defended site for recapture',
    'quiet': 'Extend control from the current frontier',
    'watch': 'Recheck a reported contact before committing more forces',
    'pressure': 'Confirmed opposition at a campaign objective',
    'reserve': 'Maintain coverage and rebuild readiness',
}


def validate(plan, now):
    def require(ok):
        if not ok:
            raise ValueError('Invalid Red commander checkpoint')
    def clock(n, end=now):
        return type(n) is int and 0 <= n <= end
    def site(k):
        return isinstance(k, str) and (not k or k in SITES)
    require(isinstance(plan, dict) and set(plan) == {
        'mode','site','reason','since','review','until','prediction','confidence',
        'events','history','probe','avoid','priority'})
    require(plan['mode'] in MODES and isinstance(plan['reason'], str) and plan['reason'] in REASONS)
    require(all(site(plan[k]) for k in ('site','prediction','probe','avoid')))
    require(clock(plan['since']) and clock(plan['review'], now+REVIEW)
            and clock(plan['until'], now+TERM) and plan['since'] <= plan['review'] <= plan['until'])
    require(clock(plan['confidence'], 100) and bool(plan['prediction']) == bool(plan['confidence']))
    require(plan['priority'] in ('air','reinforce','ground','survey'))
    events = plan['events']
    require(isinstance(events, list) and len(events) <= MAX_EVENTS)
    for e in events:
        require(isinstance(e, dict) and set(e) == {'site','first','last','kind'})
        require(site(e['site']) and e['site'] and e['kind'] in ('air','presence','damage'))
        require(clock(e['first']) and clock(e['last']) and e['first'] <= e['last'])
    history = plan['history']
    require(isinstance(history, list) and len(history) <= MAX_HISTORY)
    for row in history:
        require(isinstance(row,dict) and set(row)=={'mode','site','at','result'})
        require(clock(row['at']) and site(row['site']) and row['mode'] in MODES
                and row['result'] in ('secured','lost','held','setback','replaced','reviewed','recovered'))
    return plan


def remember(events, state, now):
    # Merge repeated checkpoint samples into episodes. A brief aircraft
    # sighting alone can never become a confirmed loss.
    rows = [e.copy() for e in events if now-e['last'] < MEMORY]
    latest = {e['site']: e for e in rows}
    reports = []
    for k, row in state.get('observations', {}).items():
        reports.append((row['seconds'], k, 'damage'))
    for k, row in state.get('intel', {}).items():
        for kind in intel.CLASSES:
            item = intel.contact(row, now, kind, 900)
            if item:
                label = 'air' if kind=='air' and item['count']==1 else 'presence'
                reports.append((item['last'], k, label))
    for at,k,kind in sorted(reports):
        if not 0 <= now-at < 900:
            continue
        e = latest.get(k)
        if not e or at-e['last'] >= 600:
            e = dict(site=k, first=at, last=at, kind=kind)
            rows.append(e)
            latest[k] = e
        if at < e['first']:
            continue
        e['last'] = max(e['last'], at)
        if kind=='damage' or (e['kind']=='air' and (kind=='presence' or e['last']-e['first']>=120)):
            e['kind'] = 'damage' if kind=='damage' else 'presence'
    return sorted(rows,key=lambda e:(e['last'],e['site']))[-MAX_EVENTS:]


def forecast(events, now):
    if native.lib and len(events)<=MAX_EVENTS and type(now) is int and 0<=now<2**53 and all(
            type(e[k]) is int and 0<=e[k]<2**53 for e in events for k in ('first','last')):
        return native.prediction(events,now)
    # Learn repeated site transitions. Simultaneous reports have no ordering.
    seq = sorted((e for e in events if e['kind']!='air'), key=lambda e:e['first'])
    if not seq or now-seq[-1]['last'] >= 900:
        return '', 0
    source = seq[-1]['site']
    counts = Counter()
    times = Counter(e['first'] for e in seq)
    for a,b in zip(seq,seq[1:]):
        if (a['site']==source and b['site']!=source and times[a['first']]==times[b['first']]==1
                and 0 < b['first']-a['first'] <= 1800):
            counts[b['site']] += 1
    if counts and times[seq[-1]['first']]==1:
        target, n = counts.most_common(1)[0]
        if n>=2 and n*2>sum(counts.values()):
            return target, min(90,100*n//(sum(counts.values())+1))
    return '', 0


def failures(state, now):
    return Counter(r['site'] for r in state.get('counterattacks',{}).values()
                   if r.get('outcome')=='inconclusive' and now-r.get('resolvedAt',r.get('deployedAt',0))<7200)


def decide(state, territory, now, floor, regroup=0):
    old = state.get('commander', {})
    events = remember(old.get('events', []), state, now)
    history = old.get('history', [])
    prediction, confidence = forecast(events, now)
    latest = {e['site']:e for e in events if now-e['last']<900}
    # A continuing contact cannot refresh the timestamp of an old casualty.
    for k,e in list(latest.items()):
        if e['kind']=='damage' and now-state.get('observations',{}).get(k,{}).get('seconds',-900)>=900:
            latest[k]=dict(e,kind='presence')
    probes = Counter(e['site'] for e in events if e['kind']=='air' and now-e['last']>=600)
    failed = failures(state, now)
    def strongest(counts):
        return min(counts,key=lambda k:(-counts[k],int(k)),default='')
    probe = strongest({
        k:n for k,n in probes.items() if n>=2 and k in latest and latest[k]['kind']=='air'})
    avoid = strongest(failed)
    owned = {k for k,v in territory.items() if v=='red'}
    def rank(k):
        e = latest[k]
        return (-(45 if e['kind']=='damage' else 0)-regions.importance(k)
                + (now-e['last'])/30, int(k))
    threats = sorted((k for k,e in latest.items() if k in owned and e['kind']!='air'), key=rank)
    operations = state.get('counterattacks', {})
    pending = [r['site'] for _,r in sorted(operations.items(),key=lambda x:int(x[0]))
               if 'outcome' not in r and r['site'] not in owned]
    current = old.get('site','')
    mode = old.get('mode')
    result = None
    if mode in ('reclaim','expand') and current in owned:
        result = 'secured'
    elif mode=='defend' and current not in owned:
        result = 'lost'
    elif mode in ('reclaim','expand') and any(
            r['site']==current and r.get('outcome') in ('inconclusive','cancelled')
            and r.get('resolvedAt',int(i))>old['since'] for i,r in operations.items()):
        result = 'setback'
    crisis = regroup>now or regions.strategic_posture(state,now,floor)['mode']=='recovery'
    if mode=='recover' and not crisis:
        result = 'recovered'
    emergency = threats and latest[threats[0]]['kind']=='damage' and mode!='defend'
    changes = dict(events=events, prediction=prediction, confidence=confidence, probe=probe, avoid=avoid)
    funded_change = pending and mode in ('expand','reclaim','observe') and (
        current not in pending or old.get('reason')!='paid')
    # New confirmed opposition is actionable before the next periodic review.
    reports=intel.fresh(state.get('intel',{}),now)
    contacts=[k for k,r in reports.items() if k not in owned and k in SITES and r['ground']]
    focus=max(contacts,key=lambda k:(regions.importance(k)+min(10,reports[k]['ground'])
              +12*bool(reports[k]['airDefence'])+8*(k==prediction),reports[k]['seconds'],-int(k)),default='')
    emergency=emergency or (focus and mode=='observe' and current!=focus)
    # Revisit urgent paid work when a fresh report changes its requirements.
    def support(k):
        report=reports.get(k,{})
        if report.get('airDefence') or report.get('ground'):
            return 'air'
        if k==avoid and not report:
            return 'survey'
        return 'ground'
    if current in pending and old.get('priority')!=support(current):
        funded_change=True
    if old and not result and now<old['review'] and not (crisis and mode!='recover') and not emergency and not funded_change:
        return dict(old, **changes)

    lost = [k for k in state.get('observations',{}) if k not in owned and not failed[k]
            and now-state['observations'][k]['seconds']<MEMORY]
    if crisis:
        chosen = 'recover', (threats or [''])[0], 'regroup' if regroup>now else 'funds', 'air'
    elif threats:
        target = threats[0]
        chosen = 'defend', target, latest[target]['kind'], 'reinforce'
    elif pending:
        target = pending[0]
        expansion = any(r.get('kind')=='expand' and r['site']==target and 'outcome' not in r for r in operations.values())
        chosen = 'expand' if expansion else 'reclaim', target, 'paid', support(target)
    elif lost:
        target = min(lost,key=lambda k:(-regions.importance(k),-state['observations'][k]['seconds'],int(k)))
        chosen = 'reclaim', target, 'lost', 'ground'
    elif focus:
        chosen = 'observe', focus, 'pressure', 'air'
    elif latest:
        target = min(latest,key=lambda k:(k==probe,rank(k)))
        chosen = 'observe', target, 'watch', 'survey'
    else:
        # Choose survey candidates from the opening map and Red's own holdings.
        # Ground purchase eligibility is checked separately by the mission.
        options = []
        if owned and state['cash']>=floor+10000:
            activity=regions.scores(state,now)
            blocked={r['site'] for i,r in operations.items() if now-int(i)<1800}
            candidates=territory06.NEUTRAL_FIELDS-owned-blocked
            for k,score in regions.frontier_scores(candidates,owned,activity).items():
                if failed[k]:
                    continue
                if reports.get(k,{}).get('ground'):
                    continue
                options.append((-score,int(k),k))
        chosen = ('expand',min(options)[2],'quiet','ground') if options else ('observe','','reserve','survey')
    new_mode, target, reason, priority = chosen
    same = (mode,current)==(new_mode,target)
    if old and not result and now<old['until'] and not crisis:
        # Keep a funded objective through short distractions and quiet intervals.
        if mode in ('expand','reclaim') and current in pending and not threats:
            return dict(old,review=min(now+REVIEW,old['until']),reason='paid',priority=support(current),**changes)
        if mode=='defend' and current in threats and now-old['since']<600:
            return dict(old,review=min(now+REVIEW,old['until']),**changes)
    renew = not same or result is not None or now>=old.get('until',0)
    if old and renew:
        if not result:
            result = ('held' if mode=='defend' and current in owned and current not in threats
                      else 'reviewed' if now>=old['until'] else 'replaced')
        history = (history+[dict(mode=mode,site=current,at=now,result=result)])[-MAX_HISTORY:]
    since = now if renew else old['since']
    return dict(mode=new_mode,site=target,reason=reason,priority=priority,since=since,
                until=since+TERM,review=min(now+REVIEW,since+TERM),history=history,**changes)


def wire(plan):
    return '~P:'+':'.join(str(x or 0) for x in (plan['site'],plan['prediction'],plan['probe'],plan['avoid'],plan['mode'],plan['until']))


def summary(plan):
    if not plan:
        return None
    def name(k):
        return SITES[k]['name'] if k else ''
    return dict(mode=plan['mode'],site=name(plan['site']),reason=REASONS[plan['reason']],
                priority=plan['priority'],since=plan['since'],review=plan['review'],until=plan['until'],
                prediction=name(plan['prediction']),confidence=plan['confidence'],probe=name(plan['probe']),
                avoid=name(plan['avoid']),episodes=len(plan['events']),
                history=[dict(row,site=name(row['site'])) for row in reversed(plan['history'][-5:])])
