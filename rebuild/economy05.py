"""Verified checkpoint economy. Integer money, simulation seconds, no credit."""
import territory06
import native_campaign as native
from ctypes import c_int64

PERIOD = 600


DISCOUNTS = (0, 10, 12, 14, 16, 18, 20)


def factory_discount(count):
    return DISCOUNTS[min(count, len(DISCOUNTS)-1)]


PRODUCTION_SITES = {str(s['id']) for s in territory06.SITES if s['kind'] in ('factory','oil')}


def validate_outages(rows, seconds):
    if not isinstance(rows, dict) or any(key not in PRODUCTION_SITES or type(end) is not int
            or not seconds < end <= seconds+1800 for key,end in rows.items()):
        raise ValueError('Invalid production repair timer')
    return rows


def parse_outages(raw, seconds):
    rows = {}
    for item in ([] if raw=='none' else raw.split('|')):
        key,end = item.split(':')
        if key in rows:
            raise ValueError('Repeated production repair')
        rows[key]=int(end)
    return validate_outages(rows, seconds)


def outage_wire(rows):
    return '|'.join(f'{k}:{v}' for k,v in sorted(rows.items())) or 'none'


def productive(territory, damage):
    """Temporary economic outages never transfer control of a site."""
    if not damage:
        return territory
    return {key: 'neutral' if key in damage else owner for key,owner in territory.items()}


def site_policy(sites, base_rate):
    """Full site yield before the factory discount scale."""
    sites = tuple(sites)
    return dict(rate=sum(base_rate * (2 if kind == 'oil' else 1) for kind in sites),
                factory_discount=10 if 'factory' in sites else 0)


def territory_yield(kinds, base_rate, calculate_policy=site_policy):
    kinds = tuple(kinds)
    if native.lib and calculate_policy is site_policy and type(base_rate) is int and 0<=base_rate<=10**12 and len(kinds)<=100000:
        result=(c_int64*2)()
        if native.lib.territory_yield(len(kinds),kinds.count('oil'),kinds.count('factory'),base_rate,result):
            return dict(rate=result[0],factory_discount=result[1])
    gross = calculate_policy(kinds, base_rate)
    return dict(rate=gross["rate"],
                factory_discount=factory_discount(kinds.count('factory')))


def policy(config, territory=None, *, calculate_policy=site_policy):
    return territory_yield(territory06.owned_kinds(territory if territory is not None else territory06.opening()), config['territory_rate'], calculate_policy)


def discounted_price(price, discount=0):
    """Flat factory benefit, rounded down per unit, never free."""
    if type(discount) is not int or discount not in DISCOUNTS:
        raise ValueError('Invalid factory discount')
    return max(1,price*(100-discount)//100)


def charged(order):
    # Guaranteed cargo is committed on mission acceptance. Aircraft awaiting
    # dispatch/handoff and uncertain receipts remain reservations, not debits.
    state = order['status']
    return state in ('complete', 'lost', 'collected') or (
        order['action'] == 'supplier' and state == 'restart')


def red_start(config):
    return config.get('red_starting_cash', config['starting_cash'])


def red_reserve(config, percent):
    return max(config.get('cash_reserve', 0), red_start(config) * percent // 100)


def treasury(config, earned, adjustment, spent, *, red=False):
    opening = red_start(config) if red else config['starting_cash']
    return opening + earned + adjustment - spent


def income(previous, old_seconds, seconds, rate):
    if type(seconds) is not int or seconds < old_seconds:
        raise ValueError('Invalid campaign clock')
    if native.lib:
        values=(previous['earned'],previous['carry'],seconds-old_seconds,rate)
        if all(type(v) is int and 0<=v<10**12 for v in values):
            result=(c_int64*2)()
            if native.lib.campaign_income(*values,result):
                return tuple(result)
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

