"""Game capture charter billing and persistent infantry records."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g,territory06,economy05
from manage04 import CONFIG
territory=territory06.opening()
site=next(k for k,v in territory.items() if v=='neutral')
assert g.commander_order(dict(action='capture',site=int(site),mode='air'))==('capture','C'+site+':A')
assert g.capture_kind('CaptureGround-'+site)==('ground',site)
o=dict(id='a'*32,action='capture',kind='CaptureAir-'+site,basket={},mass=0,cost=g.CAPTURE_COST['air'],status='collected')
assert economy05.balance([o],0,CONFIG)==CONFIG['starting_cash']-g.CAPTURE_COST['air']
assert economy05.balance([dict(o,status='rejected')],0,CONFIG)==CONFIG['starting_cash']
records=[dict(id=i,site=g.HQ,recipe=k,alive=True,x=i*30,z=1,heading=0,health=10000) for i,k in enumerate(g.PACKAGES['capture_team'],1)]
assert len(records)==4 and g.parse(g.wire(records),territory)==records and g.spent(records)==0
print('Capture charter quote, billing and persistent team passed')
