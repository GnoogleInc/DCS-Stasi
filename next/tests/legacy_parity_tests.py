"""Compare worker with actual legacy pure functions, isolated from native/terrain imports."""
import ast
from pathlib import Path
import random
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
from persistent_client import ShadowSession
from snapshot_review import EconomySnapshot

exe = Path(sys.argv[1]).resolve()
source = Path(__file__).resolve().parents[2] / 'rebuild' / 'economy05.py'
parsed = ast.parse(source.read_text(encoding='utf8'), filename=str(source))
# Extract the real three pure functions and their period constant verbatim;
# no reimplementation and no import-time dependency on the map catalogue.
functions = {'site_policy', 'income', 'discounted_price'}
nodes = [n for n in parsed.body if (isinstance(n, ast.FunctionDef) and n.name in functions) or
         (isinstance(n, ast.Assign) and len(n.targets)==1 and isinstance(n.targets[0],ast.Name) and n.targets[0].id=='PERIOD')]
assert len(nodes) == 4
legacy = {}
exec(compile(ast.Module(body=nodes, type_ignores=[]), str(source), 'exec'), legacy)
checks = 0

def check(ok):
    global checks
    checks += 1
    if not ok:
        raise AssertionError(f'parity check {checks}')

rng = random.Random(20261215)
scenarios = [(), ('airbase',), ('airbase','oil','factory','factory'), ('oil',)*201]
scenarios += [tuple(rng.choices(['airbase','outpost','sam','oil','factory'], k=rng.randrange(202))) for _ in range(36)]
session = ShadowSession(exe, 1)
try:
    for rev, kinds in enumerate(scenarios, 1):
        for carry, elapsed in [(0,0),(599,1),(598,1202),(1,600),(299,0)]:
            snap = EconomySnapshot(rev, 123, carry, 1000, 1000+elapsed, 100, kinds,
                                   (0,1,9,10,99,100,101,9999999,2**64-1))
            review = session.review(snap.requests())
            check(session.current(review, rev))
            policy = legacy['site_policy'](kinds, 100)
            expected_income = legacy['income']({'earned':123,'carry':carry},1000,1000+elapsed,policy['rate'])
            check(review.replies[0].values == (policy['rate'],policy['factory_discount']))
            check(review.replies[1].values == expected_income)
            for price, reply in zip(snap.prices, review.replies[2:]):
                check(reply.values == (legacy['discounted_price'](price,policy['factory_discount']),0))
    for snapshot in [EconomySnapshot(1,0,600,0,0,1,()), EconomySnapshot(1,0,0,1,0,1,()),
                     EconomySnapshot(1,0,0,0,0,1,('unknown',)), EconomySnapshot(1,0,0,0,0,2**64-1,('oil',))]:
        try:
            snapshot.requests()
        except ValueError:
            check(True)
        else:
            check(False)
finally:
    session.close()
print(f'{checks} legacy parity assertions passed')
