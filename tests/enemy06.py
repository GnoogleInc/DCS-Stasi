"""Red treasury and intelligence regression coverage."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import enemy06
import economy05
import territory06

CONFIG = {'starting_cash': 250000, 'territory_rate': 5000,
          'aircraft_prices': {model: 65000 for _, _, roles in enemy06.TIERS
                              for models in roles.values() for model in models}}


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


    def test_progression_thresholds_and_old_aircraft_unlocks(self):
        available = sorted(k for k, v in self.territory.items() if v == 'neutral')
        for count, expected in [(0, 1), (4, 1), (5, 2), (14, 2), (15, 3),
                                (29, 3), (30, 4), (49, 4), (50, 5)]:
            territory = dict(self.territory)
            for key in available[:count]:
                territory[key] = 'blue'
            stage = enemy06.progression(territory)
            self.assertEqual(stage['tier'], expected)
            self.assertEqual(stage['captured'], count)
            self.assertIn('MiG-21Bis', stage['unlocked']['fighter'])
        self.assertIn('J-11A', stage['preferred']['fighter'])

    def test_purchase_debits_and_survives_checkpoint_restore(self):
        elapsed = self.advance(self.enemy, 0, 300)
        first = enemy06.procure(elapsed, 300, self.territory, CONFIG)
        self.assertEqual(len(first['airframes']), 1)
        row = first['airframes'][0]
        self.assertEqual(row['model'], 'MiG-21Bis')
        self.assertEqual(first['cash'], CONFIG['starting_cash']-row['cost'])
        self.assertEqual(enemy06.procure(first, 300, self.territory, CONFIG), first)
        self.assertEqual(enemy06.procure(first, 359, self.territory, CONFIG), first)
        restored = enemy06.initial({'seconds': 300, 'enemy': first}, CONFIG)
        self.assertEqual(restored, first)
        second = self.advance(restored, 300, 600)
        self.assertEqual(second['cash'], first['cash']+enemy06.policy(CONFIG, self.territory)['rate'])
        third = enemy06.procure(second, 600, self.territory, CONFIG)
        self.assertEqual(len(third['airframes']), 2)
        self.assertEqual(third['airframes'][0], row)
        self.assertEqual(enemy06.validate(third, CONFIG, 600, []), third)

    def test_immediate_opening_purchase(self):
        bought=enemy06.procure(self.enemy,2,self.territory,CONFIG)
        self.assertEqual(bought['airframes'][0]['model'],'MiG-21Bis')
        self.assertEqual(enemy06.procure(bought,3,self.territory,CONFIG),bought)
        self.assertEqual(len(enemy06.procure(bought,62,self.territory,CONFIG)['airframes']),2)

    def test_captured_airbase_and_budget(self):
        bought = enemy06.procure(self.enemy, 300, self.territory, CONFIG)
        key = bought['airframes'][0]['base']
        territory = dict(self.territory, **{key: 'blue'})
        self.assertEqual(enemy06.reserves(bought, territory), [])
        self.assertEqual(enemy06.procure(dict(bought, cash=0), 600, territory, CONFIG)['airframes'],
                         bought['airframes'])
        all_captured = dict(self.territory)
        for key in enemy06.AIRBASES:
            all_captured[key] = 'blue'
        self.assertEqual(enemy06.procure(bought, 600, all_captured, CONFIG), bought)

    def test_legacy_ledger_migration(self):
        legacy = dict(self.enemy)
        del legacy['airframes']
        self.assertEqual(enemy06.initial({'seconds': 0, 'enemy': legacy}, CONFIG), self.enemy)


    def test_settings_and_bomber_defaults(self):
        settings = enemy06.default_settings()
        self.assertEqual(enemy06.validate_settings(settings), settings)
        neutral = sorted(k for k, v in self.territory.items() if v == 'neutral')
        territory = dict(self.territory)
        for key in neutral[:30]:
            territory[key] = 'blue'
        stage = enemy06.progression(territory, settings)
        self.assertEqual(stage['targets']['bomber'], 3)
        self.assertEqual(stage['preferred']['bomber'], ('Tu-95MS',))
        settings['tiers'][1]['threshold'] = 3
        settings['tiers'][0]['roles']['transport']['count'] = 0
        settings['tiers'][0]['roles']['fighter']['count'] = 0
        settings['tiers'][0]['roles']['strike']['count'] = 0
        settings['tiers'][0]['roles']['recon']['count'] = 0
        settings['tiers'][0]['roles']['bomber'] = dict(count=1, models=['Tu-160'])
        settings['buyInterval'] = 60
        bought = enemy06.procure(self.enemy, 60, self.territory, CONFIG, settings)
        self.assertEqual(bought['airframes'][0]['model'], 'Tu-160')
        self.assertEqual(enemy06.validate(bought, CONFIG, 60, []), bought)
        settings['tiers'][0]['roles']['bomber']['models'] = ['MiG-21Bis']
        with self.assertRaises(ValueError):
            enemy06.validate_settings(settings)


    def test_advanced_aircraft_available_early_and_commitment_separate(self):
        settings = enemy06.default_settings()
        stage = enemy06.progression(self.territory, settings)
        self.assertIn('Su-27', stage['preferred']['fighter'])
        self.assertIn('J-11A', stage['preferred']['fighter'])
        self.assertEqual(stage['commitment']['advancedFighters'], 10)
        row = dict(model='Su-27', role='fighter')
        self.assertEqual(enemy06.commitment_preview(row, stage), 10)
        settings['tiers'][0]['commitment']['advancedFighters'] = 0
        stage = enemy06.progression(self.territory, settings)
        self.assertIn('Su-27', stage['preferred']['fighter'])
        self.assertEqual(enemy06.commitment_preview(row, stage), 0)
        settings['tiers'][0]['commitment']['advancedWeapons'] = 101
        with self.assertRaises(ValueError):
            enemy06.validate_settings(settings)

    def test_escalation_keeps_operational_fighter_option(self):
        territory=dict(self.territory)
        for key in [k for k,v in territory.items() if v=='neutral'][:15]:
            territory[key]='blue'
        state=dict(self.enemy,cash=1000000,airframes=[
            dict(at=60,base=next(iter(enemy06.AIRBASES)),model='Mi-8MT',role='transport',cost=65000,tier=1)])
        bought=enemy06.procure(state,120,territory,CONFIG)
        self.assertIn(bought['airframes'][-1]['model'],enemy06.progression(territory)['unlocked']['fighter'])

    def test_procurement_builds_same_model_squadrons_together(self):
        cheap=dict(CONFIG,aircraft_prices={model:1 for models in enemy06.ROLE_MODELS.values() for model in models})
        state=dict(self.enemy,cash=CONFIG['starting_cash'],airframes=[])
        for minute in range(1,5):
            state=enemy06.procure(state,minute*60,self.territory,cheap)
        self.assertEqual(len(state['airframes']),4)
        self.assertEqual(len({row['model'] for row in state['airframes']}),1)
        self.assertEqual(len({row['base'] for row in state['airframes']}),1)

    def test_reserve_targets_are_not_aircraft_count_limits(self):
        cheap=dict(CONFIG,aircraft_prices={model:1 for models in enemy06.ROLE_MODELS.values() for model in models})
        state=dict(self.enemy,cash=CONFIG['starting_cash'],airframes=[])
        target=enemy06.progression(self.territory)['target']
        for minute in range(1, target+5):
            state=enemy06.procure(state,minute*60,self.territory,cheap)
        self.assertGreater(len(state['airframes']),target)
        self.assertEqual(enemy06.validate(state,cheap,(target+5)*60,[]),state)

    def test_default_procurement_upgrade(self):
        self.assertEqual(enemy06.validate_settings(enemy06.default_settings(legacy=True)),enemy06.default_settings())
        self.assertEqual(enemy06.progression(self.territory)['target'],18)
        self.assertEqual(enemy06.default_settings()['buyInterval'],60)
        legacy=enemy06.default_settings(legacy=True)
        legacy['buyInterval']=180
        self.assertEqual(enemy06.validate_settings(legacy)['buyInterval'],180)

    def test_legacy_settings_keep_custom_models_and_gain_commitment(self):
        settings = enemy06.default_settings()
        for tier in settings['tiers']:
            del tier['commitment']
        settings['tiers'][0]['roles']['fighter']['models'] = ['MiG-21Bis']
        migrated = enemy06.validate_settings(settings)
        self.assertEqual(migrated['tiers'][0]['roles']['fighter']['models'], ['MiG-21Bis'])
        self.assertEqual(migrated['tiers'][0]['commitment']['advancedFighters'], 10)


if __name__ == '__main__':
    unittest.main()
