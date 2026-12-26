"""Red strategic foundation. Only verified checkpoint events enter intelligence.

Treasury and reserve decisions feed the bounded native DCS dispatcher.
Unsupported aircraft models remain reserve-only.
"""
import hashlib
import strategy
import math
import economy05
import enemy07
import enemy_ammo08
import enemy_intel13
import enemy_tracks
import enemy_qrf15
import enemy_upgrade16
import enemy_counter18
import enemy_regions25
import enemy_loadout09
import territory06

SITES = {str(s['id']): s for s in territory06.SITES}
RED = {key for key, s in SITES.items() if s['owner'] == 'red'} | territory06.NEUTRAL_FIELDS
SLOTS = territory06.GARRISON_SLOTS
PERIOD = economy05.PERIOD
LEGACY_FIELDS = {'earned', 'carry', 'cash', 'observations'}
FIELDS = LEGACY_FIELDS | {'airframes'}
BUY_INTERVAL = 60
# Campaign balancing only. These are existing shared-market model IDs.
# One configurable list. Use all supported cohorts from the opening turn.
TIERS = ((0, 'Full readiness', {'fighter': ('MiG-21Bis', 'MiG-29A', 'MiG-29S', 'Su-27', 'J-11A'),
    'strike': ('L-39ZA', 'Su-25', 'Su-25T'), 'transport': ('Mi-8MT',),
    'bomber': ('Tu-95MS', 'Tu-160'), 'recon': ('RQ-1A Predator', 'MQ-9 Reaper'), 'awacs': ('A-50',)}),)
ROLE_SEQUENCE = ('transport', 'fighter', 'strike', 'attack helicopter', 'bomber')
AIRBASES = {key for key, site in SITES.items() if site['kind'] == 'airbase'
            and site['owner'] == 'red'}


UAV_MODELS=('RQ-1A Predator','MQ-9 Reaper','WingLoong-I')
ROLES = tuple(dict.fromkeys(ROLE_SEQUENCE))+('recon','awacs')
ROLE_MODELS = {
    'transport': ('Mi-8MT',),
    'fighter': ('J-11A', 'Su-27', 'MiG-29S', 'MiG-29A', 'MiG-21Bis'),
    'strike': ('Su-25T', 'Su-25', 'L-39ZA'),
    'attack helicopter': ('Ka-50', 'Mi-24P'),
    'bomber': ('Tu-95MS', 'Tu-160', 'Tu-22M3'),
    'recon': UAV_MODELS,
    'awacs': ('A-50',),
}
MIN_INTERVAL = 60
COMMITMENT = ((100, 100, 100),)
COMMITMENT_KEYS = ('advancedFighters', 'advancedWeapons', 'bombers')
ADVANCED_FIGHTERS = frozenset(('MiG-29A', 'MiG-29S', 'Su-27', 'J-11A'))
RESERVE_TARGETS = ((3, 12, 5, 0, 2, 2, 1),)
# Game balancing cohorts; model age is not a real-world performance ranking.
COHORTS = {
    'fighter': (('MiG-21Bis',), ('MiG-29A',), ('MiG-29S', 'Su-27', 'J-11A')),
    'strike': (('L-39ZA', 'Su-25'), ('Su-25T',)),
    'bomber': (('Tu-95MS',), ('Tu-160',)),
}


def cohort_weights(role, percent):
    if role=='fighter':
        return (100-percent, min(percent,100-percent), max(0,2*percent-100))
    return (100-percent,percent)



def default_settings():
    return dict(buyInterval=BUY_INTERVAL, reservePercent=25,
                tiers=[dict(threshold=0, commitment=dict(zip(COMMITMENT_KEYS, COMMITMENT[0])),
                            roles={role: dict(models=list(TIERS[0][2].get(role, ())),
                                             count=RESERVE_TARGETS[0][i])
                                   for i, role in enumerate(ROLES)})])


def opening_airframes(config):
    """Free initial inventory, with stable IDs distinct from paid purchases."""
    rows=[]
    bases=sorted(AIRBASES, key=int)
    supported={p['model'] for p in enemy_loadout09.PROFILES.values()}|set(UAV_MODELS)|{'Mi-8MT','A-50'}
    prices=config.get('aircraft_prices', {})
    for role, count in zip(ROLES, RESERVE_TARGETS[0]):
        pool=COHORTS[role][-1] if role in COHORTS else TIERS[0][2].get(role, ())
        models=[m for m in pool if m in supported and prices.get(m,0)>0]
        if not models:
            models=[m for m in TIERS[0][2].get(role, ()) if m in supported and prices.get(m,0)>0]
        if not models:
            continue
        for i in range(count):
            ident=len(rows)+1
            if role=='fighter':
                # Opening game flight packages share a home field and model.
                base=bases[(i//2)%min(8,len(bases))]
                model=models[(i//2)%len(models)]
            else:
                base=bases[(ident-1)%min(8,len(bases))]
                model=models[i%len(models)]
            rows.append(dict(at=ident,base=base,model=model,role=role,cost=0,tier=1,opening=True))
    return rows


def validate_settings(settings):
    if (not isinstance(settings, dict) or set(settings) != {'buyInterval', 'reservePercent', 'tiers'}
            or type(settings['buyInterval']) is not int or not MIN_INTERVAL <= settings['buyInterval'] <= 3600
            or type(settings['reservePercent']) is not int or not 0 <= settings['reservePercent'] <= 100
            or not isinstance(settings['tiers'], list) or len(settings['tiers']) != len(TIERS)):
        raise ValueError('Invalid enemy settings')
    previous = -1
    normalized = []
    for i, tier in enumerate(settings['tiers']):
        if (not isinstance(tier, dict) or set(tier) != {'threshold', 'roles', 'commitment'}
                or type(tier['threshold']) is not int or not previous < tier['threshold'] <= 200
                or (i == 0 and tier['threshold'] != 0)
                or not isinstance(tier['roles'], dict) or set(tier['roles']) != set(ROLES)):
            raise ValueError('Invalid enemy tier')
        previous = tier['threshold']
        commitment = tier['commitment']
        if (not isinstance(commitment, dict) or set(commitment) != set(COMMITMENT_KEYS)
                or any(type(n) is not int or not 0 <= n <= 100 for n in commitment.values())):
            raise ValueError('Invalid enemy commitment settings')
        normalized.append(dict(tier, commitment=commitment.copy()))
        total = 0
        for role, row in tier['roles'].items():
            if (not isinstance(row, dict) or set(row) != {'models', 'count'}
                    or type(row['count']) is not int or not 0 <= row['count'] <= 40
                    or not isinstance(row['models'], list)
                    or any(not isinstance(model, str) or model not in ROLE_MODELS[role] for model in row['models'])
                    or len(set(row['models'])) != len(row['models'])
                    or (row['count'] > 0 and not row['models'])):
                raise ValueError('Invalid enemy role')
            total += row['count']
        if total > 100:
            raise ValueError('Enemy reserve target exceeds 100')
    checked=dict(settings, tiers=normalized)
    return checked


def progression(territory, settings=None, *, seconds=0):
    territory06.validate(territory)
    captured = sum(owner == 'blue' and SITES[key]['owner'] != 'blue'
                   for key, owner in territory.items())
    settings = validate_settings(default_settings() if settings is None else settings)
    tiers = settings['tiers']
    index = max(i for i, tier in enumerate(tiers) if captured >= tier['threshold'])
    targets = {role: row['count'] for role, row in tiers[index]['roles'].items()}
    models = {role: tuple(row['models']) for role, row in tiers[index]['roles'].items()
              if row['models']}
    unlocked = {role: tuple(dict.fromkeys(model for tier in tiers[:index+1]
                                         for model in tier['roles'][role]['models']))
                for role in models}
    percent=territory06.modernization_percent(seconds)
    commitment={key:percent*value//100 for key,value in tiers[index]['commitment'].items()}
    return dict(tier=index+1, label=TIERS[index][1], captured=captured, modernizationPercent=percent,
                nextThreshold=tiers[index+1]['threshold'] if index+1 < len(tiers) else None,
                preferred=models, unlocked=unlocked, target=sum(targets.values()), targets=targets,
                commitment=commitment)


def validate_airframes(rows, config, seconds):
    if not isinstance(rows, list):
        raise ValueError('Invalid Red airframe ledger')
    total, previous = 0, -MIN_INTERVAL
    opening=opening_airframes(config)
    free_count=0
    for row in rows:
        if isinstance(row,dict) and row.get('opening') is True:
            if free_count>=len(opening) or previous!=-MIN_INTERVAL:
                raise ValueError('Invalid opening aircraft inventory')
            expected=opening[free_count]
            if {k:v for k,v in row.items() if k!='home'}!=expected or row.get('home',row['base']) not in AIRBASES:
                raise ValueError('Invalid opening aircraft record')
            free_count+=1
            continue
        if (not isinstance(row, dict)
                or set(row)-{'discount'} not in ({'at', 'base', 'model', 'role', 'cost', 'tier'}, {'at', 'base', 'model', 'role', 'cost', 'tier', 'home'})
                or type(row['at']) is not int or not 0 <= row['at'] <= seconds
                or row['at'] <= free_count or row['at'] - previous < MIN_INTERVAL or row['base'] not in AIRBASES or row.get('home',row['base']) not in AIRBASES
                or type(row['tier']) is not int or not 1 <= row['tier'] <= len(TIERS)):
            raise ValueError('Invalid Red airframe record')
        # Historical purchases are checked against the stable role catalogue,
        # never the currently edited tier or purchase interval.
        if (row['model'] not in ROLE_MODELS.get(row['role'], ())
                or type(row['cost']) is not int or row['cost'] <= 0
                or row['model'] not in config['aircraft_prices']
                or row['cost'] != economy05.discounted_price(config['aircraft_prices'][row['model']],row.get('discount',0))):
            raise ValueError('Invalid Red aircraft purchase')
        total += row['cost']
        previous = row['at']
    if free_count and free_count != len(opening):
        raise ValueError('Incomplete opening aircraft inventory')
    return total


def reserves(state, territory):
    # Stored airframes remain unavailable until their home returns to Red.
    return [dict(r,base=r.get('home',r['base'])) for r in state.get('airframes', []) if territory[r.get('home',r['base'])] == 'red'
            and state.get('operations',{}).get(str(r['at'])) not in ('l','h')]


def procure(state, seconds, territory, config, settings=None, *, regroup=False, blocked_bases=()):
    """Buy at most one unspawned reserve aircraft per decision interval.

    Purchases lock in the current factory price at dispatch. The
    dispatcher must subsequently verify DCS availability before using them.
    """
    settings = validate_settings(default_settings() if settings is None else settings)
    stage = progression(territory, settings, seconds=seconds)
    interval = settings['buyInterval']
    rows = state.get('airframes', [])
    paid=[r for r in rows if not r.get('opening')]
    if seconds<1 or (paid and seconds-paid[-1]['at']<interval) or (rows and rows[-1].get('opening') and seconds<=len(rows)):
        return state
    bases = sorted(key for key in AIRBASES if territory[key] == 'red' and key not in blocked_bases)
    if not bases:
        return state
    active = reserves(state, territory)
    targets = stage['targets'].copy()
    counts={r:sum(a['role']==r for a in active) for r in ROLES}
    reports=enemy_intel13.fresh(state.get('intel',{}),seconds)
    wants_sead=(not regroup and stage['modernizationPercent']>0 and targets['strike']>0
                and 'Su-25T' in stage['preferred'].get('strike',())
                and any(r['airDefence'] for r in reports.values())
                and not any(r['model']=='Su-25T' for r in active))
    # Preserve custom force limits. Under the default policy, allow one paid
    # specialist even if every regular strike slot is occupied by older types.
    specialist=wants_sead and counts['strike']==targets['strike'] and settings==default_settings()
    if specialist:
        targets['strike']+=1
    # A purchased extra specialist must not displace a lost fighter or transport.
    extra=int(settings==default_settings() and counts['strike']>targets['strike']
              and any(r['model']=='Su-25T' for r in active))
    if len(active)>=sum(targets.values())+extra:
        return state
    floor=max(config.get('cash_reserve',0),config['starting_cash']*settings['reservePercent']//100)
    discount=policy(config, territory)['factory_discount']
    def price_for(model):
        return economy05.discounted_price(config['aircraft_prices'][model],discount)
    budget=state['cash']-floor
    # Spend the configurable Red reserve only for the agreed exceptional
    # case: active hostile reports and no operational fighter left.
    # Explicitly disabled fighter procurement remains disabled.
    emergency=counts['fighter']==0 and bool(enemy_qrf15.queue(state,territory,seconds))
    def role_budget(role):
        return state['cash']-config.get('cash_reserve',0) if emergency and role=='fighter' else budget
    # First secure up to three affordable fighters for CAP and game QRF;
    # then secure one transport and fill the largest
    # proportional reserve shortfalls. Expensive or missing models must not
    # stall purchases of other affordable roles.
    priority=('fighter','transport','recon','awacs','strike','attack helicopter','bomber')
    if regroup:
        priority=('fighter','transport','recon','awacs')
    eligible=[r for r in priority if counts[r]<targets[r] and r in stage['preferred']]
    supported={p['model'] for p in enemy_loadout09.PROFILES.values()}
    live_models=supported|set(UAV_MODELS)|{'Mi-8MT','A-50'}
    def options(role):
        preferred=stage['preferred'][role]
        # Retain an already unlocked operational model as an option after
        # escalation; preserve explicitly customised tier model lists.
        if settings==default_settings():
            return tuple(dict.fromkeys(preferred+tuple(m for m in stage['unlocked'][role] if m in live_models)))
        return preferred
    def executable(role):
        return any(m in live_models and type(config.get('aircraft_prices',{}).get(m)) is int
                   and 0<price_for(m)<=role_budget(role) for m in options(role))
    # Adapt purchases to recent in-game evidence and outstanding work.
    active_observations=sum(0<=seconds-r['seconds']<1800 for r in state.get('observations',{}).values())
    air_pressure=sum(r['air'] for r in reports.values())
    ground_pressure=sum(r['ground'] for r in reports.values())
    deliveries=any(r['status']=='pending' for r in state.get('upgrades',{}).values()) or any(
        r['status']=='pending' for r in state.get('counterattacks',{}).values())
    demand={'fighter':min(.4,air_pressure*.05),'recon':min(.4,active_observations*.08),
            'transport':.3 if deliveries else 0,'strike':min(.3,ground_pressure*.025)}
    posture=enemy_regions25.strategic_posture(state,seconds,floor)['mode']
    if posture in ('defensive','recovery'):
        demand['fighter']+=.2
        demand['recon']+=.15
    elif posture in ('expansion','committed') and deliveries:
        demand['transport']+=.15
    plan=state.get('commander',{})
    focus=plan.get('site')
    if wants_sead:
        demand['strike']+=.3
    plan_priority=plan.get('priority')
    if plan_priority=='ground':
        demand['transport']+=.35
        if reports.get(focus,{}).get('ground') and not reports[focus].get('airDefence'):
            demand['strike']+=.2
    if plan_priority=='air' and reports.get(focus,{}).get('ground'):
        demand['strike']+=.45
        demand['recon']+=.2
    elif plan_priority in ('reinforce','air'):
        demand['fighter']+=.35
    if plan_priority=='survey' or plan.get('prediction') or plan.get('avoid'):
        demand['recon']+=.3
    eligible.sort(key=lambda r:(-1 if emergency and r=='fighter' and executable(r) else 0 if r=='fighter' and counts[r]<min(3,targets[r]) and executable(r) else
                                .5 if r=='transport' and counts[r]==0 and executable(r) else
                                1 if executable(r) else 2,counts[r]/targets[r]-demand.get(r,0),priority.index(r)))
    choice=None
    for role in eligible:
        models=('Su-25T',) if specialist and role=='strike' else options(role)
        affordable=[k for k in models if type(config.get('aircraft_prices',{}).get(k)) is int
                    and 0<price_for(k)<=role_budget(role)]
        affordable=[k for k in affordable if k in live_models]
        if not affordable:
            continue
        if role in COHORTS:
            # Fill the largest technology-cohort deficit. Old aircraft remain
            # in service; new purchases follow the advancing game clock.
            percent=stage['commitment']['advancedFighters'] if role=='fighter' else stage['modernizationPercent']
            weights=cohort_weights(role,percent)
            cohorts=COHORTS[role]
            eligible_cohorts=[i for i,group in enumerate(cohorts)
                              if weights[i]>0 and any(m in group for m in affordable)]
            if not eligible_cohorts:
                # Affordable older replacements remain possible after their
                # target share reaches zero, but future cohorts stay gated.
                unlocked=2 if role=='fighter' and percent>50 else 1 if percent>0 else 0
                eligible_cohorts=[i for i,group in enumerate(cohorts)
                                  if i<=unlocked and any(m in group for m in affordable)]
            if eligible_cohorts:
                def deficit(i):
                    existing=sum(a['model'] in cohorts[i] for a in active if a['role']==role)
                    return weights[i]*(counts[role]+1)-100*existing
                chosen=max(eligible_cohorts,key=deficit)
                if role=='strike' and wants_sead and 1 in eligible_cohorts and 'Su-25T' in affordable:
                    chosen=1
                affordable=[m for m in affordable if m in cohorts[chosen]]
            elif settings['tiers'][0]['roles'][role]['models']==default_settings()['tiers'][0]['roles'][role]['models']:
                # Default policy never purchases a not-yet-eligible generation.
                continue
        # Use verified simulator outcomes when selecting replacement models.
        # A small sample does not permanently rule out a type.
        operations=state.get('operations',{})
        def model_rank(model):
            history=[a for a in rows if a['model']==model]
            losses=sum(operations.get(str(a['at']))=='l' for a in history)
            holds=sum(operations.get(str(a['at']))=='h' for a in history)
            ids={str(a['at']) for a in history}
            results=[v for k,v in state.get('sortieResults',{}).get('totals',{}).items() if k.split(':')[0] in ids]
            # Actual sortie outcomes, not simply ownership or a contact count.
            # Keep the estimate smoothed so one bad flight cannot ban a type.
            returned=sum(v[0] for v in results)
            lost=max(losses,sum(v[1] for v in results))
            held=max(holds,sum(v[2] for v in results))
            aborted=sum(v[3] for v in results)
            penalty=(3*lost+4*held+1.5*aborted)/(3+returned+lost+held+aborted)+enemy07.duty_penalty(results)
            return (sum(a['model']==model for a in active)+penalty,models.index(model))
        model=min(affordable,key=model_rank)
        price=price_for(model)
        choice=(role,model,price)
        break
    if choice is None:
        return state
    role,model,price=choice
    # Concentrate reserve aircraft at up to eight operating bases before
    # spreading further; ammunition can then be pooled at their home fields.
    occupied={a['base'] for a in active}
    pool=([b for b in bases if b in occupied] or bases) if len(occupied)>=8 else bases
    activity=enemy_regions25.scores(state,seconds)
    # Prefer the campaign region among similarly stocked bases.
    if focus:
        cell=enemy_regions25.region(focus)
        activity[cell]=min(100,activity.get(cell,0)+65)
    base = min(pool, key=lambda key: enemy_regions25.base_rank(key,active,activity,role))
    purchase = dict(at=seconds, base=base, model=model, role=role,
                    cost=price, tier=stage['tier'], discount=discount)
    return dict(state, cash=state['cash']-price, airframes=rows+[purchase])


def policy(config, territory, *, calculate_policy=economy05.site_policy):
    territory06.validate(territory)
    return economy05.territory_yield(
        (s['kind'] for key, s in SITES.items() if territory[key] == 'red'),
        config['territory_rate'], calculate_policy)


def validate(state, config, seconds, losses):
    if (not isinstance(state, dict) or not LEGACY_FIELDS<=set(state)
            or not set(state)<=FIELDS | {'operations','ammo','adjustment','intel','upgrades','counterattacks','sortieResults','tracks','commander'}
            or ('airframes' not in state and set(state)!=LEGACY_FIELDS)):
        raise ValueError('Invalid Red treasury')
    earned, carry, cash = (state[k] for k in ('earned', 'carry', 'cash'))
    spent = validate_airframes(state.get('airframes', []), config, seconds)
    spent += enemy_ammo08.validate(state.get('ammo',enemy_ammo08.empty()),state.get('airframes',[]),config,seconds)
    spent += enemy_upgrade16.validate(state.get('upgrades',{}),seconds,losses)
    spent += enemy_counter18.validate(state.get('counterattacks',{}),seconds)
    adjustment=state.get('adjustment',0)
    if type(adjustment) is not int or not -10**12<adjustment<10**12:
        raise ValueError('Invalid Red treasury adjustment')
    enemy07.validate(state.get('operations',{}),state.get('airframes',[]))
    if 'commander' in state:
        strategy.validate(state['commander'],seconds)
    enemy07.validate_outcomes(state.get('sortieResults',{}),state.get('airframes',[]))
    enemy_intel13.validate(state.get('intel',{}),state.get('airframes',[]),seconds)
    enemy_tracks.validate(state.get('tracks',{}),state.get('airframes',[]),seconds)
    if (any(type(n) is not int for n in (earned, carry, cash))
            or not 0 <= carry < PERIOD or not 0 <= earned < 10**12
            or not 0 <= cash < 10**12 or cash != economy05.treasury(config, earned, adjustment, spent)):
        raise ValueError('Invalid Red balance')
    observations = state['observations']
    if not isinstance(observations, dict):
        raise ValueError('Invalid Red observations')
    counts = {}
    for token in territory06.validate_losses(losses):
        key = token.split(':')[0]
        counts[key] = counts.get(key, 0) + 1
    for key, row in observations.items():
        if (key not in RED or not isinstance(row, dict)
                or set(row) not in ({'seconds', 'losses'},{'seconds','losses','first'})
                or ('first' in row and (type(row['first']) is not int or not 0<=row['first']<=row['seconds']))
                or type(row['seconds']) is not int or not 0 <= row['seconds'] <= seconds
                or type(row['losses']) is not int or not 1 <= row['losses'] <= counts.get(key, 0)):
            raise ValueError('Invalid Red observation')
    return state


def initial(data, config):
    seconds = data['seconds']
    losses = data.get('world', {}).get('garrisonLosses', [])
    if 'enemy' in data:
        state = validate(data['enemy'], config, seconds, losses)
        return dict(state, observations={k: v.copy() for k, v in state['observations'].items()},
                    airframes=[r.copy() for r in state.get('airframes', [])])
    # No retroactive Red earnings or artificial recent activity on old saves.
    return dict(earned=0, carry=data.get('economy', {}).get('carry', 0),
                cash=config['starting_cash'], observations={},
                airframes=opening_airframes(config) if data.get('fleet')=='new' else [])


def advance(previous, old_seconds, seconds, territory, old_losses, new_losses, config, *,
            calculate_income=economy05.income, calculate_policy=economy05.site_policy):
    validate(previous, config, old_seconds, old_losses)
    if type(seconds) is not int or seconds < old_seconds:
        raise ValueError('Invalid Red campaign clock')
    old, new = set(old_losses), set(territory06.validate_losses(new_losses))
    if not old.issubset(new):
        raise ValueError('Red losses cannot regenerate')
    earned, carry = calculate_income(previous, old_seconds, seconds,
                                     policy(config, territory, calculate_policy=calculate_policy)['rate'])
    observations = {k: v.copy() for k, v in previous['observations'].items()}
    for key in sorted({token.split(':')[0] for token in new - old}):
        previous_report=observations.get(key)
        first=(previous_report.get('first',previous_report['seconds'])
               if previous_report and seconds-previous_report['seconds']<900 else seconds)
        observations[key] = dict(seconds=seconds,
                                 losses=sum(token.startswith(key + ':') for token in new))
        if first<seconds:
            observations[key]['first']=first
    rows = [r.copy() for r in previous.get('airframes', [])]
    spent = sum(r['cost'] for r in rows)
    spent += enemy_ammo08.validate(previous.get('ammo',enemy_ammo08.empty()),rows,config,old_seconds)
    spent += enemy_upgrade16.validate(previous.get('upgrades',{}),old_seconds)
    spent += enemy_counter18.validate(previous.get('counterattacks',{}),old_seconds)
    adjustment=previous.get('adjustment',0)
    state=dict(earned=earned, carry=carry, cash=economy05.treasury(config, earned, adjustment, spent),
               observations=observations, airframes=rows)
    if adjustment:
        state['adjustment']=adjustment
    if previous.get('operations'):
        state['operations']=previous['operations'].copy()
    if 'ammo' in previous:
        state['ammo']=previous['ammo']
    if 'intel' in previous:
        state['intel']=previous['intel']
    if 'tracks' in previous:
        state['tracks']=previous['tracks']
    if 'upgrades' in previous:
        state['upgrades']=previous['upgrades']
    if 'counterattacks' in previous:
        state['counterattacks']=previous['counterattacks']
    if 'commander' in previous:
        state['commander']=previous['commander']
    if 'sortieResults' in previous:
        state['sortieResults']=previous['sortieResults']
    return validate(state, config, seconds, new_losses)


def candidates(state, seconds, territory):
    """Preview priorities, never dispatch. Own losses only; no player census.

    Neutral-site candidates use the opening map, not hidden Blue ownership.
    Old observations expire; a later recon dispatcher must verify ownership.
    """
    rows = []
    def add(action, key, score, reason):
        seed = f'{seconds // 120}:{action}:{key}'.encode('ascii')
        jitter = hashlib.sha256(seed).digest()[0] % 11
        rows.append(dict(action=action, site=key, name=SITES[key]['name'],
                         score=round(score + jitter), reason=reason))
    active = {}
    for key, obs in state['observations'].items():
        age = seconds - obs['seconds']
        if not 0 <= age < 1800:
            continue
        freshness = 1 - age / 1800
        active[key] = freshness
        add('recon', key, 35 + 45 * freshness, 'Recent confirmed Red losses; attacker unknown')
        if territory[key] == 'red':
            add('review defence', key, 25 + 45 * freshness, 'Own garrison suffered losses')
        else:
            add('review recapture', key, 35 + 45 * freshness, 'Own site lost; recon required')
    for key, site in SITES.items():
        if site['owner'] != 'neutral':
            continue
        interest = max((fresh * max(0, 1 - math.hypot(site['x'] - SITES[k]['x'],
                    site['z'] - SITES[k]['z']) / 50000) for k, fresh in active.items()), default=0)
        if interest > 0:
            add('recon for expansion', key, 15 + 45 * interest,
                'Opening neutral site near reported losses; current owner unverified')
    for key,report in enemy_intel13.fresh(state.get('intel',{}),seconds).items():
        freshness=1-(seconds-report['seconds'])/enemy_intel13.TTL
        if report['air']:
            add('review air activity',key,30+40*freshness,'Native sensors reported hostile aircraft near this objective')
        if report['ground']:
            add('review ground activity',key,30+35*freshness,'Native sensors reported hostile ground units; strength incomplete')
        if report['airDefence']:
            add('review air defence contact',key,35+35*freshness,'Native sensors identified air defence; ground response holds pending a safer game opportunity')
    return sorted(rows, key=lambda row: (-row['score'], row['action'], row['site']))[:12]


def commitment_preview(row, stage):
    """Game UI policy only. Never dispatches an aircraft or consumes weapons."""
    if row['role'] == 'bomber':
        return stage['commitment']['bombers']
    if row['role'] == 'fighter' and row['model'] in ADVANCED_FIGHTERS:
        return stage['commitment']['advancedFighters']
    return None


def summary(state, seconds, territory, losses, config, settings=None):
    lost = set(losses)
    slots = {token for token in SLOTS if territory[token.split(':')[0]] == 'red'}
    for key,row in state.get('upgrades',{}).items():
        if territory[key]=='red':
            slots.update(f'{key}:{enemy_upgrade16.baseline(key)+i+1}' for i in range(row['applied']))
    # Development map inspection: checkpoint entitlement, not live presence.
    garrison_inventory={}
    for key,site in SITES.items():
        if site['owner']!='red' or territory[key]!='red':
            continue
        profile=territory06.garrison_roster(site,seconds)
        units=list(profile)
        cohorts=territory06.modernization_plan(site)
        replacement=state.get('upgrades',{}).get(key,{})
        for purchase in replacement.get('history',[])[:replacement.get('applied',0)]:
            units.append(units[purchase['source']-1])
            cohorts.append(cohorts[purchase['source']-1])
        current={}
        modern,eligible=0,0
        target=territory06.modernization_percent(seconds)
        for i,model in enumerate(units,1):
            if f'{key}:{i}' not in lost:
                current[model]=current.get(model,0)+1
                threshold=cohorts[i-1][1]
                if threshold:
                    eligible+=1
                    modern+=threshold<=target
        garrison_inventory[key]=dict(models=current,remaining=sum(current.values()),
                                     opening=len(profile),modern=modern,eligible=eligible,difficulty=territory06.difficulty(site))
    rows = state.get('airframes', [])
    stage = progression(territory, settings, seconds=seconds)
    ops=state.get('operations',{})
    labels={'a':'Reserve','f':'Flying / committed','p':'Active CAP','q':'Active QRF','t':'Upgrade transport','r':'Active reconnaissance','l':'Lost','h':'Held — unverified'}
    airframes = [dict(row, baseName=SITES[row.get('home',row['base'])]['name'],
                      available=territory[row.get('home',row['base'])]=='red' and str(row['at']) not in ops,
                      status=('Active AWACS' if row['role']=='awacs' and ops.get(str(row['at']))=='r' else 'Active '+row['role'] if ops.get(str(row['at']))=='f' and row['role'] in ('strike','bomber') else labels[ops.get(str(row['at']),'a')]) if str(row['at']) in ops or territory[row.get('home',row['base'])]=='red' else 'Unavailable — base captured',
                      commitment=commitment_preview(row, stage)) for row in rows]
    settings=validate_settings(default_settings() if settings is None else settings)
    floor=max(config.get('cash_reserve',0),config['starting_cash']*settings['reservePercent']//100)
    return dict(cash=state['cash'], earned=state['earned'], rate=policy(config, territory)['rate'],
                commander=strategy.summary(state.get('commander')),
                strategicPosture=enemy_regions25.strategic_posture(state,seconds,floor),
                spent=sum(row['cost'] for row in rows), progression=stage,
                ammunition=enemy_ammo08.summary(state,territory,config),
                airframes=airframes, availableAircraft=sum(a['available'] for a in airframes),
                operationalAircraft=len(reserves(state,territory)),
                activeAircraft=sum(v in ('f','p','r','q','t') for v in ops.values()), activeDeliveries=sum(v=='t' for v in ops.values()), activePatrols=sum(v=='p' for v in ops.values()), activeQrf=sum(v=='q' for v in ops.values()), qrfQueue=enemy_qrf15.queue(state,territory,seconds), activeRecon=sum(v=='r' for v in ops.values()),
                activeStrikes=sum(a['role']=='strike' and ops.get(str(a['at']))=='f' for a in rows),
                activeBombers=sum(a['role']=='bomber' and ops.get(str(a['at']))=='f' for a in rows), lostAircraft=sum(v=='l' for v in ops.values()),
                heldAircraft=sum(v=='h' for v in ops.values()),
                nextIncome=PERIOD - state['carry'], seconds=seconds,
                sites=sum(owner == 'red' for owner in territory.values()),
                survivingDefenders=len(slots - lost), confirmedLosses=len(lost),
                garrisonInventory=garrison_inventory,
                modernizationPercent=territory06.modernization_percent(seconds),
                observations=len(state['observations']),
                intelligence=enemy_intel13.summary(state.get('intel',{}),seconds),
                tracks=enemy_tracks.summary(state.get('tracks',{}),seconds),
                upgrades=enemy_upgrade16.summary(state.get('upgrades',{}),territory),
                upgradeSpending=enemy_upgrade16.validate(state.get('upgrades',{}),seconds),
                sortieResults=enemy07.outcome_summary(state.get('sortieResults',{})),
                counterattacks=enemy_counter18.summary(state.get('counterattacks',{}),territory),
                counterResults=enemy_counter18.outcome_summary(state.get('counterattacks',{})),
                counterSpending=enemy_counter18.validate(state.get('counterattacks',{}),seconds),
                regions=enemy_regions25.summary(state,seconds,territory),
                candidates=candidates(state, seconds, territory), dispatchEnabled=True)

