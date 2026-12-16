"""Exercise the actual economy update with the optional C++ worker."""
from pathlib import Path
import random
import sys
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'rebuild'))
# Only catalogue access is substituted. The real economy functions and
# C++ child process run unchanged, with already-verified ownership kinds.
sys.modules['territory06'] = SimpleNamespace(owned_kinds=lambda kinds:kinds, opening=lambda:('airbase',))
import economy05
from economy_worker import EconomyWorker

exe = Path(sys.argv[1]).resolve()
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
with EconomyWorker(exe) as worker:
    for n in range(200):
        end = seconds + rng.randrange(1800)
        kinds = tuple(rng.choices(('airbase','factory','oil','outpost','sam'),k=rng.randrange(1,202)))
        orders = [dict(action='aircraft',status='complete',cost=1234)] if n%2 else []
        expected = economy05.advance(state,seconds,end,orders,config,kinds)
        actual = economy05.advance(state,seconds,end,orders,config,kinds,calculate_income=worker.income,calculate_policy=worker.policy)
        check(actual == expected)
        check(worker.client is not None and worker.revision==2*(n+1))
        if n==0: pid=worker.client.pid
        check(worker.client.pid==pid)
        state,seconds=actual,end
    check(worker.policy(iter(('factory','oil','airbase')),100)=={'rate':400,'factory_discount':10})
    check(economy05.site_policy(iter(('factory','oil','airbase')),100)=={'rate':400,'factory_discount':10})
    # Losing the external calculation must not lose the campaign checkpoint.
    child = worker.client._child
    child.kill();child.wait(timeout=2)
    check(economy05.advance(state,seconds,seconds+600,[],config,('oil',),calculate_income=worker.income,calculate_policy=worker.policy)==
          economy05.advance(state,seconds,seconds+600,[],config,('oil',)))
    check(worker.client is None and worker.executable is None)
    check(worker.income(state,seconds,seconds+1,100)==economy05.income(state,seconds,seconds+1,100))
with EconomyWorker(exe.with_name('missing-worker-fixture.exe')) as worker:
    check(worker.income(state,seconds,seconds+1,100)==economy05.income(state,seconds,seconds+1,100))
    check(worker.client is None and worker.executable is None)
    try: worker.income(state,seconds,seconds-1,100)
    except ValueError: check(True)
    else: check(False)
with EconomyWorker(exe) as worker:
    worker.income(state,seconds,seconds+1,100)
    child=worker.client._child
check(child.poll() is not None)
print(f'{checks} integrated economy assertions passed')
