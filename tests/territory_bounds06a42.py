import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge
import release
s='a'*32
line=release.prefix()+f'airbase bounds {s} 131:-130000:4000:1500:-131000:3500:-129000:3500:-129000:4500:-131000:4500'.encode()
r=DebugBridge.airbase_bounds(None,s,[line]);assert r[131]['shape']==2 and len(r[131]['vertices'])==4
assert not DebugBridge.airbase_bounds(None,'b'*32,[line])
assert not DebugBridge.airbase_bounds(None,s,[line.replace(b'1500:',b'5:')])
print('Live bounds wire and session validation passed')
