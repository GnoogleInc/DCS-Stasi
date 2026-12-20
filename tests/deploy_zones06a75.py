"""Typed deploy orders, session-bound wire and saved construction accounting."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"rebuild"))
import ground06,release,debug_bridge,territory06
site=int(ground06.HQ)
q=dict(action='place',zone=2,site=site,revision=3,components=[dict(recipe='abrams',count=4)])
assert ground06.commander_order(q)==('place',f'PZ2:3:{site};abrams:4')
try: ground06.commander_order(dict(q,components=[dict(recipe='abrams',count=25)]))
except ValueError: pass
else: raise AssertionError('Unbounded quantity accepted')
session='a'*32
line=release.prefix()+f'deploy zones {session} 2:{site}:3:0:0:100:0:100:100'.encode()
bridge=object.__new__(debug_bridge.DebugBridge)
assert bridge.deploy_zones(session,[line])==[dict(id=2,site=site,revision=3,vertices=[[0,0],[100,0],[100,100]])]
assert bridge.deploy_zones('b'*32,[line])==[]
other=next(str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and str(s['id'])!=ground06.HQ)
r=dict(id=1,site=other,recipe='abrams',alive=True,x=0,z=0,heading=0,health=10000,manual_group=1)
territory=dict(territory06.opening(),**{other:'blue'})
assert ground06.advance([], [r],territory)==[r]
assert ground06.hq_spent([r])==ground06.RECIPES['abrams']['points']
assert ground06.parse(ground06.wire([r]),territory)==[r]
print('Deploy order, log report and captured location supply accounting passed')
