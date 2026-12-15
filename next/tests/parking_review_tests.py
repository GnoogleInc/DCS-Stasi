"""Synthetic wire regressions; optional actual Lua fixture output comparison."""
from pathlib import Path
import sys
import zlib
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from parking_review import parse_parking
S='a'*32
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def frame(raw,seq=1,seconds=100,site=131):
    p=f'[STASI-06a30] parking1 {S} {seq} {site} {seconds} '.encode()
    chunks=[raw[i:i+10] for i in range(0,len(raw),10)]
    return [p+str(i).encode()+b' '+s+b'!' for i,s in enumerate(chunks,1)]+[p+f'end {len(chunks)} {zlib.adler32(raw):08x}'.encode()]

raw=b'1:40:10:2:-3:1|2:72:20:2:-3:0|3:104:30:2:-3:1'
lines=frame(raw)
v=parse_parking(lines,S,131,100)
check(len(v.stands)==3 and [s.id for s in v.candidates('plane')]==[3])
check([s.id for s in v.candidates('helicopter')]==[1,3])
check([s.id for s in v.candidates('large')]==[3])
check(parse_parking(lines,S,131,121) is None)
check(parse_parking(lines,S,131,94) is None)
check(parse_parking(lines,'b'*32,131,100) is None)
check(parse_parking(lines,S,132,100) is None)
check(parse_parking(lines[:-1],S,131,100) is None)
check(parse_parking(lines[1:],S,131,100) is None)
check(parse_parking(lines[:1]+lines,S,131,100) is None)
check(parse_parking(lines+frame(raw,2)[:-1],S,131,100) is None)
check(parse_parking(lines+frame(b'',2),S,131,100).stands==())
check(parse_parking(lines+frame(raw,2,site=132),S,131,100)==v)
check(parse_parking(lines[:-1]+[lines[-1][:-1]+b'0'],S,131,100) is None)
for bad in (b'1:40:0:0:0:1|1:72:0:0:0:1',b'1:99:0:0:0:1',b'1:40:1000001:0:0:1',b'1:40:0:0:0:2'):
    check(parse_parking(frame(bad),S,131,100) is None)
if len(sys.argv)>1:
    actual=Path(sys.argv[1]).read_bytes().splitlines()
    first=[l for l in actual if f'{S} 1 131 100 '.encode() in l]
    full=[l for l in actual if f'{S} 3 131 100 '.encode() in l]
    check(parse_parking(first,S,131,100)==v)
    view=parse_parking(full,S,131,100)
    check(len(view.stands)==512 and len(view.candidates('large'))==512)
print(f'{checks} Python parking checks passed')
