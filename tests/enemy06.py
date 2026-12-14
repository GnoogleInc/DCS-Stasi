"""Red treasury and intelligence regression coverage."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import enemy06
import economy05
import territory06

CONFIG = {'starting_cash': 250000, 'territory_rate': 5000}


class EnemyTests(unittest.TestCase):
    def setUp(self):
        self.territory = territory06.opening()
        self.enemy = enemy06.initial({'seconds': 0}, CONFIG)

    def advance(self, previous, old, new, before=None, after=None, territory=None):
        return enemy06.advance(previous, old, new, territory or self.territory,
                               before or [], after or [], CONFIG)

    def test_shared_income_and_no_double_payment(self):
        kinds = [s['kind'] for s in territory06.SITES if s['owner'] == 'red']
        rate = economy05.site_policy(kinds, CONFIG['territory_rate'])['rate']
        self.assertEqual(enemy06.policy(CONFIG, self.territory)['rate'], rate)
        first = self.advance(self.enemy, 0, 599)
        self.assertEqual(first['cash'], CONFIG['starting_cash'])
        second = self.advance(first, 599, 600)
        self.assertEqual(second['cash'], CONFIG['starting_cash'] + rate)
        self.assertEqual(self.advance(second, 600, 600), second)
        self.assertEqual(enemy06.initial({'seconds': 600, 'enemy': second}, CONFIG), second)

    def test_lost_site_reduces_future_income(self):
        key = next(k for k, v in self.territory.items() if v == 'red')
        reduced = dict(self.territory, **{key: 'blue'})
        first = self.advance(self.enemy, 0, 600)
        second = self.advance(first, 600, 1200, territory=reduced)
        self.assertEqual(second['cash'] - first['cash'], enemy06.policy(CONFIG, reduced)['rate'])

    def test_no_retroactive_income_or_fake_intelligence(self):
        old = enemy06.initial({'seconds': 7000, 'economy': {'carry': 400}}, CONFIG)
        self.assertEqual(old['cash'], CONFIG['starting_cash'])
        self.assertEqual(old['carry'], 400)
        self.assertEqual(enemy06.candidates(old, 7000, self.territory), [])

    def test_losses_create_evidence_not_player_locations(self):
        token = sorted(territory06.GARRISON_SLOTS)[0]
        key = token.split(':')[0]
        after = self.advance(self.enemy, 0, 60, after=[token])
        self.assertEqual(after['observations'], {key: {'seconds': 60, 'losses': 1}})
        self.assertTrue(any(x['action'] == 'recon' and x['site'] == key
                            for x in enemy06.candidates(after, 60, self.territory)))
        self.assertEqual(enemy06.candidates(after, 1860, self.territory), [])
        with self.assertRaises(ValueError):
            self.advance(after, 60, 120, before=[token], after=[])

    def test_invalid_balance_rejected(self):
        with self.assertRaises(ValueError):
            enemy06.validate(dict(self.enemy, cash=-1), CONFIG, 0, [])
        with self.assertRaises(ValueError):
            enemy06.validate(dict(self.enemy, cash=250001), CONFIG, 0, [])


if __name__ == '__main__':
    unittest.main()
