"""Regression for on-demand paid game loadouts."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_ammo08 as ammo
import enemy_loadout09 as loadout
import territory06
import release,world04

base=sorted(ammo.BASES)[0]
territory=territory06.opening()
config=dict(starting_cash=10000,cash_reserve=1000,catalog={
    'r3s':dict(kind='weapon',item='weapons.missiles.R-3S',price=400),
    'r60':dict(kind='weapon',item='weapons.missiles.R-60',price=400)})
state=dict(cash=10000,airframes=[dict(at=300,base=base,model='MiG-21Bis',role='fighter')])
paid,grants=loadout.authorize(state,{'300':'1'},{},territory,config,seconds=60)
assert grants and paid['cash']==9200
assert ammo.summary(paid,territory,config)['stock']==0
assert ammo.validate(paid['ammo'],paid['airframes'],config,60)==800
assert loadout.authorize(paid,{'300':'1'},grants,territory,config,seconds=61)==(paid,grants)
again,grants2=loadout.authorize(paid,{'300':'2'},{},territory,config,seconds=120)
assert again['cash']==8400 and grants2
assert again['ammo']['issues']['300']['serial']==2
assert ammo.validate(again['ammo'],again['airframes'],config,120)==1600
sparse, sparse_grants=loadout.authorize(dict(state,cash=1500),{'300':'1'},{},territory,config,seconds=60)
assert sparse_grants and sparse['cash']==1100
assert loadout.authorize(dict(state,cash=1300),{'300':'1'},{},territory,config,seconds=60)[1]=={}
# Existing pre-paid ammunition is issued without another purchase.
prepaid=ammo.procure(state,300,territory,config,25)
prior=prepaid['cash']
loaded,_=loadout.authorize(prepaid,{'300':'1'},{},territory,config,seconds=301)
assert loaded['cash']==prior
# Campaign uses the generated maximum skill, while civilian AI retains its own.
assert 'skill="Excellent"' in (Path(__file__).resolve().parents[1]/'rebuild/lua/enemy_flights.lua').read_text()
assert 'skill="High"' in (Path(__file__).resolve().parents[1]/'rebuild/lua/civilian_traffic.lua').read_text()
assert b'skill="Excellent"' in world04.patch_runtime(release.RUNTIME.read_bytes())
print('AI loadout charges, duplicate grant, reserve, prepaid stock and skill passed')
