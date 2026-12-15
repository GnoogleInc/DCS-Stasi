"""Real filesystem and cooperating child-process tests, no DCS required."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'engine'))
from log_cursor import LogCursor, LogGap
from profile_lock import ProfileLock

if len(sys.argv)>1:
    try:
        lock = ProfileLock(sys.argv[1])
    except OSError:
        sys.exit(23)
    if sys.argv[2]=='crash':
        os._exit(24)
    lock.close()
    sys.exit(0)

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(kind, fn):
    try: fn()
    except kind: check(True)
    else: check(False)

def append(path, data):
    with path.open('ab') as f: f.write(data)

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    p=root/'dcs.log'
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        check(c.poll()==())
        append(p,b'new\r\npart')
        check(c.poll()==(b'new\r',))
        check(c.poll()==(b'new\r',))
        append(p,b'ial\n')
        check(c.poll()==(b'new\r',b'partial'))
        check(c.poll()==(b'new\r',b'partial'))
        p.write_bytes(b'x')
        rejects(LogGap,c.poll)
        p.write_bytes(b'old\nnew\r\npartial\n')
        rejects(LogGap,c.poll)
    rejects(LogGap,c.poll)
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        append(p,b'partial')
        check(c.poll()==())
        p.write_bytes(b'old\nchanged\n')
        rejects(LogGap,c.poll)
    p.write_bytes(b'partial')
    rejects(LogGap,lambda:LogCursor(p))
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        p.write_bytes(b'new\n')
        rejects(LogGap,c.poll)
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        append(p,b'x'*4097)
        rejects(LogGap,c.poll)
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        append(p,b'x\n'*513)
        rejects(LogGap,c.poll)
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        append(p,b'x'*(LogCursor.MAX_BYTES+1))
        rejects(LogGap,c.poll)
    p.write_bytes(b'old\n')
    with LogCursor(p) as c:
        try:
            p.rename(root/'rotated.log')
        except PermissionError: # Windows may disallow rotation while open
            check(os.name=='nt')
        else:
            p.write_bytes(b'old\n')
            rejects(LogGap,c.poll)
    with ProfileLock(root) as owner:
        check(owner.held())
        rejects(OSError,lambda:ProfileLock(root))
        child=subprocess.run([sys.executable,__file__,str(root),'normal'],timeout=5)
        check(child.returncode==23)
    check(not owner.held() and owner.path.exists())
    child=subprocess.run([sys.executable,__file__,str(root),'crash'],timeout=5)
    check(child.returncode==24)
    with ProfileLock(root) as owner:
        check(owner.held())
        child=subprocess.run([sys.executable,__file__,str(root),'normal'],timeout=5)
        check(child.returncode==23)
    check(subprocess.run([sys.executable,__file__,str(root),'normal'],timeout=5).returncode==0)
print(f'{checks} log cursor and profile lock assertions passed')
