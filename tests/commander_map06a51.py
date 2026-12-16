"""Current-release map placement and save policy checks."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06,territory06,release,commander03,campaign04
from debug_bridge import DebugBridge

items=[dict(recipe='m113',x=1,z=-2,heading=90),dict(recipe='m113',x=30,z=40,heading=180)]
assert ground06.commander_order(dict(action='place',site=0,items=items))==('place','P0;m113:1:-2:90;m113:30:40:180')
assert ground06.commander_order(dict(action='move',group=1,x=4,z=-5))==('move','M1:4:-5')
for q in [dict(action='place',site=0,items=[dict(items[0],heading=360)]),dict(action='place',site=0,items=items*13),dict(action='place',site=0,items=[dict(items[0],recipe='roland')])]:
    try: ground06.commander_order(q)
    except ValueError: pass
    else: raise AssertionError(q)
records=[dict(id=i,site=ground06.HQ,recipe='m113',alive=True,x=r['x'],z=r['z'],heading=0,health=10000,manual_group=1) for i,r in enumerate(items,1)]
assert ground06.parse(ground06.wire(records),territory06.opening())==records
assert ground06.hq_spent(records)==240
assert ground06.advance(records,records,territory06.opening())==records
site=next(s for s in territory06.SITES if s['kind']=='airbase')
session='a'*32
line=release.prefix()+f"airbase layout {session} {site['id']} r:{int(site['x'])}:{int(site['z'])}:0:2000:40|p:{int(site['x'])}:{int(site['z'])}".encode()
layout=DebugBridge.airbase_layouts(None,session,[line])
assert layout[site['id']]['runways'][0]['length']==2000
assert layout[site['id']]['parking']
assert DebugBridge.airbase_layouts(None,'b'*32,[line])=={}
assert release.DISPLAY==(release.CURRENT,)
assert commander03.parse_tail(b'[STASI-06a50] elapsed=30 heartbeat Rayak | stock=A-10A:2 | occupied=0 | parked=0 | held=0 | lost=0\n') is None
try: campaign04.validate({'version':5,'release':'old'})
except ValueError: pass
else: raise AssertionError('Older save accepted')
print('Exact map group, costs, wire, layout and release policy passed')
