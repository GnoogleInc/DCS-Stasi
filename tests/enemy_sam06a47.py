"""Game-only live retreat status and transport observer receipt."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import release, enemy_intel13, territory06
from debug_bridge import DebugBridge
s='a'*32
base=release.prefix()+f'red live flight {s} 1 returning 100 10 80 qrf 3 returning routine 5000 130 130'.encode()
assert DebugBridge.enemy_live_flights(None,s,101,[base+b' sam-avoidance'])['1']['returnReason']=='sam-avoidance'
assert 'returnReason' not in DebugBridge.enemy_live_flights(None,s,101,[base])['1']
assert DebugBridge.enemy_live_flights(None,s,101,[base+b' arbitrary'])=={}
site=next(iter(territory06.opening()))
rows=[dict(at=42,role='transport')]
report=enemy_intel13.merge({},f'{site}:42:100:0:1:1',rows,100)
assert report[site]['airDefence']==1
print('Live avoidance status and native transport intelligence receipt passed')
