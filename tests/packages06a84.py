"""Paid DCS loadout, duplicate receipt, role separation and Commander wire."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy06, enemy07, enemy_loadout09 as loads, enemy_ammo08, territory06, debug_bridge, release
from manage04 import CONFIG

world=territory06.opening()
row=dict(model='Su-25T',role='strike',base=min(enemy06.AIRBASES),tier=1,at=120,cost=CONFIG['aircraft_prices']['Su-25T'])
red=dict(airframes=[row],cash=10000000)
_,requests=loads.split('none~120:7:s')
paid,grants=loads.authorize(red,requests,{},world,CONFIG,seconds=125)
assert grants=={'120':dict(nonce='7',profile='su25t_sead')}
assert paid['ammo']['issues']['120']['basket']=={'w_x_25mp':2}
assert red['cash']-paid['cash']==2*CONFIG['catalog']['w_x_25mp']['price']
assert loads.authorize(paid,requests,grants,world,CONFIG,seconds=130)==(paid,grants)
assert loads.authorize(dict(red,cash=0),requests,{},world,CONFIG,seconds=130)[1]=={}
normal,ordinary=loads.authorize(red,{'120':'7'},{},world,CONFIG,seconds=125)
assert 'w_x_25mp' not in normal['ammo']['issues']['120']['basket']
assert loads.authorize(paid,{'120':'7'},grants,world,CONFIG,seconds=130)==(paid,{})
assert loads.authorize(dict(red,airframes=[dict(row,model='Su-25')]),requests,{},world,CONFIG,seconds=125)[1]=={}
assert loads.wire(grants)=='120:7:su25t_sead'
enemy_ammo08.validate(paid['ammo'],[row],CONFIG,125)
session='a'*32
results=enemy07.merge_outcomes({},'120:sead:1:0:0:0:1:0:0|120:escort:0:1:0:0:0:1:1',session,[row])
assert enemy07.outcome_summary(results)['sead']['returned']==1
assert enemy07.outcome_summary(results)['escort']['lost']==1
for name in ('sead','escort'):
    message=release.prefix()+f'red live flight {session} 120 airborne 90 5 95 {name} 131 strike routine 2500 180 165 group=abc loadout=su25t_sead'.encode()
    assert debug_bridge.DebugBridge.enemy_live_flights(None,session,90,[message])['120']['job']==name
print('Specialised paid store requests, replay, aircraft restrictions and Commander flight telemetry passed')
opening=enemy06.initial({'seconds':0,'fleet':'new'},CONFIG)
opening.update(cash=10000000,intel={'131':dict(air=0,ground=1,airDefence=1,seconds=3600)})
special=enemy06.procure(opening,3600,world,CONFIG)
assert special['airframes'][-1]['model']=='Su-25T' and special['cash']<opening['cash']
assert enemy06.procure(special,3720,world,CONFIG)==special
assert enemy06.procure(opening,3600,world,CONFIG,regroup=True)==opening
assert enemy06.procure(opening,5600,world,CONFIG)==opening
custom=enemy06.default_settings()
custom['tiers'][0]['roles']['strike']['models']=['Su-25']
assert enemy06.procure(opening,3600,world,CONFIG,custom)==opening
print('Paid specialist, stale reports, regroup and custom force limits passed')
import operations
assert operations.parse(operations.EMPTY+'|s:131:610',10,[],[])['sead']=={131:610}
fighter=next(r for r in special['airframes'] if r['role']=='fighter')
replaced=enemy06.procure(dict(special,operations={str(fighter['at']):'l'}),3720,world,CONFIG)
assert replaced['airframes'][-1]['role']=='fighter'
