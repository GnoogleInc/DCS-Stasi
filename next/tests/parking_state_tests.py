"""Saved association, cache freshness and candidate source assembly fixtures."""
from pathlib import Path
import sys
import zlib
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from parking_state import ParkingCache,saved_associations,review_associations,reservation_view
from parking_candidate import prepare,SETUP,POLL,RESERVE,MARK
S='a'*32
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

def frame(seq=1,seconds=100,raw=b'1:104:0:0:0:1|2:72:0:0:0:0'):
    p=f'[STASI-06a30] parking1 {S} {seq} 131 {seconds} '.encode()
    return [p+b'1 '+raw+b'!',p+f'end 1 {zlib.adler32(raw):08x}'.encode()]

data={'fleet':'a:A-10A|o:Su-25T|l:MiG-21Bis|a:F-15C','world':{'stands':{'1':1,'2':2,'4':3}}}
a=saved_associations(data)
check([x.serial for x in a]==[1,2,4])
check(a[1].state=='o' and a[1].model=='Su-25T')
for bad in ({'1':1,'2':1},{'3':3},{'01':2},{'5':3},{'1':True},{'1':65536}):
    rejects(lambda:saved_associations(dict(data,world={'stands':bad})))
c=ParkingCache(S)
v=c.ingest(frame(),131,100,0)
check([x[1] for x in review_associations(a,v)]==['reported_free','reported_unavailable','not_observed'])
check(c.ingest(frame(),131,105,10)==v)
check(c.current(131,20,105) is None)
check(c.ingest(frame(),131,105,21) is None)
check(c.ingest(frame(2,105),131,105,22).sequence==2)
check(c.ingest(frame(1),131,105,23) is None)
check(c.ingest(frame(2,105),131,105,24) is None)
check(c.ingest(frame(3,106),131,106,25).sequence==3)
check(c.ingest(frame(3,106,b'1:104:0:0:0:0'),131,106,26) is None)
check(c.ingest(frame(4,106),131,106,27).sequence==4)
check(c.ingest(frame(5,105),131,106,28) is None)
check(c.ingest(frame(6,107),131,107,29).sequence==6)
check(c.ingest([],131,107,30) is None)
check(c.ingest(frame(6,107),131,107,31) is None)
check(c.ingest(frame(7,108),131,108,32).sequence==7)
rejects(lambda:c.current(131,31,108))
check(c.ingest(frame(8,109),131,109,33) is None)
rejects(lambda:c.current(999,34,109))
source=b'local landingTests={}\n'+SETUP+b'function fixture()\n'+POLL+RESERVE+b'end\n'
patched=prepare(source)
check(patched.count(MARK)==1 and patched.count(SETUP)==1 and patched.count(POLL)==1 and patched.count(RESERVE)==1)
check(b'parkingObserver' in patched and b'now>=pauseSyncUntil' in patched)
rejects(lambda:prepare(patched))
rejects(lambda:prepare(source+POLL))
rejects(lambda:prepare(b''))
prefix=f'[STASI-06a30] parkingreserve1 {S} '.encode()
r=reservation_view([prefix+b'1 131 100 3 1 2'],S,100)
check((r.nominal_candidates,r.large,r.plane)==(3,1,2))
check(reservation_view([prefix+b'1 131 100 0 - -'],S,100).large is None)
for body in (b'1 131 100 1 1 2',b'1 131 100 2 1 1',b'1 131 100 invalid',b'1 131 100 513 - -'):
    check(reservation_view([prefix+body],S,100) is None)
check(reservation_view([prefix+b'1 131 100 3 1 2'],S,121) is None)
check(reservation_view([prefix+b'1 131 100 3 1 2']*2,S,100) is None)
check(reservation_view([prefix+b'1 131 100 3 1 2',prefix+b'2 131 101 invalid'],S,101) is None)
print(f'{checks} parking state assertions passed')
