"""Actual persistent subprocess, revisions, replacement and adverse pipe fixtures."""
from pathlib import Path
import subprocess
import sys
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
from persistent_client import PersistentWorker, ShadowSession
from shadow_client import Request, Reply, ShadowError

exe = Path(sys.argv[1]).resolve()
checks = 0

def check(ok):
    global checks
    checks += 1
    if not ok:
        raise AssertionError(f'check {checks}')

def rejects(error, fn):
    try:
        fn()
    except error:
        check(True)
    else:
        check(False)

with PersistentWorker(exe) as worker:
    pid = worker.pid
    for revision in range(1, 101):
        check(worker.exchange([Request('PING', revision), Request('PRICE', revision, (99,10))]) ==
              (Reply('PING', revision, (1,0)), Reply('PRICE', revision, (89,0))))
        check(worker.pid == pid)
    rejects(ShadowError, lambda: worker.exchange([Request('INCOME', 1, (0,600,0,1))]))
    rejects(ShadowError, lambda: worker.exchange([Request('PING', 1)]))

session = ShadowSession(exe, 12)
try:
    req = [Request('INCOME', 12, (10,599,1,200))]
    review = session.review(req)
    check(session.current(review, 12) and not session.current(review, 13))
    other = ShadowSession(exe, 12)
    try:
        check(not other.current(review, 12))
    finally:
        other.close()
    rejects(ValueError, lambda: session.review(req + [Request('PING',13)]))
    rejects(ValueError, lambda: session.replace(Path('missing.exe'), 12))
    check(session.current(review, 12))
    session.replace(exe, 12)
    check(not session.current(review, 12))
    new = session.review(req)
    check(new.epoch == review.epoch + 1 and new.replies == review.replies and session.current(new, 12))
finally:
    session.close()
check(not session.current(new, 12))

# Real child stalls or returns a corrupt frame. Patch only the fixture launch
# target; the production client still uses its normal pipes/timeout/cleanup.
real_popen = subprocess.Popen
for program, timeout in [
        ('import time; time.sleep(20)', .1),
        ('import sys; sys.stdin.readline(); print("STASI1 OK PING 2 1 1 0", flush=True)', 2),
        ('import sys; sys.stdin.readline(); print("x"*200, flush=True)', 2),
        ('import sys; sys.stdin.readline(); sys.stdout.write("partial"); sys.stdout.flush()', 2)]:
    def launch(*args, **kwargs):
        return real_popen([sys.executable, '-c', program], **kwargs)
    with patch('persistent_client.subprocess.Popen', side_effect=launch):
        worker = PersistentWorker(exe)
    rejects(ShadowError, lambda: worker.exchange([Request('PING',1)], timeout=timeout))
    check(worker._child.poll() is not None)
    rejects(ShadowError, lambda: worker.exchange([Request('PING',1)]))
    worker.close()
print(f'{checks} persistent worker assertions passed')
