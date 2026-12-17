"""Red treasury and intelligence regression coverage."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import enemy06
import enemy07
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


    def test_policy_does_not_escalate_with_capture(self):
        available = sorted(k for k,v in self.territory.items() if v=='neutral')
        for count in (0,5,15,30,50):
            territory=dict(self.territory)
            for key in available[:count]:
                territory[key]='blue'
            stage=enemy06.progression(territory)
            self.assertEqual(stage['target'],25)
            self.assertEqual(stage['tier'],1)
            self.assertEqual(stage['captured'],count)
            self.assertIn('J-11A',stage['preferred']['fighter'])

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
        self.assertEqual(stage['targets']['bomber'], 2)
        self.assertEqual(stage['preferred']['bomber'], ('Tu-95MS','Tu-160'))
        settings['tiers'][0]['roles']['transport']['count'] = 0
        settings['tiers'][0]['roles']['fighter']['count'] = 0
        settings['tiers'][0]['roles']['strike']['count'] = 0
        settings['tiers'][0]['roles']['recon']['count'] = 0
        settings['tiers'][0]['roles']['awacs']['count'] = 0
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
        self.assertEqual(stage['commitment']['advancedFighters'], 0)
        stage = enemy06.progression(self.territory, settings, seconds=36000)
        self.assertEqual(stage['commitment']['advancedFighters'], 100)
        row = dict(model='Su-27', role='fighter')
        self.assertEqual(enemy06.commitment_preview(row, stage), 100)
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

    def test_awacs_is_owned_and_paid_replacement(self):
        from campaign04 import CONFIG as full_config
        state=enemy06.initial({'seconds':0,'fleet':'new'},full_config)
        awacs=next(row for row in state['airframes'] if row['role']=='awacs')
        self.assertEqual(awacs['model'],'A-50')
        self.assertIn(b':A-50:a',enemy07.manifest('a'*32,state,self.territory))
        state=dict(state,operations={str(awacs['at']):'l'})
        state=enemy06.advance(state,0,600,self.territory,[],[],full_config)
        bought=enemy06.procure(state,600,self.territory,full_config)
        self.assertEqual(bought['airframes'][-1]['model'],'A-50')
        self.assertEqual(state['cash']-bought['cash'],full_config['aircraft_prices']['A-50'])

    def test_time_modernisation_and_replacement_cohorts(self):
        from campaign04 import CONFIG as full_config
        state=enemy06.initial({'seconds':0,'fleet':'new'},full_config)
        fighters=[a for a in state['airframes'] if a['role']=='fighter']
        self.assertEqual({a['model'] for a in fighters},{'MiG-21Bis'})
        self.assertEqual({a['model'] for a in state['airframes'] if a['role']=='strike'},{'L-39ZA','Su-25'})
        state=dict(state,cash=10**7,operations={str(fighters[0]['at']):'l'})
        for seconds,expected in ((60,{'MiG-21Bis'}),(18000,{'MiG-29A'}),(36000,{'MiG-29S','Su-27','J-11A'})):
            purchased=enemy06.procure(state,seconds,self.territory,full_config)
            self.assertIn(purchased['airframes'][-1]['model'],expected)
            self.assertEqual(purchased['cash'],state['cash']-purchased['airframes'][-1]['cost'])
            self.assertEqual(purchased['airframes'][:-1],state['airframes'])
        self.assertEqual(enemy06.progression(self.territory,seconds=18000)['commitment']['advancedWeapons'],50)

    def test_opening_inventory_and_paid_loss_replacement(self):
        from campaign04 import CONFIG as full_config
        state=enemy06.initial({'seconds':0,'fleet':'new'},full_config)
        self.assertEqual(len(state['airframes']),25)
        self.assertEqual([a['model'] for a in state['airframes'] if a['role']=='awacs'],['A-50'])
        self.assertEqual(state['cash'],full_config['starting_cash'])
        self.assertEqual(enemy06.validate(state,full_config,0,[]),state)
        self.assertEqual(enemy06.procure(state,60,self.territory,full_config),state)
        lost=next(row for row in state['airframes'] if row['role']=='fighter')
        state=dict(state,operations={str(lost['at']):'l'})
        state=enemy06.advance(state,0,600,self.territory,[],[],full_config)
        bought=enemy06.procure(state,600,self.territory,full_config)
        self.assertEqual(len(bought['airframes']),26)
        self.assertGreater(bought['airframes'][-1]['cost'],0)
        self.assertEqual(state['cash']-bought['cash'],bought['airframes'][-1]['cost'])
        self.assertEqual(enemy06.validate(bought,full_config,600,[]),bought)
        self.assertEqual(enemy06.procure(bought,720,self.territory,full_config),bought)


if __name__ == '__main__':
    unittest.main()

