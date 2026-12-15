"""Candidate assembly against a tiny archive, optional full checkout validation."""
from pathlib import Path
import sys
import tempfile
import warnings
import zipfile
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from candidate_runtime import assemble, LIMIT
from parking_candidate import SETUP,POLL,RESERVE,MARK

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

source=b'local landingTests={}\n'+SETUP+b'local function fixture()\n'+POLL+RESERVE+b'end\n'
name='l10n/DEFAULT/foundation.lua'
with tempfile.TemporaryDirectory() as tmp:
    p=Path(tmp)/'fixture.miz'
    with zipfile.ZipFile(p,'w') as z: z.writestr(name,source)
    original=p.read_bytes()
    called=[]
    def patch(raw):
        called.append(raw)
        return raw+b'-- legacy patch applied\n'
    result=assemble(p,name,patch)
    check(called==[source])
    check(result.count(MARK)==1 and result.endswith(b'-- legacy patch applied\n'))
    check(p.read_bytes()==original)
    rejects(lambda:assemble(p,'missing',patch))
    rejects(lambda:assemble(p,name,lambda raw:result))
    rejects(lambda:assemble(p,name,lambda raw:b'x'*(LIMIT+1)))
    rejects(lambda:assemble(p,name,lambda raw:'not bytes'))
    with warnings.catch_warnings():
        warnings.simplefilter('ignore',UserWarning)
        with zipfile.ZipFile(p,'a') as z: z.writestr(name,source)
    rejects(lambda:assemble(p,name,patch))
    with zipfile.ZipFile(p,'w') as z: z.writestr(name,b'x'*(LIMIT+1))
    rejects(lambda:assemble(p,name,patch))
    if '--dump-fixture' in sys.argv:
        Path(sys.argv[sys.argv.index('--dump-fixture')+1]).write_bytes(result)
print(f'{checks} candidate assembly assertions passed')
