"""Game construction catalogue, command wire, and assigned-point reporting."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g,release
from debug_bridge import DebugBridge
for k in ('scud','iskander'):
    assert g.MANUAL[k]['fireSupport'] and g.RECIPES[k]['points']>0
    assert g.PACKAGES[k]==[k]
assert g.MANUAL['iskander']['native']=='CHAP_9K720_HE'
for k in ('rocket_m270','rocket_grad','artillery_m109'):
    assert k not in g.MANUAL and k not in g.RECIPES
q=dict(action='fire_order',unit=1,points=[dict(x=123,z=-456)])
assert g.commander_order(q)==('fire_order','F1;123:-456')
assert g.commander_order(dict(q,points=[]))==('fire_order','F1;none')
for bad in (dict(q,unit=0),dict(q,points=[dict(x=1.2,z=2)]),dict(q,points=q['points']*9)):
    try:g.commander_order(bad)
    except ValueError:pass
    else:raise AssertionError(bad)
session='a'*32
def line(s):return release.prefix()+s.encode()
lines=[line(f'fire order {session} 100 1 123:-456'),line(f'fire orders {session} 100 1')]
get=lambda rows,elapsed=105:DebugBridge.fire_orders(None,session,elapsed,rows)
assert get(lines)=={1:q['points']}
assert not get(lines[1:]) and not get(lines,200)
assert not get(lines+[line(f'fire orders {session} 105 none')])
print('Game fire support catalogue, typed command and live report passed')
