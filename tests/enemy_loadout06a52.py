"""Game profile preference remains limited by the shared campaign treasury."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy06,enemy_loadout09 as loadout,enemy_ammo08 as ammo,territory06
base=sorted(ammo.BASES)[0]
territory=territory06.opening()
config=dict(starting_cash=10000,cash_reserve=1000,catalog={
    'r3s':dict(kind='weapon',item='weapons.missiles.R-3S',price=400),
    'r60':dict(kind='weapon',item='weapons.missiles.R-60',price=700)})
state=dict(cash=10000,airframes=[dict(at=300,base=base,model='MiG-21Bis',role='fighter')])
commitment=enemy06.default_settings()['tiers'][0]['commitment']
assert commitment['advancedWeapons']==100
paid,grants=loadout.authorize(state,{'300':'1'},{},territory,config,commitment={'advancedWeapons':100},seconds=60)
assert grants['300']['profile']=='r60' and paid['cash']==8600
paid,grants=loadout.authorize(dict(state,cash=1900),{'300':'1'},{},territory,config,commitment={'advancedWeapons':100},seconds=60)
assert grants['300']['profile']=='r60_sparse' and paid['cash']==1200
print('Upgraded game preset preference and budget fallback passed')

# Early and late game select different compatible profiles; reduced budget
# can still issue the sparse variant, never without charging it.
paid,grants=loadout.authorize(state,{'300':'1'},{},territory,config,commitment={'advancedWeapons':0},seconds=60)
assert grants['300']['profile']=='r3s_sparse' and paid['cash']==9600
for key,p in loadout.PROFILES.items():
    if key.endswith('_sparse'):
        full=loadout.PROFILES[key[:-7]]
        assert loadout.count(p)<loadout.count(full)
