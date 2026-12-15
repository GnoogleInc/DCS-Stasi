"""Exercise the existing legacy census parser with multipart fixtures."""
from pathlib import Path
import sys
import zlib
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'rebuild'))
import release
from physical_review import census_view
S='a'*32
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def row(side,name,ident):
    return f'{side}:ground:6772:{name.encode().hex()}:6d:0:1:10000:{ident}:0:0'.encode()

def frame(raw,seconds=100,limited=0,seq=1):
    prefix=release.prefix()+b'unitmap '+S.encode()+f' {seq} '.encode()
    parts=[raw[i:i+20] for i in range(0,len(raw),20)]
    return [prefix+str(i).encode()+b' '+p+b'!' for i,p in enumerate(parts,1)]+[prefix+f'end {len(parts)} {seconds} {zlib.adler32(raw):08x} {limited}'.encode()]

raw=row(2,'one',1)+b'|'+row(1,'two',0)
lines=frame(raw,limited=1)
view=census_view(lines,S,100,fog=False)
check(view.limited and len(view.objects)==2 and view.objects[0].record_id==1)
check(len(census_view(lines,S,100).objects)==1)
check(census_view(lines,S,121) is None)
check(census_view(lines,S,94) is None)
check(census_view(lines,'b'*32,100) is None)
check(census_view(lines[1:],S,100) is None)
check(census_view(lines[:-1],S,100) is None)
bad=list(lines);bad[0]=bad[0][:-2]+b'X!'
check(census_view(bad,S,100) is None)
check(census_view(frame(row(2,'one',1)+b'|'+row(2,'one',1)),S,100) is None)
check(census_view(frame(b'none'),S,100).objects==())
check(census_view(lines+frame(b'none',seconds=101,seq=2),S,101).objects==())
print(f'{checks} legacy physical wire assertions passed')
