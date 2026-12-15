"""Real child exchanges and disconnect tests; no DCS or work grants."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import subprocess
import os
import signal
import struct
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from permission_stream import PermissionStream, LinkError
from permission_wire import Frame, encode, decode

exe=Path(sys.argv[1]).resolve()
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(kind,fn):
    try: fn()
    except kind: check(True)
    else: check(False)

with PermissionStream(exe) as a:
    pid=a.pid
    for i in range(1,33):
        f=a.exchange()
        check(f.transport==i and f.challenge==i and f.classes==0 and a.pid==pid)
    with ThreadPoolExecutor(max_workers=1) as pool:
        rejects(LinkError,lambda:pool.submit(a.exchange).result(timeout=5))
    check(a.exchange().transport==33)
    rejects(ValueError,lambda:a.exchange(timeout=4))
    a._child.kill();a._child.wait(timeout=2)
    rejects(LinkError,a.exchange)
    check(a.closed)
    rejects(LinkError,a.exchange)
check(a._child.poll() is not None)
a.close()
with PermissionStream(exe) as b:
    f=b.exchange()
    check(f.binding!=a._binding and b._key!=a._key and f.transport==1)
check(b.closed)
if os.name=='posix':
    with PermissionStream(exe) as stalled:
        stalled.exchange()
        os.kill(stalled.pid,signal.SIGSTOP)
        rejects(LinkError,lambda:stalled.exchange(timeout=0.05))
        check(stalled.closed and stalled._child.poll() is not None)
        rejects(LinkError,stalled.exchange)
key=bytes(range(32));binding=(1,2,3)
header=key+struct.pack('>3QB',*binding,0)
p=encode(key,Frame(1,binding,1,1,0,0,0,0))
q=encode(key,Frame(1,binding,2,2,0,0,0,0))
for bad in (p,q[:-1],q[:-1]+bytes([q[-1]^1]),encode(key,Frame(1,(1,2,4),2,2,0,0,0,0))):
    r=subprocess.run([str(exe),'--stream'],input=header+p+bad,capture_output=True,timeout=5)
    check(r.returncode!=0 and len(r.stdout)==112 and decode(key,r.stdout).classes==0)
r=subprocess.run([str(exe),'--stream'],input=header+p+q,capture_output=True,timeout=5)
check(r.returncode==0 and len(r.stdout)==224)
print(f'{checks} persistent diagnostic pipe assertions passed')
