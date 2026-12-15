"""Join actual outbox, log cursor and receipt parser with a harmless fake bridge."""
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from dispatch_window import DispatchWindow
from durable_outbox import Outbox
from profile_lock import ProfileLock

C,S,R='a'*32,'b'*32,'c'*32
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(kind,fn):
    try: fn()
    except kind: check(True)
    else: check(False)

class Bridge:
    def __init__(self,profile,log):
        self.profile=profile;self.reader=SimpleNamespace(path=log);self.calls=0
    def submit_owned_airfield(self,kind,session,request,permit,*,owner):
        if permit() is not True: raise RuntimeError('denied')
        self.calls+=1
        with self.reader.path.open('ab') as f:
            f.write((f'[STASI-06a30] debug ack session={session} id={request} result=queued detail=fixture\n'
                     f'[STASI-06a30] airfield {session} normal off none 0 0 22\n'
                     f'[STASI-06a30] debug ack session={session} id={request} result=applied detail=fixture\n').encode())
        return {'id':request,'result':'submitted'}

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    for mode in ('normal','gap','denied','lock_lost'):
        profile=root/mode; (profile/'Logs').mkdir(parents=True)
        log=profile/'Logs'/'dcs.log'; log.write_bytes(b'old\n')
        box=Outbox(profile/'test.sqlite',C,S,opening=100)
        lease=box.activate(0);box.reserve(lease,R,0,b'airfield|Normal|1',1)
        bridge=Bridge(profile,log)
        lock=ProfileLock(profile)
        with DispatchWindow(bridge,lock) as window:
            check(window.review().state=='incomplete_window')
            if mode=='lock_lost': lock.close()
            result=window.dispatch(box,lease,owner=bridge,permit=lambda:mode!='denied')
            if mode in ('denied','lock_lost'):
                check(result.state=='guard_denied' and bridge.calls==0)
                check(box.lookup(lease,R).phase=='queued')
                check(window.review().state=='incomplete_window')
            else:
                check(result.state=='submitted' and bridge.calls==1)
                check(window.review().state=='corroborated_candidate')
                check(box.lookup(lease,R).phase=='uncertain')
                if mode=='gap':
                    log.write_bytes(b'broken\n')
                    check(window.review().state=='incomplete_window')
                    check(box.lookup(lease,R).phase=='uncertain')
                else:
                    lock.close()
                    check(window.review().state=='incomplete_window')
            rejects(RuntimeError,lambda:window.dispatch(box,lease,owner=bridge,permit=lambda:True))
        lock.close();box.close()
    with ProfileLock(root) as wrong:
        rejects(ValueError,lambda:DispatchWindow(bridge,wrong))
print(f'{checks} dispatch window assertions passed')
