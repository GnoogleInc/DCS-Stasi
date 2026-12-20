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
line=release.prefix()+f'deploy zones {session} 1 2,128'.encode()
row=release.prefix()+f'deploy zone {session} 1 2 {site} 3 1:0:0,2:100:0,3:100:100 0:0,100:0,100:100'.encode()
partial=release.prefix()+f'deploy zone {session} 1 128 0 4 1:100:100 none'.encode()
bridge=object.__new__(debug_bridge.DebugBridge)
assert bridge.deploy_zones(session,[row,partial,line])==[dict(id=2,site=site,revision=3,points=[dict(corner=1,x=0,z=0),dict(corner=2,x=100,z=0),dict(corner=3,x=100,z=100)],vertices=[[0,0],[100,0],[100,100]]),dict(id=128,site=0,revision=4,points=[dict(corner=1,x=100,z=100)],vertices=[])]
assert bridge.deploy_zones('b'*32,[row,partial,line])==[]
assert bridge.deploy_zones(session,[row,line])==[]
assert ground06.commander_order(dict(action='zone_edit',zone=128,revision=0,points=[dict(x=30,z=-20)]))==('zone_edit','Z128:0;30:-20')
assert ground06.commander_order(dict(action='zone_edit',zone=128,revision=4,points=[]))==('zone_edit','Z128:4;none')
other=next(str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and str(s['id'])!=ground06.HQ)
r=dict(id=1,site=other,recipe='abrams',alive=True,x=0,z=0,heading=0,health=10000,manual_group=1)
territory=dict(territory06.opening(),**{other:'blue'})
assert ground06.advance([], [r],territory)==[r]
assert ground06.hq_spent([r])==ground06.RECIPES['abrams']['points']
assert ground06.parse(ground06.wire([r]),territory)==[r]
print('Deploy order, log report and captured location supply accounting passed')
