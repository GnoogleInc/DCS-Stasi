"""Red strategic foundation. Only verified checkpoint events enter intelligence.

This is a treasury and decision preview, not a native mission dispatcher.
Neither a proposed action nor a reserve balance creates physical units.
"""
import hashlib
import math
import economy05
import territory06

SITES = {str(s['id']): s for s in territory06.SITES}
RED = {key for key, s in SITES.items() if s['owner'] == 'red'}
SLOTS = territory06.GARRISON_SLOTS
PERIOD = economy05.PERIOD
FIELDS = {'earned', 'carry', 'cash', 'observations'}


def policy(config, territory):
    territory06.validate(territory)
    return economy05.site_policy(
        (s['kind'] for key, s in SITES.items() if territory[key] == 'red'),
        config['territory_rate'])


def validate(state, config, seconds, losses):
    if not isinstance(state, dict) or set(state) != FIELDS:
        raise ValueError('Invalid Red treasury')
    earned, carry, cash = (state[k] for k in ('earned', 'carry', 'cash'))
    if (any(type(n) is not int for n in (earned, carry, cash))
            or not 0 <= carry < PERIOD or not 0 <= earned < 10**12
            or not 0 <= cash < 10**12 or cash != config['starting_cash'] + earned):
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
                or set(row) != {'seconds', 'losses'}
                or type(row['seconds']) is not int or not 0 <= row['seconds'] <= seconds
                or type(row['losses']) is not int or not 1 <= row['losses'] <= counts.get(key, 0)):
            raise ValueError('Invalid Red observation')
    return state


def initial(data, config):
    seconds = data['seconds']
    losses = data.get('world', {}).get('garrisonLosses', [])
    if 'enemy' in data:
        state = validate(data['enemy'], config, seconds, losses)
        return dict(state, observations={k: v.copy() for k, v in state['observations'].items()})
    # No retroactive Red earnings or artificial recent activity on old saves.
    return dict(earned=0, carry=data.get('economy', {}).get('carry', 0),
                cash=config['starting_cash'], observations={})


def advance(previous, old_seconds, seconds, territory, old_losses, new_losses, config):
    validate(previous, config, old_seconds, old_losses)
    if type(seconds) is not int or seconds < old_seconds:
        raise ValueError('Invalid Red campaign clock')
    old, new = set(old_losses), set(territory06.validate_losses(new_losses))
    if not old.issubset(new):
        raise ValueError('Red losses cannot regenerate')
    periods, carry = divmod(previous['carry'] + seconds - old_seconds, PERIOD)
    earned = previous['earned'] + periods * policy(config, territory)['rate']
    observations = {k: v.copy() for k, v in previous['observations'].items()}
    for key in sorted({token.split(':')[0] for token in new - old}):
        observations[key] = dict(seconds=seconds,
                                 losses=sum(token.startswith(key + ':') for token in new))
    return validate(dict(earned=earned, carry=carry, cash=config['starting_cash'] + earned,
                         observations=observations), config, seconds, new_losses)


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
    return sorted(rows, key=lambda row: (-row['score'], row['action'], row['site']))[:12]


def summary(state, seconds, territory, losses, config):
    lost = set(losses)
    slots = {token for token in SLOTS if territory[token.split(':')[0]] == 'red'}
    return dict(cash=state['cash'], earned=state['earned'], rate=policy(config, territory)['rate'],
                nextIncome=PERIOD - state['carry'], seconds=seconds,
                sites=sum(owner == 'red' for owner in territory.values()),
                survivingDefenders=len(slots - lost), confirmedLosses=len(lost),
                observations=len(state['observations']),
                candidates=candidates(state, seconds, territory), dispatchEnabled=False)
