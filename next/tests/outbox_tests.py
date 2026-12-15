"""Actual SQLite interruption, fencing and duplicate receipt tests."""
from contextlib import contextmanager
from dataclasses import replace
from pathlib import Path
import os
import subprocess
import sys
import tempfile
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'engine'))
from durable_outbox import Outbox, Conflict, Lease
from bridge_review import review_bridge

C,S,R,Q,E = 'a'*32,'b'*32,'c'*32,'d'*32,'e'*64
checks = 0


def check(ok):
    global checks
    checks += 1
    if not ok:
        raise AssertionError(f'check {checks}')


def rejects(kind, call):
    try:
        call()
    except kind:
        check(True)
    else:
        check(False)


def crash(path, epoch, token, operation, cut):
    box=Outbox(path,C,S)
    lease=Lease(int(epoch),token)
    @contextmanager
    def tx():
        box.db.execute('BEGIN IMMEDIATE')
        yield
        if cut=='before':
            os._exit(41)
        box.db.execute('COMMIT')
        os._exit(42)
    if operation=='settle':
        envelope=box.reserve(lease,R,25,b'fixture',0)
    box.tx=tx
    if operation=='reserve':
        box.reserve(lease,R,25,b'fixture',1)
    elif operation=='claim':
        box.claim(lease)
    else:
        box.settle(lease,envelope,E,'charged',verified=True)
    raise AssertionError('expected process exit')


if len(sys.argv)>1 and sys.argv[1]=='--crash':
    crash(*sys.argv[2:])

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    p=root/'normal.sqlite'
    b=Outbox(p,C,S,opening=100)
    a=b.activate(0)
    check(b.state()==(1,1,100,0,1,False))
    first=b.reserve(a,R,25,b'fixture',1)
    check(b.state()==(2,1,100,25,2,False))
    check(b.reserve(a,R,25,b'fixture',0)==first)
    rejects(Conflict,lambda:b.reserve(a,R,26,b'fixture',2))
    rejects(Conflict,lambda:b.reserve(a,Q,76,b'next',2))
    rejects(Conflict,lambda:b.reserve(a,Q,1,b'next',1))
    second=b.reserve(a,Q,75,b'next',2)
    rejects(Conflict,lambda:b.settle(a,first,E,'charged',verified=True))
    check(b.claim(a)==first)
    check(b.claim(a) is None)
    status={'session':S,'live':True,'admitted':True,'last':{'id':R,'result':'applied'}}
    check(review_bridge(first,status).state=='applied' and review_bridge(first,status).requires_verification)
    check(review_bridge(first,status,(S,{R:'fixture'})).state=='saved_delivery_candidate')
    check(review_bridge(first,dict(status,session=C),(S,{R:'fixture'})).state=='session_mismatch')
    check(review_bridge(first,dict(status,admitted=False)).state=='bridge_not_ready')
    check(review_bridge(first,dict(status,last={'id':Q,'result':'applied'})).state=='unknown')
    check(review_bridge(first,status,(C,{R:'fixture'})).state=='applied')
    check(b.state()[3]==100 and b.claim(a) is None)
    peer=Outbox(p,C,S)
    new=peer.activate(1)
    rejects(Conflict,lambda:b.claim(a))
    rejects(Conflict,lambda:b.reserve(a,R,25,b'fixture',0))
    rejects(Conflict,lambda:b.settle(a,first,E,'charged',verified=True))
    rejects(Conflict,lambda:b.activate(1))
    check(peer.claim(new) is None)
    rejects(ValueError,lambda:peer.settle(new,first,E,'charged',verified=False))
    rejects(Conflict,lambda:peer.settle(new,replace(first,digest='0'*64),E,'charged',verified=True))
    rejects(ValueError,lambda:peer.settle(new,replace(first,session=C),E,'charged',verified=True))
    settled=peer.settle(new,first,E,'charged',verified=True)
    check(peer.settle(new,first,E,'charged',verified=True)==settled)
    check(peer.state()[2:4]==(75,75))
    check(peer.claim(new)==second)
    peer.settle(new,second,E,'non_effect',verified=True)
    check(peer.state()[2:4]==(75,0))
    rejects(Conflict,lambda:peer.settle(new,first,'0'*64,'non_effect',verified=True))
    check(peer.state()[-1])
    b.close();peer.close()
    b=Outbox(p,C,S)
    new=b.activate(2)
    check(b.state()[-1] and b.claim(new) is None)
    rejects(Conflict,lambda:b.reserve(new,'f'*32,0,b'held',b.state()[0]))
    check(b.settle(new,first,E,'charged',verified=True)==settled)
    b.close()
    rejects(Conflict,lambda:Outbox(p,C,C))
    rejects(FileExistsError,lambda:Outbox(p,C,S,opening=100))
    for op in ('reserve','claim','settle'):
        for cut in ('before','after'):
            p=root/f'{op}-{cut}.sqlite'
            b=Outbox(p,C,S,opening=100);a=b.activate(0)
            if op in ('claim','settle'):
                first=b.reserve(a,R,25,b'fixture',1)
            if op=='settle':
                check(b.claim(a)==first)
            b.close()
            result=subprocess.run([sys.executable,__file__,'--crash',str(p),str(a.epoch),a.token,op,cut],timeout=10)
            check(result.returncode==(41 if cut=='before' else 42))
            b=Outbox(p,C,S);new=b.activate(1)
            check(b.state()[3]==(0 if (op=='reserve' and cut=='before') or (op=='settle' and cut=='after') else 25))
            if op=='settle':
                check(b.claim(new) is None)
                r=b.settle(new,first,E,'charged',verified=True)
                check(b.settle(new,first,E,'charged',verified=True)==r and b.state()[2:4]==(75,0))
            elif op=='claim' and cut=='after':
                check(b.claim(new) is None)
                check(b.reserve(new,R,25,b'fixture',0)==first)
                b.settle(new,first,E,'non_effect',verified=True)
                check(b.state()[2:4]==(100,0))
            else:
                if op=='reserve':
                    first=b.reserve(new,R,25,b'fixture',b.state()[0])
                check(b.claim(new)==first)
                b.settle(new,first,E,'charged',verified=True)
                check(b.state()[2:4]==(75,0))
            b.close()
print(f'{checks} durable outbox assertions passed')
