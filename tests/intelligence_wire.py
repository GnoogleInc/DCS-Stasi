import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge
import release
session='a'*32
prefix=release.prefix()+f'red intel {session} 100 2 2 2 2 1 2 0 0 '.encode()
line=prefix+b'1:0:1:1:Tank:Drone:234:567:1|2:0:1:1:Truck:Drone:-:-:0'
r=DebugBridge.red_intelligence(None,session,100,[line])
assert r['rows'][0]['ranged'] is True and r['rows'][1]['ranged'] is False
legacy=prefix+b'1:0:1:1:Tank:Drone:234:567|2:0:1:1:Truck:Drone:-:-'
assert DebugBridge.red_intelligence(None,session,100,[legacy])['rows'][0]['ranged'] is None
assert DebugBridge.red_intelligence(None,session,100,[line[:-1]+b'2']) is None
print('Red intelligence diagnostic wire verified')
