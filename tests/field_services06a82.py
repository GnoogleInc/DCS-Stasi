"""Field service ledgers, damaged base procurement and Commander orders."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import operations, enemy06, territory06, ground06, transport07
from manage04 import CONFIG

def reject(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return
    raise AssertionError('Accepted invalid input')

ground=[dict(id=1,recipe='farp',alive=True,site=ground06.HQ)]
cargo=[dict(id=1,amount=250,state='loaded',destination=0)]
start=operations.validate(dict(seconds=0))
wire='v:20000:10000:1:0:2:630:1:650|p:2:-100:200:3600:1|a:1|f:1:1:120:-130:30|r:'+ground06.HQ+':930'
services=operations.parse(wire,60,ground,cargo)
assert services['pilots'][2]['onboard'] and services['flight']['site']==1
reject(operations.parse,wire,60,ground,[])
reject(operations.parse,wire,60,ground,[dict(cargo[0],state='lost')])
for invalid in ('|a:1','|','|w:123456:10','|p:2:1:1:10:0','|l:61'):
    reject(operations.parse,wire+invalid,60,ground,cargo)
account,due=operations.settle(start,services,dict(cash=11000),'blue',0,10000)
assert account==dict(cash=10000,adjustment=-1000) and due==14000
account,due=operations.settle(services,services,dict(account,cash=30000),'blue',due,10000)
assert account==dict(cash=16000,adjustment=-15000) and not due
assert operations.settle(services,services,account,'blue',0)==(account,0)
reject(operations.settle,services,start,account,'blue',0)
delivered=transport07.advance(cargo,[dict(cargo[0],state='delivered',destination=1)],ground)
assert transport07.stock(delivered,ground)=={1:250} and transport07.debit(delivered)==250
for flag in (True,False):
    assert ground06.commander_order(dict(action='resupply',unit=1,enabled=flag))==('resupply','A1:'+str(int(flag)))
reject(ground06.commander_order,dict(action='resupply',unit=1,enabled=1))
territory=territory06.opening()
enemy=enemy06.initial(dict(seconds=0,fleet='new'),CONFIG)
enemy['operations']={str(r['at']):'l' for r in enemy['airframes']}
assert enemy06.procure(enemy,1800,territory,CONFIG,blocked_bases=enemy06.AIRBASES)==enemy
purchase=enemy06.procure(enemy,1800,territory,CONFIG,regroup=True)
assert len(purchase['airframes'])>len(enemy['airframes']) and purchase['airframes'][-1]['role']=='fighter'
print('Service validation, debt, reserved funds, automatic freight, orders and Red recovery passed')
