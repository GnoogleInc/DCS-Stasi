"""Role-aware game home inventory and queue diagnostics."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_regions25 as regions
import territory06, release
from debug_bridge import DebugBridge
territory=territory06.opening()
bases=[k for k,v in territory.items() if v=='red' and regions.SITES[k]['kind']=='airbase']
a=bases[0]
b=next(k for k in bases if regions.region(k)!=regions.region(a))
active=[dict(base=a,role='fighter',at=1),dict(base=b,role='recon',at=2)]
assert regions.base_rank(b,active,{},'fighter')<regions.base_rank(a,active,{},'fighter')
assert regions.base_rank(a,active,{},'recon')<regions.base_rank(b,active,{},'recon')
report={r['region']:r for r in regions.summary(dict(airframes=active,operations={'2':'r'}),100,territory)}
assert report[regions.label(regions.region(a))]['fighterReserves']==1
assert report[regions.label(regions.region(b))]['reconReserves']==0
assert report[regions.label(regions.region(b))]['active']==1
session='a'*32
raw=release.prefix()+f'red objectives {session} 100 queue:cap:{a}:100:awaiting-payment:baseline-coverage|queue:qrf:{b}:80:reserved-baseline:reported-disturbance'.encode()
rows=DebugBridge.enemy_objectives(None,session,100,[raw])
assert len(rows)==2 and rows[0]['domain']=='queue' and rows[1]['status']=='reserved-baseline'
assert not DebugBridge.enemy_objectives(None,session,200,[raw])
print('Game role distribution, reserve availability and live paid queue status passed')
