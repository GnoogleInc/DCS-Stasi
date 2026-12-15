"""Candidate source assembly and stop marker fixtures (no native DCS calls)."""
from pathlib import Path
import sys
import tempfile
import subprocess
import zipfile
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
import native_fence_candidate as f
from candidate_runtime import assemble_fenced
import parking_candidate as parking

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

source=b'local debugSession=string.rep("a",32)\nlocal n=0\nlocal function log(_) n=n+1 end\n'+f.SETUP
for a in (f.SUBMIT,f.RELOAD,f.RECOVER):
    source+=a+b'    n=n+100;return "queued"\nend\n'
source+=f.TICK+b'    n=n+10;return now+2\nend\n'
patched=f.mission(source)
check(patched.count(f.MARK)==1)
check(patched.count(b'StasiDebug.hostFenced()')==5)
rejects(lambda:f.mission(patched))
for a in (f.SETUP,f.SUBMIT,f.RELOAD,f.RECOVER,f.TICK):
    rejects(lambda:f.mission(source.replace(a,b'')))
    rejects(lambda:f.mission(source+a))
hook=b'''local startupSession=string.rep("a",32)
local lastPoll=0
local marker=false
local broken=false
local forwarded=0
local fenceCalls=0
local lfs={writedir=function() return "" end,attributes=function() if broken then error("fixture") end return marker and {} or nil end}
local net={dostring_in=function(_,code) assert(code:find("fenceHost",1,true));fenceCalls=fenceCalls+1 end}
'''+f.HOOK_SETUP+b'function callbacks.frame(now)\n'+f.HOOK_POLL+b'    forwarded=forwarded+1\nend\n'
hooked=f.hook(hook)
check(hooked.count(f.MARK)==1)
rejects(lambda:f.hook(hooked))
rejects(lambda:f.hook(hook.replace(f.HOOK_POLL,b'')))
rejects(lambda:f.hook(hook+f.HOOK_SETUP))
with tempfile.TemporaryDirectory() as d:
    path=f.publish_stop(d)
    check(path.read_bytes()==b'STOP\n')
    path.write_bytes(b'existing')
    check(f.publish_stop(d)==path and path.read_bytes()==b'existing')
with tempfile.TemporaryDirectory() as tmp:
    template=Path(tmp)/'fixture.miz'
    script='l10n/DEFAULT/foundation.lua'
    complete=source+b'local landingTests={}\n'+parking.SETUP+b'local function parkingFixture()\n'+parking.POLL+parking.RESERVE+b'end\n'
    with zipfile.ZipFile(template,'w') as z: z.writestr(script,complete)
    original=template.read_bytes()
    m,h=assemble_fenced(template,script,lambda raw:raw,hook)
    check(m.count(f.MARK)==1 and m.count(parking.MARK)==1 and h==hooked)
    check(template.read_bytes()==original)
    rejects(lambda:assemble_fenced(template,script,lambda raw:raw,b''))
    rejects(lambda:assemble_fenced(template,script,lambda raw:raw,hooked))

if '--lua-fixtures' in sys.argv or '--lua' in sys.argv:
    temp=tempfile.TemporaryDirectory() if '--lua' in sys.argv else None
    d=Path(temp.name) if temp else Path(sys.argv[sys.argv.index('--lua-fixtures')+1]);d.mkdir(exist_ok=True)
    (d/'mission.lua').write_bytes(patched+b'''
assert(not StasiDebug.hostFenced())
assert(StasiDebug.submit()=="queued" and n==100)
assert(tick(nil,1)==3 and n==110)
assert(StasiDebug.fenceHost("wrong")=="wrong session" and not StasiDebug.hostFenced())
assert(StasiDebug.fenceHost(debugSession)=="fenced" and n==111)
assert(StasiDebug.hostFenced())
assert(StasiDebug.fenceHost(debugSession)=="fenced" and n==111)
assert(StasiDebug.submit()=="unavailable")
assert(StasiDebug.reloadArrival()=="unavailable")
assert(StasiDebug.recoverFromMap()=="unavailable")
assert(tick(nil,5)==7 and n==111)
debugSession=string.rep("b",32)
assert(StasiDebug.hostFenced() and StasiDebug.fenceHost(debugSession)=="fenced")
print("12 mission fence assertions passed")
''')
    (d/'hook.lua').write_bytes(hooked+b'''
callbacks.frame(1);assert(forwarded==1 and fenceCalls==0)
marker=true;callbacks.frame(2);assert(forwarded==1 and fenceCalls==1)
marker=false;callbacks.frame(3);assert(forwarded==1 and fenceCalls==2)
startupSession="none";callbacks.frame(4);assert(forwarded==1 and fenceCalls==2)
startupSession=string.rep("b",32);callbacks.frame(5);assert(forwarded==1 and fenceCalls==3)
print("5 hook fence assertions passed")
''')
    (d/'hook_error.lua').write_bytes(hooked+b'''
broken=true;callbacks.frame(1);assert(forwarded==0 and fenceCalls==1)
broken=false;callbacks.frame(2);assert(forwarded==0 and fenceCalls==2)
print("2 hook error fence assertions passed")
''')
    if temp:
        lua=sys.argv[sys.argv.index('--lua')+1]
        for name in ('mission.lua','hook.lua','hook_error.lua'):
            subprocess.run([lua,str(d/name)],check=True,timeout=10)
        temp.cleanup()
print(f'{checks} native fence assembly assertions passed')
