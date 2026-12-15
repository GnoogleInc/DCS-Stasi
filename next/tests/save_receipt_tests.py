"""Real legacy save request/line methods with isolated persistence fixtures."""
import ast
from pathlib import Path
import re
import sys
import tempfile
import threading
from types import SimpleNamespace, ModuleType
import time
import zlib

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
import save_receipt
checks=0


def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')


def rejects(fn):
    try: fn()
    except (ValueError,OSError): check(True)
    else: check(False)


def methods(path,names):
    tree=ast.parse(path.read_text(encoding='utf8'))
    nodes=[n for n in ast.walk(tree) if isinstance(n,ast.FunctionDef) and n.name in names]
    assert len(nodes)==len(names)
    exec(compile(ast.Module(body=nodes,type_ignores=[]),str(path),'exec'),globals())

methods(ROOT/'rebuild'/'manage04.py',{'request_save'})
methods(ROOT/'rebuild'/'campaign04.py',{'line'})
ID=re.compile(r'[0-9a-f]{32}')
release=SimpleNamespace(prefix=lambda:b'[STASI-06a30] ',CURRENT='06a30')
checksum=lambda raw:f'{zlib.adler32(raw.encode("ascii")):08x}'
import secrets
atomic=lambda path,data:path.write_bytes(data)
fixture=ModuleType("campaign04")
fixture.atomic=atomic
sys.modules["campaign04"]=fixture
S='1'*32; R='2'*24
raw='a:Su-25T;;;;;;;;'
digest=checksum(raw)

with tempfile.TemporaryDirectory() as d:
    c=SimpleNamespace(guard=threading.RLock(),session=S,revision=R,loaded=True,waiting=None,
                      confirmed=None,save_ticket=None,save_receipt=None,saved_seconds=100,
                      latest=3,parts={},request=Path(d)/'save-now.txt',b=SimpleNamespace(startup_gate=lambda:'ready'))
    def commit(seconds,payload):
        check(payload==raw)
        c.saved_seconds=seconds
    c.commit=commit
    def emit(seq,part,rest,session=S):
        line(c,f'[STASI-06a30] save {session} {seq} {part} {rest}'.encode())
    t=request_save(c)
    check(t==c.save_ticket and c.waiting==t.request and t.sequence==3)
    check(c.request.read_text()==S+'|'+t.request)
    check(save_receipt.review(c,t,t.issued+10,clock=lambda:t.issued+1)=='pending')
    emit(4,1,raw+'!');emit(4,'end','1 101 '+digest+' '+'9'*32)
    check(c.save_receipt is None and c.waiting==t.request)
    emit(5,1,raw+'!');rejects(lambda:emit(5,'end','1 102 deadbeef '+t.request))
    check(c.save_receipt is None)
    emit(6,1,raw+'!')
    old=c.commit;c.commit=lambda *_:(_ for _ in ()).throw(OSError('readback failed'))
    rejects(lambda:emit(6,'end','1 102 '+digest+' '+t.request))
    check(c.save_receipt is None and c.latest==4)
    c.commit=old
    emit(7,1,raw+'!');emit(7,'end','1 102 '+digest+' '+t.request)
    check(c.confirmed==t.request and c.waiting is None and not c.request.exists())
    receipt=c.save_receipt
    check(receipt.ticket==t and receipt.sequence==7 and receipt.seconds==102 and receipt.wire_checksum==digest)
    check(save_receipt.review(c,t,t.issued+10,clock=lambda:receipt.confirmed_at)=='verified')
    check(save_receipt.view(receipt)['ticket']['session']==S)
    check(save_receipt.review(c,t,t.issued+10,clock=lambda:t.issued+10)=='expired')
    check(save_receipt.review(c,t,t.issued+11,clock=lambda:t.issued+1)=='expired')
    c.revision='3'*24
    check(save_receipt.review(c,t,t.issued+10,clock=lambda:t.issued+1)=='session_changed')
    c.revision=R
    ready=threading.Event(); release_lock=threading.Event()
    def hold():
        with c.guard:
            ready.set();release_lock.wait(2)
    th=threading.Thread(target=hold);th.start()
    try:
        check(ready.wait(1))
        check(save_receipt.review(c,t,t.issued+10,clock=lambda:t.issued+1)=='busy')
    finally:
        release_lock.set();th.join()
    t2=request_save(c)
    check(t2!=t and c.save_receipt is None and c.confirmed is None)
    check(save_receipt.review(c,t,t.issued+10,clock=lambda:t.issued+1)=='unconfirmed')
    emit(8,1,raw+'!');emit(8,'end','1 102 '+digest+' '+t.request)
    check(c.save_receipt is None and c.waiting==t2.request)
    check(save_receipt.confirm(t2,S,R,t2.request,t2.sequence,t2.seconds,digest,t2.issued) is None)
    check(save_receipt.confirm(t2,S,R,t2.request,9,t2.seconds-1,digest,t2.issued) is None)
    check(save_receipt.confirm(t2,S,R,t2.request,9,t2.seconds,digest,t2.issued-1) is None)
    check(save_receipt.review(c,t2,t2.issued+10,clock=lambda:t2.issued-1)=='expired')
print(f'{checks} checkpoint receipt assertions passed')
