"""Exercise actual child pipes and reject stale/malformed results."""
from pathlib import Path
import subprocess
import sys
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
from shadow_client import Request, Reply, ShadowError, run_shadow

exe = Path(sys.argv[1]).resolve()
checks = 0

def check(value):
    global checks
    checks += 1
    if not value:
        raise AssertionError(f'check {checks}')

def rejects(exc, fn):
    try:
        fn()
    except exc:
        check(True)
    else:
        check(False)

requests = (Request('INCOME', 12, (10, 599, 1, 200)),
            Request('POLICY', 12, (4, 1, 2, 100)),
            Request('PRICE', 12, (99, 10)))
expected = (Reply('INCOME', 12, (210, 0)), Reply('POLICY', 12, (500, 10)), Reply('PRICE', 12, (89, 0)))
check(run_shadow(exe, requests) == expected)
check(run_shadow(exe, requests) == expected) # a new child reproduces immutable calculations
check(run_shadow(exe, [Request('PING', 99)]) == (Reply('PING', 99, (1, 0)),))
check(len(run_shadow(exe, [Request('PING', 1)] * 256)) == 256)
for bad in ([], [Request('PING', 1)] * 257, [Request('PING', 0)], [Request('PING', True)],
            [Request('WRITE', 1)], [Request('PRICE', 1, (-1, 0))],
            [Request('PRICE', 1, (2**64, 0))], [Request('PRICE', 1, (1,))]):
    rejects(ValueError, lambda: run_shadow(exe, bad))
rejects(ValueError, lambda: run_shadow(Path('relative.exe'), requests))
rejects(ShadowError, lambda: run_shadow(exe, [Request('INCOME', 1, (0, 600, 0, 1))]))
req = [Request('PING', 5)]
for output in (b'', b'STASI1 OK PING 1 4 1 0\n', b'STASI1 OK PING 2 5 1 0\n',
               b'STASI1 OK PING 1 5 01 0\n', b'STASI1 OK PING 1 5 18446744073709551616 0\n',
               b'STASI1 OK PRICE 1 5 1 0\n', b'STASI1 OK PING 1 5 1 0',
               b'STASI1 OK PING 1 5 1 0\nextra\n', b'x'*33000+b'\n'):
    with patch('shadow_client.subprocess.run', return_value=subprocess.CompletedProcess([],0,output,b'')):
        rejects(ShadowError, lambda: run_shadow(exe, req))
with patch('shadow_client.subprocess.run', side_effect=subprocess.TimeoutExpired('worker',1)):
    rejects(ShadowError, lambda: run_shadow(exe, req))
with patch('shadow_client.subprocess.run', return_value=subprocess.CompletedProcess([],3,b'STASI1 OK PING 1 5 1 0\n',b'bad')):
    rejects(ShadowError, lambda: run_shadow(exe, req))
print(f'{checks} shadow client assertions passed')
