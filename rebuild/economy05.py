"""Verified checkpoint economy. Integer money, simulation seconds, no credit."""
import territory06

PERIOD = 600


def site_policy(sites, base_rate):
    """Owned sites only; oil counts twice and a factory unlocks a flat discount."""
    return dict(rate=sum(base_rate * (2 if kind == 'oil' else 1) for kind in sites),
                factory_discount=10 if 'factory' in sites else 0)


def policy(config, territory=None):
    return site_policy(territory06.owned_kinds(territory if territory is not None else territory06.opening()), config['territory_rate'])


def charged(order):
    # Guaranteed cargo is committed on mission acceptance. Aircraft awaiting
    # dispatch/handoff and uncertain receipts remain reservations, not debits.
    state = order['status']
    return state in ('complete', 'lost', 'collected') or (
        order['action'] == 'supplier' and state == 'restart')


def balance(orders, earned, config):
    return config['starting_cash'] + earned - sum(o['cost'] for o in orders if charged(o))


def validate(economy, orders, config):
    if not isinstance(economy, dict) or set(economy) != {'earned','carry','cash','defeated'}:
        raise ValueError('Invalid economy')
    earned, carry, cash = (economy[k] for k in ('earned','carry','cash'))
    if any(type(n) is not int for n in (earned,carry,cash)) or not (
            0 <= earned < 10**12 and 0 <= carry < PERIOD and 0 <= cash < 10**12):
        raise ValueError('Invalid economy amounts')
    if type(economy['defeated']) is not bool or economy['defeated'] != (cash == 0):
        raise ValueError('Invalid defeat state')
    if cash != balance(orders, earned, config):
        raise ValueError('Treasury does not match confirmed orders')
    if sum(o['cost'] for o in orders if o['status']!='rejected') > config['starting_cash']+earned:
        raise ValueError('Committed and reserved costs exceed available funds')
    return economy


def initial(data, config):
    if 'economy' in data:
        return validate(data['economy'], data['orders'], config).copy()
    # Existing saves do not get retroactive territory earnings.
    cash = balance(data['orders'], 0, config)
    return validate(dict(earned=0, carry=0, cash=cash, defeated=cash==0), data['orders'], config)


def advance(previous, old_seconds, seconds, orders, config, territory=None):
    if previous['defeated']:
        raise ValueError('Defeated campaigns are terminal')
    if type(seconds) is not int or seconds < old_seconds:
        raise ValueError('Invalid campaign clock')
    periods, carry = divmod(previous['carry'] + seconds-old_seconds, PERIOD)
    earned = previous['earned'] + periods*policy(config,territory)['rate']
    cash = balance(orders, earned, config)
    return validate(dict(earned=earned, carry=carry, cash=cash, defeated=cash==0), orders, config)


def projection(economy, saved_orders, live_orders, config, seconds_since_save=0, territory=None):
    confirmed = {o['id']: o for o in saved_orders}
    live = {o['id']: o for o in live_orders}
    # A saved pending receipt remains reserved even if the live tail rolls over.
    merged = {**live, **confirmed}
    reserved = sum(o['cost'] for key,o in merged.items()
                   if o['status'] != 'rejected' and not charged(confirmed.get(key, {'status':'submitted','action':o['action']})))
    return dict(**economy, reserved=reserved,
                availableCash=0 if economy['defeated'] else max(0, economy['cash']-reserved-config['cash_reserve']),
                nextIncome=None if economy['defeated'] else max(0, PERIOD-economy['carry']-max(0,seconds_since_save)),
                **policy(config,territory))
