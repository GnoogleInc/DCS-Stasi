"""Regression tests for bounded geometry cache and unchanged-frame decoding."""
import json, os, sys, tempfile, time, zipfile
from pathlib import Path
from BuildStaticData import run_lua,cut
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
code=cut(s,'    Frontline.cached_segments = {}','    function Frontline.clearFrontline()')
print(run_lua('Frontline={}\n'+code+'''
local realSqrt=math.sqrt
local calls=0
math.sqrt=function(v) calls=calls+1 return realSqrt(v) end
local segments={{{x=0,y=0},{x=10,y=0}},{{x=15,y=5},{x=15,y=10}},{{x=30,y=30},{x=30,y=30}}}
Frontline.cached_segments=segments
local function reference(p)
 local best=math.huge
 for _,seg in ipairs(segments) do
  local a,b=seg[1],seg[2];local dx,dy=b.x-a.x,b.y-a.y
  local len=dx*dx+dy*dy;local t=0
  if len>0 then t=math.max(0,math.min(1,((p.x-a.x)*dx+((p.z or p.y)-a.y)*dy)/len)) end
  local x,y=p.x-(a.x+dx*t),(p.z or p.y)-(a.y+dy*t)
  best=math.min(best,realSqrt(x*x+y*y))
 end
 return best
end
for i=1,512 do local p={x=i-100,z=i%17-8};assert(Frontline.distanceToFrontline(p)==reference(p)) end
assert(calls==1536)
for i=1,512 do assert(Frontline.distanceToFrontline({x=i-100,y=i%17-8})==reference({x=i-100,z=i%17-8})) end
assert(calls==1536,'cache missed')
Frontline.distanceToFrontline({x=999,z=999});assert(calls==1539)
Frontline.distanceToFrontline({x=-99,z=-7});assert(calls==1542,'bounded reset')
Frontline.cached_segments={{{x=0,y=100},{x=10,y=100}}};assert(Frontline.distanceToFrontline({x=3,z=0})==100)
Frontline.cached_segments={};assert(Frontline.distanceToFrontline({x=3,z=0})==0)
local out='PASS: 1,024 distance parity checks; 1,536 repeated segment calculations avoided; bounded reset and geometry invalidation.'
if arg then io.write(out) end;return out
'''))
# Test dispatch gate with the actual extracted function and queue sorting.
print(run_lua(cut(s,'function A.dispatchImports(resume)','-- Concurrent diagnostics.') .join(['A={}\n',''])+'''\n
A.flights={active={}};A.state={orders={}};A.flightTestActive=false
local realPairs=pairs;local scans=0
pairs=function(t) if t==A.state.orders then scans=scans+1 end return realPairs(t) end
A.dispatchImports(false);A.dispatchImports(true);assert(scans==0)
A.flights={};blue_airbase={side=2,airbase_name='HQ'};coalition={side={BLUE=2}}
A.state.orders={a={id='a',status='queued',sequence=2},b={id='b',status='queued',sequence=1}}
local dispatched={};flightTrace=function()end;spawn=function(o)dispatched[#dispatched+1]=o.id;return true end;save=function()end
A.flightTestActive=true;A.dispatchImports(false);assert(scans==0 and #dispatched==0)
A.flightTestActive=false;A.dispatchImports(false);assert(scans==1 and #dispatched==1 and dispatched[1]=='b')
local out='PASS: occupied supplier skips queue scans; free supplier retains sequence; active manual tests block dispatch.'
if arg then io.write(out)end;return out
'''))
sys.path.insert(0,str(root/'Commander'));import CommanderServer as C
with tempfile.TemporaryDirectory() as tmp:
    C.SAVES=Path(tmp); session='a'*32; (C.SAVES/'session.txt').write_text(session)
    original=C.json.loads; parses=[0]
    def loads(*a,**kw):parses[0]+=1;return original(*a,**kw)
    C.json.loads=loads
    def frame(i,serial,cash=250000,sess=session,server=C.SERVER):
        p=C.SAVES/f'state{i}.frame';body=json.dumps({'direct':31,'bridge':30,'active':True,'server':server,'antistasi':{'campaign':sess,'cash':cash,'commandVersion':11,'orders':{}}}).encode()
        p.write_bytes(body+f'\nAS31|{sess}|{serial}|{len(body)}\n'.encode());return p
    p0=frame(0,1);p1=frame(1,2,250001)
    for _ in range(25):
        d,e=C.read_snapshot();assert not e and d['antistasi']['cash']==250001
    assert parses[0]==2
    frame(0,3,250002);d,e=C.read_snapshot();assert not e and d['antistasi']['cash']==250002 and parses[0]==3
    p0.write_bytes(p0.read_bytes()[:-4]);d,e=C.read_snapshot();assert not e and d['antistasi']['cash']==250001
    os.utime(p1,(time.time()-20,)*2);assert C.read_snapshot()[1]=='offline'
    frame(1,4,server='wrong');assert C.read_snapshot()[1]=='offline'
    frame(1,5);(C.SAVES/'session.txt').write_text('b'*32);assert C.read_snapshot()[1]=='offline'
    assert len(C._FRAME_CACHE)<=2
    C.json.loads=original
print('PASS: 25 repeat reads decode only two frames; replacement, torn frame, stale frame, wrong server and changed session rejected or fallback preserved.')
