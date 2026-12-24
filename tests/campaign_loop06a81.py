"""Exercise a paid flight, damaged facility, actual save file and next host."""
from pathlib import Path
import json, sys, tempfile
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import campaign04, debug_bridge, economy05, enemy06, enemy_counter18, ground06, inventory05, territory06, world04, release
from manage04 import CONFIG

start = territory06.opening()
hq = ground06.HQ
target = next(k for k,v in start.items() if v=='neutral')
factories = [str(s['id']) for s in territory06.SITES if s['kind']=='factory']
factory = next(k for k in factories if start[k]=='neutral')
airbase = next(iter(enemy06.AIRBASES))
assert hq not in enemy_counter18.ELIGIBLE and airbase in enemy_counter18.ELIGIBLE
assert economy05.policy(CONFIG,start)['rate']==5000
assert enemy06.policy(CONFIG,start)['rate']==140500
for n,discount in enumerate((0,10,12,14,16,18,20,20)):
    held = dict(start,**dict.fromkeys(factories[:n],'blue'))
    assert economy05.policy(CONFIG,held)['factory_discount']==discount
    assert economy05.policy(CONFIG,economy05.productive(held,dict.fromkeys(factories,900)))['factory_discount']==0
assert enemy06.progression(held)['modernizationPercent']==7
state=enemy06.initial(dict(seconds=0,fleet='new'),CONFIG)
state['operations']={str(r['at']):'l' for r in state['airframes']}
purchase=enemy06.procure(state,1800,start,CONFIG)
assert len(purchase['airframes'])>len(state['airframes'])
assert purchase['airframes'][-1]['discount']==16
enemy06.validate_airframes(purchase['airframes'],CONFIG,1800)
assert ground06.FARP_SITE_OFFSET>max(map(int,start))
rows=[dict(id=i,site=hq,recipe='abrams',alive=False,x=i,z=0,heading=0,health=0,manual_group=i,zone=1)
      for i in range(1,ground06.LIMIT+1)]
assert ground06.parse(ground06.wire(rows),start)==rows
with tempfile.TemporaryDirectory() as folder:
    bridge=debug_bridge.DebugBridge(SimpleNamespace(path=Path(folder)/'Logs'/'dcs.log'),[])
    c=bridge.campaign=campaign04.Campaign(bridge)
    c.begin('abc')
    key='a'*32
    order=dict(id=key,action='capture',kind='CaptureAir-'+target,status='submitted',cost=15000,basket={},mass=0)
    book=bridge.root/('market-'+c.session+'.json')
    book.write_text(json.dumps(dict(session=c.session,orders=[order])))
    trip=key+':'+target+':air:60:-2100:3000:800:900'
    record='none~none~'+trip+'~'+factory+':1860~v:20000:10000:1:0:1:0:0:0|r:'+hq+':960'
    stock=inventory05.counts(inventory05.stock_for(dict(orders=[])))
    raw=';'.join(['a:A-10A',key+':applied','','','','none',factory,stock,record,'none'])
    c.commit(60,raw)
    assert c.economy['cash']==CONFIG['starting_cash']-30000
    before=json.loads(json.dumps(c.enemy['commander']))
    c.begin('def')
    assert c.enemy['commander']==before
    assert '~P:' in c.enemy_manifest.read_text()
    assert record in c.packet.read_text()
    assert c.inventory_view['charters'][0]['site']==int(target)
    assert c.services["saved"]==1 and c.services["repairs"]=={"r"+hq:960}
    assert c.outages=={factory:1860}
    assert c.player_budget.read_text().split('|')[3]=='0'
    c.commit(120,raw.replace(key+':applied','').replace(trip,'none'))
    assert c.economy['cash']==CONFIG['starting_cash']-30000
    c.begin('fff')
    assert trip not in c.packet.read_text()
print('Campaign economy, Red purchase, full ledger, paid charter, outage and rehost passed')
