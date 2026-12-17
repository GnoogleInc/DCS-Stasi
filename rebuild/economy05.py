"""Verified checkpoint economy. Integer money, simulation seconds, no credit."""
import territory06

PERIOD = 600


def site_policy(sites, base_rate):
    """Owned sites only; oil counts twice and a factory unlocks a flat discount."""
    sites = tuple(sites)
    return dict(rate=sum(base_rate * (2 if kind == 'oil' else 1) for kind in sites),
                factory_discount=10 if 'factory' in sites else 0)


def policy(config, territory=None, *, calculate_policy=site_policy):
    return calculate_policy(territory06.owned_kinds(territory if territory is not None else territory06.opening()), config['territory_rate'])


def discounted_price(price, discount=0):
    """Flat factory benefit, rounded down per unit, never free."""
    if type(discount) is not int or discount not in (0,10):
        raise ValueError('Invalid factory discount')
    return max(1,price*(100-discount)//100)


def charged(order):
    # Guaranteed cargo is committed on mission acceptance. Aircraft awaiting
    # dispatch/handoff and uncertain receipts remain reservations, not debits.
    state = order['status']
    return state in ('complete', 'lost', 'collected') or (
        order['action'] == 'supplier' and state == 'restart')


def treasury(config, earned, adjustment, spent):
    return config['starting_cash'] + earned + adjustment - spent


def income(previous, old_seconds, seconds, rate):
    if type(seconds) is not int or seconds < old_seconds:
        raise ValueError('Invalid campaign clock')
    periods, carry = divmod(previous['carry'] + seconds-old_seconds, PERIOD)
    return previous['earned'] + periods*rate, carry


def balance(orders, earned, config, adjustment=0):
    return treasury(config, earned, adjustment, sum(o['cost'] for o in orders if charged(o)))


def validate(economy, orders, config):
    fields={'earned','carry','cash','defeated'}
    if not isinstance(economy, dict) or not fields <= set(economy) <= fields|{'adjustment','weapon_debt','weapon_spent','weapon_refunded'}:
        raise ValueError('Invalid economy')
    earned, carry, cash = (economy[k] for k in ('earned','carry','cash'))
    if any(type(n) is not int for n in (earned,carry,cash)) or not (
            0 <= earned < 10**12 and 0 <= carry < PERIOD and 0 <= cash < 10**12):
        raise ValueError('Invalid economy amounts')
    for key in ('weapon_debt','weapon_spent','weapon_refunded'):
        if type(economy.get(key,0)) is not int or not 0<=economy.get(key,0)<10**12:
            raise ValueError('Invalid player weapon ledger')
    if economy.get('weapon_refunded',0)>economy.get('weapon_spent',0):
        raise ValueError('Player weapon refunds exceed paid spending')
    adjustment=economy.get('adjustment',0)
    if type(adjustment) is not int or not -10**12<adjustment<10**12:
        raise ValueError('Invalid treasury adjustment')
    if type(economy['defeated']) is not bool or (economy['defeated'] and cash!=0):
        raise ValueError('Invalid legacy defeat state')
    if cash != balance(orders, earned, config, adjustment):
        raise ValueError('Treasury does not match confirmed orders')
    if sum(o['cost'] for o in orders if o['status']!='rejected') > config['starting_cash']+earned+adjustment:
        raise ValueError('Committed and reserved costs exceed available funds')
    return economy


def initial(data, config):
    if 'economy' in data:
        return dict(validate(data['economy'], data['orders'], config),defeated=False)
    # Existing saves do not get retroactive territory earnings.
    cash = balance(data['orders'], 0, config)
    return validate(dict(earned=0, carry=0, cash=cash, defeated=False), data['orders'], config)


def advance(previous, old_seconds, seconds, orders, config, territory=None, *, calculate_income=income, calculate_policy=site_policy):
    earned, carry = calculate_income(previous, old_seconds, seconds, policy(config,territory,calculate_policy=calculate_policy)['rate'])
    adjustment=previous.get('adjustment',0)
    cash = balance(orders, earned, config, adjustment)
    state=dict(earned=earned, carry=carry, cash=cash, defeated=False)
    if adjustment:
        state['adjustment']=adjustment
    for key in ('weapon_debt','weapon_spent','weapon_refunded'):
        if key in previous:
            state[key]=previous[key]
    return validate(state, orders, config)


def projection(economy, saved_orders, live_orders, config, seconds_since_save=0, territory=None):
    confirmed = {o['id']: o for o in saved_orders}
    live = {o['id']: o for o in live_orders}
    # A saved pending receipt remains reserved even if the live tail rolls over.
    merged = {**live, **confirmed}
    reserved = sum(o['cost'] for key,o in merged.items()
                   if o['status'] != 'rejected' and not charged(confirmed.get(key, {'status':'submitted','action':o['action']})))
    return dict(**dict(economy,defeated=False), reserved=reserved,
                availableCash=max(0, economy['cash']-reserved-config['cash_reserve']),
                nextIncome=max(0, PERIOD-economy['carry']-max(0,seconds_since_save)),
                **policy(config,territory))

