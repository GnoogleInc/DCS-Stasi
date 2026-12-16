import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06,territory06,release
from debug_bridge import DebugBridge
site=int(next(k for k,v in territory06.opening().items() if v=='neutral'))
job='a'*32;session='b'*32
q=dict(action='capture_route',site=site,job=job,revision=1,nextPoint=2,waypoints=[dict(x=123,z=-456)])
assert ground06.commander_order(q)==('capture_route',f'W{site}:{job}:1:2;123:-456')
assert ground06.commander_order(dict(q,waypoints=[]))[1].endswith(';none')
for bad in [dict(q,waypoints=[dict(x=1.2,z=2)]),dict(q,job='bad'),dict(q,nextPoint=1),dict(q,waypoints=[dict(x=0,z=0)]*13)]:
    try: ground06.commander_order(bad)
    except ValueError: pass
    else: raise AssertionError(bad)
def line(s):return release.prefix()+s.encode()
rows=[line(f'capture route {session} 100 {site} {job} 1 flying 2 0:0:500 0:0:500,123:-456:500,600:700:500'),line(f'capture routes {session} 100 {job}')]
get=lambda lines,elapsed=105:DebugBridge.capture_routes(None,session,elapsed,lines)
r=get(rows)[0]
assert r['job']==job and r['waypoints'][1]==dict(x=123,z=-456,y=500)
assert not get(rows,200) and not get(rows[1:])
assert not get(rows+[line(f'capture routes {session} 105 none')])
print('Capture route wire and live report passed')
