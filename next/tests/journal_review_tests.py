"""Read-only checkpoint extraction and transaction interruption fixtures."""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'engine'))
from checkpoint_review import read_review
from receipt_journal import Journal, Conflict
from shadow_client import run_shadow

CAMPAIGN = 'a'*32
REQUEST = 'b'*32
DIGEST = 'c'*64
EVIDENCE = 'd'*64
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


def interrupted(path, operation, cut):
    j = Journal(path, CAMPAIGN)

    @contextmanager
    def crash_tx():
        j.db.execute('BEGIN IMMEDIATE')
        yield
        if cut == 'before':
            os._exit(41)
        j.db.execute('COMMIT')
        os._exit(42)

    j._tx = crash_tx
    if operation == 'reserve':
        j.reserve(REQUEST, DIGEST, 25, 0)
    else:
        j.settle(REQUEST, DIGEST, EVIDENCE, 'charged', verified=True)
    raise AssertionError('child should have exited')


if len(sys.argv) > 2 and sys.argv[1] == '--crash':
    interrupted(*sys.argv[2:])

exe = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    path = root/'checkpoint.json'
    data = {'version': 5, 'theatre': 'Syria', 'seconds': 599,
            'economy': {'earned': 10, 'carry': 599}, 'territory': {'1': 'blue'}}
    digest = hashlib.sha256(json.dumps(data,sort_keys=True,separators=(',',':')).encode()).hexdigest()
    envelope = {'data': data, 'sha256': digest}
    raw = json.dumps(envelope).encode()
    path.write_bytes(raw)
    called = []

    def validator(e):
        called.append(e)
        return e['data']

    # Fixture adapter deliberately not the full production campaign validator.
    legacy = (validator, lambda t: ('airbase',), {'territory_rate': 100})
    got, snapshot = read_review(path, revision=1, seconds=600, prices=(99,), legacy=legacy)
    check(got == digest and len(called)==1)
    replies = run_shadow(exe, snapshot.requests())
    check([r.values for r in replies] == [(100,0),(110,0),(99,0)])
    check(path.read_bytes()==raw)
    for bad in (raw.replace(b'"Syria"',b'"Nevada"'), raw.replace(b'"seconds": 599',b'"seconds": 599, "seconds": 599'), b'{"data":NaN,"sha256":"x"}', b'x'*(8*1024*1024+1)):
        path.write_bytes(bad)
        rejects(ValueError, lambda: read_review(path,revision=1,seconds=600,legacy=legacy))
    check(len(called)==1)
    for operation in ('reserve','settle'):
        for cut in ('before','after'):
            db = root/f'{operation}-{cut}.sqlite'
            j = Journal(db,CAMPAIGN,opening=100)
            if operation=='settle':
                check(j.reserve(REQUEST,DIGEST,25,0)==1)
            j.close()
            result = subprocess.run([sys.executable,__file__,'--crash',str(db),operation,cut],timeout=10)
            check(result.returncode==(41 if cut=='before' else 42))
            j=Journal(db,CAMPAIGN)
            expected = ((0,100,0) if cut=='before' else (1,100,25)) if operation=='reserve' else ((1,100,25) if cut=='before' else (2,75,0))
            check(j.state()==expected)
            check(j.reserve(REQUEST,DIGEST,25,0)==1)
            check(j.settle(REQUEST,DIGEST,EVIDENCE,'charged',verified=True)==2)
            check(j.settle(REQUEST,DIGEST,EVIDENCE,'charged',verified=True)==2)
            check(j.state()==(2,75,0))
            rejects(Conflict,lambda: j.reserve(REQUEST,DIGEST,26,2))
            rejects(Conflict,lambda: j.settle(REQUEST,DIGEST,'e'*64,'non_effect',verified=True))
            rejects(ValueError,lambda: j.settle(REQUEST,DIGEST,EVIDENCE,'charged',verified=False))
            check(j.state()==(2,75,0))
            check(j.reserve('f'*32,DIGEST,75,2)==3)
            rejects(Conflict,lambda: j.reserve('1'*32,DIGEST,1,3))
            check(j.settle('f'*32,DIGEST,'9'*64,'non_effect',verified=True)==4)
            check(j.state()==(4,75,0))
            j.close()
            rejects(FileExistsError,lambda: Journal(db,CAMPAIGN,opening=100))
            rejects(Conflict,lambda: Journal(db,'0'*32))
    db = root/'other.sqlite'
    sqlite3.connect(db).close()
    rejects(Conflict,lambda: Journal(db,CAMPAIGN))
    rejects(sqlite3.OperationalError,lambda: Journal(root/'missing.sqlite',CAMPAIGN))
    check(not (root/'missing.sqlite').exists())
print(f'{checks} journal and checkpoint assertions passed')
