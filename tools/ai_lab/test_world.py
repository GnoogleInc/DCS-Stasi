"""Run: python test_world.py (no DCS, network or third-party packages)."""
import copy
import json
import random
import statistics
import time
import unittest
from world import build, evaluate


def fixture(n=201, fleet=100):
    sites = [dict(id=i, kind='airbase' if i < 20 else 'outpost', owner='red' if i < 20 else 'neutral') for i in range(n)]
    state = dict(cash=250000, airframes=[dict(at=i+1, base=str(i%20), role='fixture', model='fixture') for i in range(fleet)], operations={}, intel={}, observations={}, ammo={'bases': {}})
    return sites, set(map(str, range(20))), state


class WorldTests(unittest.TestCase):
    def test_unknown_and_immutable(self):
        sites, owned, state = fixture()
        before = copy.deepcopy(state)
        w = build(3000, sites, owned, state, 62500)
        self.assertEqual(w.sites[-1].owner, 'unknown')
        self.assertTrue(all(a.state == 'reserve-unverified' for a in w.aircraft))
        self.assertEqual(state, before)
        state['cash'] = 0
        self.assertEqual(w.cash, 250000)
        self.assertFalse(evaluate(w)['dispatchEnabled'])

    def test_budget_and_lifecycle(self):
        sites, owned, state = fixture()
        state['cash'] = 100
        state['operations'] = {'1':'l', '2':'h', '3':'p'}
        owned.remove('3')
        result = evaluate(build(3000, sites, owned, state, 62500))
        self.assertEqual(result['spendable'], 0)
        self.assertEqual(result['objectives'][0]['id'], 'budget-review')
        self.assertEqual(result['aircraft']['lost'], 1)
        self.assertEqual(result['aircraft']['held'], 1)
        self.assertEqual(result['aircraft']['committed'], 1)
        self.assertEqual(result['aircraft']['inaccessible'], 5)
        self.assertTrue(all(not row['executable'] for row in result['objectives']))

    def test_stale_and_invalid_data(self):
        sites, owned, state = fixture()
        state['intel'] = {'1': {'seconds': 1200}}
        w = build(3000, sites, owned, state, 0)
        self.assertIn('1 stale reports', str(evaluate(w)))
        state['intel']['1']['seconds'] = 3001
        with self.assertRaises(ValueError):
            build(3000, sites, owned, state, 0)
        state['intel'] = {}
        state['ammo']['bases']['1'] = {'fixture': {'bought': 1, 'issued': 2}}
        with self.assertRaises(ValueError):
            build(3000, sites, owned, state, 0)

    def test_deterministic_and_no_hidden_fields(self):
        sites, owned, state = fixture()
        a = evaluate(build(3000, sites, owned, state, 0))
        state['host_census'] = {'hidden': 'irrelevant'}
        random.Random(11).shuffle(sites)
        state['airframes'].reverse()
        self.assertEqual(a, evaluate(build(3000, sites, owned, state, 0)))


def benchmark(n=3000):
    sites, owned, state = fixture()
    samples = []
    for i in range(n):
        state['cash'] = (i*1237)%400000
        start = time.perf_counter_ns()
        result = evaluate(build(3000+i, sites, owned, state, 62500))
        samples.append((time.perf_counter_ns()-start)/1e6)
        assert not result['dispatchEnabled'] and result['spendable'] >= 0
    print(json.dumps(dict(iterations=n, sites=len(sites), airframes=len(state['airframes']), median_ms=round(statistics.median(samples),3), p95_ms=round(sorted(samples)[int(.95*n)-1],3), max_ms=round(max(samples),3))))


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(WorldTests)
    if not unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful():
        raise SystemExit(1)
    benchmark()
