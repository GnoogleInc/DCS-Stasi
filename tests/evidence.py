import sys, json, zlib
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from evidence import sessions,checkpoint
data=json.dumps(dict(zones={},warehouses={},antistasi=dict(fleet={},orders={},cash=1))).encode()
crc=zlib.adler32(data)
prefix=('AS25|64-%d-%d|'%(crc%65536,crc//65536)).encode()
lines=[prefix+b'1|2|'+data[:25]+b'|END',prefix+b'2|2|'+data[25:]+b'|END',prefix+b'DONE|2|END']
assert len(list(checkpoint(lines)))==1
for bad in [lines[1:], lines[:2], [lines[0],lines[1].replace(b'1}',b'2}'),lines[2]]]:
    assert not list(checkpoint(bad))
raw=b'WORLDGENERAL loading mission from: "x/a.miz"\nevent:type=mission start\nevent:type=mission end,t=1.5,\nsimulation stopped, state=ssIdle\nWORLDGENERAL loading mission from: "b.miz"\n# C0000005 ACCESS_VIOLATION'
a,b=sessions(raw)['sessions']
assert a['normal_end_observed'] and not b['normal_end_observed']
assert not sessions(b'WORLDGENERAL loading mission from: "c.miz"\n=== Log closed.')['sessions'][0]['normal_end_observed']
print('PASS: split sessions and reject incomplete or corrupt checkpoints')
