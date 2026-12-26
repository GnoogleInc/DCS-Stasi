"""Check live economy updates against independent integer calculations."""
from pathlib import Path
import random
import sys
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'rebuild'))
import economy05
config = dict(territory_rate=100, starting_cash=250000)
checks = 0


def check(ok):
    global checks
    checks += 1
    if not ok:
        raise AssertionError(f'check {checks}')


rng = random.Random(26)
state = economy05.initial(dict(orders=[]),config)
seconds = 0
for n in range(200):
    end = seconds + rng.randrange(1800)
    kinds = tuple(rng.choices(('airbase','factory','oil','outpost','sam'),k=rng.randrange(1,202)))
    orders = [dict(action='aircraft',status='complete',cost=1234)] if n%2 else []
    with patch.object(economy05.territory06,"owned_kinds",return_value=kinds):
        actual = economy05.advance(state,seconds,end,orders,config,kinds)
    rate = 100*(min(8,len(kinds))+kinds.count('oil')) + 15*max(0,len(kinds)-8)
    periods,carry = divmod(state['carry']+end-seconds,600)
    earned = state['earned'] + periods*rate
    check(actual['earned']==earned)
    check(actual['carry']==carry)
    check(actual['cash']==250000+earned-(1234 if orders else 0))
    state,seconds=actual,end
check(economy05.site_policy(iter(('factory','oil','airbase')),100)=={'rate':400,'factory_discount':10})
try:
    economy05.income(state,seconds,seconds-1,100)
except ValueError:
    check(True)
else:
    check(False)
print(f'{checks} integrated economy assertions passed')
