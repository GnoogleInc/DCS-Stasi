"""Red strategic foundation. Only verified checkpoint events enter intelligence.

Treasury and reserve decisions feed the bounded native DCS dispatcher.
Unsupported aircraft models remain reserve-only.
"""
import hashlib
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
# Thresholds count Blue territory beyond its opening headquarters.
TIERS = (
    (0, 'Local defence', {'fighter': ('MiG-21Bis',), 'strike': ('L-39ZA',),
                          'transport': ('Mi-8MT',)}),
    (5, 'Regional response', {'fighter': ('MiG-21Bis',), 'strike': ('Su-25',),
                              'transport': ('Mi-8MT',), 'attack helicopter': ('Mi-24P',)}),
    (15, 'Escalation', {'fighter': ('MiG-29A',), 'strike': ('Su-25T',),
                        'transport': ('Mi-8MT',), 'attack helicopter': ('Mi-24P',)}),
    (30, 'Major conflict', {'fighter': ('Su-27', 'MiG-29S'), 'strike': ('Su-25T',),
                            'transport': ('Mi-8MT',), 'attack helicopter': ('Ka-50',),
                            'bomber': ('Tu-95MS',)}),
    (50, 'Full-scale war', {'fighter': ('J-11A', 'Su-27', 'MiG-29S'), 'strike': ('Su-25T',),
                             'transport': ('Mi-8MT',), 'attack helicopter': ('Ka-50',),
                             'bomber': ('Tu-95MS', 'Tu-160', 'Tu-22M3')}),
)
ROLE_SEQUENCE = ('transport', 'fighter', 'strike', 'fighter',
                 'attack helicopter', 'fighter', 'strike', 'transport',
                 'fighter', 'attack helicopter', 'fighter', 'strike',
                 'fighter', 'transport', 'attack helicopter', 'bomber',
                 'fighter', 'strike', 'bomber', 'transport')
AIRBASES = {key for key, site in SITES.items() if site['kind'] == 'airbase'
            and site['owner'] == 'red'}


UAV_MODELS=('RQ-1A Predator','MQ-9 Reaper','WingLoong-I')
ROLES = tuple(dict.fromkeys(ROLE_SEQUENCE))+('recon',)
ROLE_MODELS = {role: tuple(dict.fromkeys(model for _, _, choices in TIERS
                                         for model in choices.get(role, ())))
               for role in ROLES}
ROLE_MODELS['recon']=UAV_MODELS
MIN_INTERVAL = 60
COMMITMENT = ((10, 5, 0), (25, 15, 5), (45, 35, 15), (70, 65, 40), (90, 90, 80))
COMMITMENT_KEYS = ('advancedFighters', 'advancedWeapons', 'bombers')
ADVANCED_FIGHTERS = frozenset(('MiG-29A', 'MiG-29S', 'Su-27', 'J-11A'))


# Counts in order: transport, fighter, strike, attack helicopter, bomber, recon.
# These are preferred force-mix ratios for procurement priority, never maximum
# fleet sizes. The campaign treasury and model prices are the actual purchase gate.
RESERVE_TARGETS=((3,10,3,0,0,2),(4,14,5,3,0,2),(6,22,8,4,0,2),
                 (8,30,12,7,3,2),(10,40,17,10,6,2))

def default_settings(legacy=False):
    return dict(buyInterval=300 if legacy else BUY_INTERVAL, reservePercent=25,
                tiers=[dict(threshold=threshold, commitment=dict(zip(COMMITMENT_KEYS, COMMITMENT[i])), roles={
                    role: dict(models=(list(dict.fromkeys(models.get(role, ()) + ('MiG-29A', 'Su-27', 'MiG-29S', 'J-11A')))
                                      if role == 'fighter' else list(UAV_MODELS) if role=='recon' else list(models.get(role, ()))),
                               count=((1 if i==0 else 2) if role=='recon' else ROLE_SEQUENCE[:4*(i+1)].count(role)) if legacy else RESERVE_TARGETS[i][ROLES.index(role)])
                    for role in ROLES})
                       for i, (threshold, _, models) in enumerate(TIERS)])


def validate_settings(settings):
    if (not isinstance(settings, dict) or set(settings) != {'buyInterval', 'reservePercent', 'tiers'}
            or type(settings['buyInterval']) is not int or not MIN_INTERVAL <= settings['buyInterval'] <= 3600
            or type(settings['reservePercent']) is not int or not 0 <= settings['reservePercent'] <= 100
            or not isinstance(settings['tiers'], list) or len(settings['tiers']) != len(TIERS)):
        raise ValueError('Invalid enemy settings')
    previous = -1
    normalized = []
    for i, tier in enumerate(settings['tiers']):
        if isinstance(tier,dict) and isinstance(tier.get('roles'),dict) and set(tier['roles'])==set(ROLES)-{'recon'}:
            tier=dict(tier,roles=dict(tier['roles'],recon=dict(models=list(UAV_MODELS),count=1 if i==0 else 2)))
        if (not isinstance(tier, dict) or set(tier) not in ({'threshold', 'roles'}, {'threshold', 'roles', 'commitment'})
                or type(tier['threshold']) is not int or not previous < tier['threshold'] <= 200
                or (i == 0 and tier['threshold'] != 0)
                or not isinstance(tier['roles'], dict) or set(tier['roles']) != set(ROLES)):
            raise ValueError('Invalid enemy tier')
        previous = tier['threshold']
        commitment = tier.get('commitment', dict(zip(COMMITMENT_KEYS, COMMITMENT[i])))
        if (not isinstance(commitment, dict) or set(commitment) != set(COMMITMENT_KEYS)
                or any(type(n) is not int or not 0 <= n <= 100 for n in commitment.values())):
            raise ValueError('Invalid enemy commitment settings')
        normalized.append(dict(tier, commitment=commitment.copy()))
        for role, row in tier['roles'].items():
            if (not isinstance(row, dict) or set(row) != {'models', 'count'}
                    or type(row['count']) is not int or not 0 <= row['count'] < 10**9
                    or not isinstance(row['models'], list)
                    or any(not isinstance(model, str) or model not in ROLE_MODELS[role] for model in row['models'])
                    or len(set(row['models'])) != len(row['models'])
                    or (row['count'] > 0 and not row['models'])):
                raise ValueError('Invalid enemy role')
    checked=dict(settings, tiers=normalized)
    # Migrate only untouched old defaults; preserve intentionally customised settings.
    return default_settings() if checked==default_settings(legacy=True) else checked


def progression(territory, settings=None):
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
    return dict(tier=index+1, label=TIERS[index][1], captured=captured,
                nextThreshold=tiers[index+1]['threshold'] if index+1 < len(tiers) else None,
                preferred=models, unlocked=unlocked, target=sum(targets.values()), targets=targets,
                commitment=tiers[index]['commitment'].copy())


def validate_airframes(rows, config, seconds):
    if not isinstance(rows, list):
        raise ValueError('Invalid Red airframe ledger')
    total, previous = 0, -MIN_INTERVAL
    for row in rows:
        if (not isinstance(row, dict)
                or set(row) not in ({'at', 'base', 'model', 'role', 'cost', 'tier'}, {'at', 'base', 'model', 'role', 'cost', 'tier', 'home'})
                or type(row['at']) is not int or not 0 <= row['at'] <= seconds
                or row['at'] - previous < MIN_INTERVAL or row['base'] not in AIRBASES or row.get('home',row['base']) not in AIRBASES
                or type(row['tier']) is not int or not 1 <= row['tier'] <= len(TIERS)):
            raise ValueError('Invalid Red airframe record')
        # Historical purchases are checked against the stable role catalogue,
        # never the currently edited tier or purchase interval.
        if (row['model'] not in ROLE_MODELS.get(row['role'], ())
                or type(row['cost']) is not int or row['cost'] <= 0
                or row['cost'] != config.get('aircraft_prices', {}).get(row['model'])):
            raise ValueError('Invalid Red aircraft purchase')
        total += row['cost']
        previous = row['at']
    return total


def reserves(state, territory):
    # Captured airbases cannot supply operational aircraft. The existing
    # one-way capture protocol cannot return such a base to Red yet.
    return [dict(r,base=r.get('home',r['base'])) for r in state.get('airframes', []) if territory[r.get('home',r['base'])] == 'red'
            and state.get('operations',{}).get(str(r['at'])) not in ('l','h')]


def procure(state, seconds, territory, config, settings=None):
    """Buy at most one unspawned reserve aircraft per decision interval.

    Purchased aircraft are charged immediately at shared list price. The
    dispatcher must subsequently verify DCS availability before using them.
    """
    settings = validate_settings(default_settings() if settings is None else settings)
    stage = progression(territory, settings)
    interval = settings['buyInterval']
    rows = state.get('airframes', [])
    if seconds<1 or (rows and seconds - rows[-1]['at'] < interval):
        return state
    bases = sorted(key for key in AIRBASES if territory[key] == 'red')
    if not bases:
        return state
    active = reserves(state, territory)
    targets = stage['targets']
    counts={r:sum(a['role']==r for a in active) for r in ROLES}
    floor=max(config.get('cash_reserve',0),config['starting_cash']*settings['reservePercent']//100)
    budget=state['cash']-floor
    # Spend the configurable Red reserve only for the agreed exceptional
    # case: active hostile reports and no operational fighter left.
    # Explicitly disabled fighter procurement remains disabled.
    emergency=counts['fighter']==0 and bool(enemy_qrf15.queue(state,territory,seconds))
    def role_budget(role):
        return state['cash']-config.get('cash_reserve',0) if emergency and role=='fighter' else budget
    # Prioritise a usable fighter response, then diversify purchases toward
    # roles with current campaign demand. Preference counts do not cap stock.
    # Expensive or missing models must not stall other affordable roles.
    priority=('fighter','transport','recon','strike','attack helicopter','bomber')
    eligible=[r for r in priority if r in stage['preferred'] and (targets[r]>0 or settings==default_settings())]
    supported={p['model'] for p in enemy_loadout09.PROFILES.values()}
    live_models=supported|set(UAV_MODELS)|{'Mi-8MT'}
    def options(role):
        preferred=stage['preferred'][role]
        # Retain an already unlocked operational model as an option after
        # escalation; preserve explicitly customised tier model lists.
        if settings==default_settings():
            return tuple(dict.fromkeys(preferred+tuple(m for m in stage['unlocked'][role] if m in live_models)))
        return preferred
    def executable(role):
        return any(m in live_models and type(config.get('aircraft_prices',{}).get(m)) is int
                   and 0<config['aircraft_prices'][m]<=role_budget(role) for m in options(role))
    # Adapt purchases to recent in-game evidence and outstanding work.
    reports=enemy_intel13.fresh(state.get('intel',{}),seconds)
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
    eligible.sort(key=lambda r:(-1 if emergency and r=='fighter' and executable(r) else 0 if r=='fighter' and executable(r) else
                                .5 if r=='transport' and counts[r]==0 and executable(r) else
                                1 if executable(r) else 2,counts[r]/max(1,targets[r])-demand.get(r,0),priority.index(r)))
    choice=None
    for role in eligible:
        models=options(role)
        affordable=[k for k in models if type(config.get('aircraft_prices',{}).get(k)) is int
                    and 0<config['aircraft_prices'][k]<=role_budget(role)]
        affordable=[k for k in affordable if k in live_models]
        if not affordable:
            continue
        if role=='fighter':
            # Keep a mixed reserve; advanced types are available early but
            # their share grows with the configured campaign escalation.
            advanced=sum(a['model'] in ADVANCED_FIGHTERS for a in active if a['role']=='fighter')
            want_advanced=100*advanced<stage['commitment']['advancedFighters']*(counts[role]+1)
            preferred=[k for k in affordable if (k in ADVANCED_FIGHTERS)==want_advanced]
            # Opening fighter should be the simple baseline when available.
            if not counts[role]:
                preferred=[k for k in affordable if k not in ADVANCED_FIGHTERS] or preferred
            affordable=preferred or affordable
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
            # Build a squadron before switching types: compatible airframes
            # bought for the same role can then launch as a proper flight.
            same_model=sum(a['model']==model for a in active)
            squadron_rank=0 if 0<same_model<4 else 1 if same_model==0 else 2
            return (squadron_rank,penalty,models.index(model))
        model=min(affordable,key=model_rank)
        price=config['aircraft_prices'][model]
        choice=(role,model,price)
        break
    if choice is None:
        return state
    role,model,price=choice
    # Concentrate reserve aircraft at up to eight operating bases before
    # spreading further; ammunition can then be pooled at their home fields.
    occupied={a['base'] for a in active}
    pool=[b for b in bases if b in occupied] if len(occupied)>=8 else bases
    activity=enemy_regions25.scores(state,seconds)
    def squadron_base_rank(key):
        same_model=sum(a['base']==key and a['model']==model for a in active)
        if 0<same_model<4:
            return (-100+same_model,int(key))
        return enemy_regions25.base_rank(key,active,activity,role)
    # Keep up to four compatible aircraft together at one operating base,
    # then spread the next squadron to another Red airfield.
    base = min(pool, key=squadron_base_rank)
    purchase = dict(at=seconds, base=base, model=model, role=role,
                    cost=price, tier=stage['tier'])
    return dict(state, cash=state['cash']-price, airframes=rows+[purchase])


def policy(config, territory, *, calculate_policy=economy05.site_policy):
    territory06.validate(territory)
    return calculate_policy(
        (s['kind'] for key, s in SITES.items() if territory[key] == 'red'),
        config['territory_rate'])


def validate(state, config, seconds, losses):
    if (not isinstance(state, dict) or not LEGACY_FIELDS<=set(state)
            or not set(state)<=FIELDS | {'operations','ammo','adjustment','intel','upgrades','counterattacks','sortieResults','tracks'}
            or ('airframes' not in state and set(state)!=LEGACY_FIELDS)):
        raise ValueError('Invalid Red treasury')
    earned, carry, cash = (state[k] for k in ('earned', 'carry', 'cash'))
    spent = validate_airframes(state.get('airframes', []), config, seconds)
    spent += enemy_ammo08.validate(state.get('ammo',enemy_ammo08.empty()),state.get('airframes',[]),config,seconds)
    spent += enemy_upgrade16.validate(state.get('upgrades',{}),seconds)
    spent += enemy_counter18.validate(state.get('counterattacks',{}),seconds)
    adjustment=state.get('adjustment',0)
    if type(adjustment) is not int or not -10**12<adjustment<10**12:
        raise ValueError('Invalid Red treasury adjustment')
    enemy07.validate(state.get('operations',{}),state.get('airframes',[]))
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
                cash=config['starting_cash'], observations={}, airframes=[])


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
    rows = state.get('airframes', [])
    stage = progression(territory, settings)
    ops=state.get('operations',{})
    labels={'a':'Reserve','f':'Flying / committed','p':'Active CAP','q':'Active QRF','t':'Upgrade transport','r':'Active reconnaissance','l':'Lost','h':'Held — unverified'}
    airframes = [dict(row, baseName=SITES[row.get('home',row['base'])]['name'],
                      available=territory[row.get('home',row['base'])]=='red' and str(row['at']) not in ops,
                      status=('Active '+row['role'] if ops.get(str(row['at']))=='f' and row['role'] in ('strike','bomber') else labels[ops.get(str(row['at']),'a')]) if str(row['at']) in ops or territory[row.get('home',row['base'])]=='red' else 'Unavailable — base captured',
                      commitment=commitment_preview(row, stage)) for row in rows]
    settings=validate_settings(default_settings() if settings is None else settings)
    floor=max(config.get('cash_reserve',0),config['starting_cash']*settings['reservePercent']//100)
    return dict(cash=state['cash'], earned=state['earned'], rate=policy(config, territory)['rate'],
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

