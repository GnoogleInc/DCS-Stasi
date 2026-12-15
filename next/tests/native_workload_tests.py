"""Candidate workload fence and audited callback inventory fixtures."""
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
import native_fence_candidate as base
import native_workload_fence as work
import parking_candidate as parking
from candidate_runtime import assemble_workload_fenced

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')


def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)


source=b'''local debugSession=string.rep("a",32)
local n=0
local function log(_) end
local E={S_EVENT_RUNWAY_TOUCH=1,S_EVENT_DEAD=2,S_EVENT_CRASH=3,S_EVENT_UNIT_LOST=4}
local ground={marker=function() end}
local territoryMap,transport={},{}
local Fleet={intel={event=function() n=n+1 end}}
local handlers,timers={},{}
local world={addEventHandler=function(h) handlers[#handlers+1]=h.onEvent end}
local timer={scheduleFunction=function(fn) timers[#timers+1]=fn end}
'''
# A handler and the map callback are declared before StasiDebug initialization.
source+=work.EVENTS[0]+b'    n=n+1\nend})\n'
source+=work.DRAW+b'    n=n+1\nend\ntimer.scheduleFunction(territoryMap.draw)\n'
source+=b'handlers[1](nil,{initiator=true});timers[1](nil,1);assert(n==2);n=0\n'
source+=base.SETUP
for a in (base.SUBMIT,base.RELOAD,base.RECOVER,*work.ENTRIES):
    source+=a+b'    n=n+1;return "queued"\nend\n'
for a in work.PLAYER:
    source+=a+b'    n=n+1\nend\n'
for a in work.EVENTS[1:]:
    source+=a+(b'end})\n' if a==work.EVENTS[-1] else b'    n=n+1\nend})\n')
source+=work.INTEL+b'\n'+base.TICK+b'    n=n+1;return now+2\nend\ntimer.scheduleFunction(tick)\n'
source+=b'local landingTests={}\n'+parking.SETUP+b'local function parkingFixture()\n'+parking.POLL+parking.RESERVE+b'end\n'
initial=base.mission(source)
patched=work.mission(initial)
check(patched.count(work.WORKLOAD_MARK)==1)
check(patched.count(work.GATE)==8)
rejects(lambda:work.mission(source))
rejects(lambda:work.mission(patched))
for a in (*work.ENTRIES,*work.PLAYER,work.DRAW,*work.EVENTS,work.INTEL):
    rejects(lambda:work.mission(initial.replace(a,b'')))
    rejects(lambda:work.mission(initial+a))
rejects(lambda:work.mission(initial+b'\ntimer.scheduleFunction(other)\n'))
rejects(lambda:work.mission(initial+b'\nworld.addEventHandler(other)\n'))
hook=b'''local startupSession=string.rep("a",32)
local lastPoll=0
local marker=false
local forwarded=0
local slotCalls=0
local lfs={writedir=function() return "" end,attributes=function() return marker and {} or nil end}
local DCS={isServer=function() return true end}
local net={dostring_in=function() end}
'''+base.HOOK_SETUP+work.SLOT+b'    slotCalls=slotCalls+1\nend\nfunction callbacks.frame(now)\n'+base.HOOK_POLL+b'    forwarded=forwarded+1\nend\n'
initial_hook=base.hook(hook)
hooked=work.hook(initial_hook)
check(hooked.count(work.WORKLOAD_MARK)==1)
rejects(lambda:work.hook(hook))
rejects(lambda:work.hook(hooked))
rejects(lambda:work.hook(initial_hook.replace(work.SLOT,b'')))
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/'mission.miz'; script='l10n/DEFAULT/foundation.lua'
    with zipfile.ZipFile(p,'w') as z: z.writestr(script,source)
    raw=p.read_bytes()
    m,h=assemble_workload_fenced(p,script,lambda s:s,hook)
    check(m.count(work.WORKLOAD_MARK)==1 and h==hooked)
    check(p.read_bytes()==raw)
if '--lua' in sys.argv or '--lua-fixtures' in sys.argv:
    temp=tempfile.TemporaryDirectory() if '--lua' in sys.argv else None
    d=Path(temp.name) if temp else Path(sys.argv[sys.argv.index('--lua-fixtures')+1]);d.mkdir(exist_ok=True)
    (d/'workload.lua').write_bytes(patched+b'''
assert(#handlers==5 and #timers==2)
for _,fn in ipairs(handlers) do fn(nil,{initiator=true,id=1}) end
assert(n==5)
transport.command({});ground.marker({});timers[1](nil,1);assert(n==8)
assert(StasiDebug.restore()=="queued" and StasiDebug.groundBudget()=="queued" and StasiDebug.enemyAircraft()=="queued" and StasiDebug.saveNow()=="queued" and n==12)
assert(StasiDebug.fenceHost(debugSession)=="fenced")
for _,fn in ipairs(handlers) do fn(nil,{initiator=true,id=1}) end
assert(n==12)
transport.command({});ground.marker({});assert(timers[1](nil,1)==nil and n==12)
assert(StasiDebug.restore()=="unavailable")
assert(StasiDebug.groundBudget()=="unavailable")
assert(StasiDebug.enemyAircraft()=="unavailable")
assert(StasiDebug.saveNow()=="unavailable" and n==12)
assert(timers[2](nil,1)==3 and n==12)
print("13 workload callback assertions passed")
''')
    (d/'slots.lua').write_bytes(hooked+b'''
assert(callbacks.onPlayerTryChangeSlot(1,2,"a")==nil and slotCalls==1)
marker=true
assert(callbacks.onPlayerTryChangeSlot(1,2,"a")==false and slotCalls==1)
marker=false
assert(callbacks.onPlayerTryChangeSlot(1,2,"a")==false and slotCalls==1)
assert(callbacks.onPlayerTryChangeSlot(1,0,"")==nil and slotCalls==2)
callbacks.frame(1);assert(forwarded==0)
print("5 slot fence assertions passed")
''')
    if temp:
        lua=sys.argv[sys.argv.index('--lua')+1]
        for name in ('workload.lua','slots.lua'):
            subprocess.run([lua,str(d/name)],check=True,timeout=10)
        temp.cleanup()
print(f'{checks} workload assembly assertions passed')
