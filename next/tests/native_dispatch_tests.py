"""No DCS process: test claim, exact ID, guard revocation and no resend."""
from pathlib import Path
import sys
import tempfile
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'engine'))
from durable_outbox import Outbox, Conflict
from native_dispatch import dispatch_next

C,S,R = 'a'*32,'b'*32,'c'*32
checks = 0

def check(ok):
    global checks
    checks += 1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(kind, fn):
    try: fn()
    except kind: check(True)
    else: check(False)

class Bridge:
    def __init__(self): self.calls=[]
    def submit_owned_airfield(self, kind, session, request, permit, *, owner):
        if permit() is not True: raise RuntimeError('guard revoked')
        self.calls.append((kind,session,request))
        return {'id':request,'result':'submitted'}

with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    for mode in ('normal','bad_payload','bad_cost','revoked','failed','wrong_id','replaced','changed'):
        path=root/(mode+'.sqlite')
        box=Outbox(path,C,S,opening=100)
        lease=box.activate(0)
        payload=b'airfield|Normal|1' if mode!='bad_payload' else b'airfield|Other|1'
        envelope=box.reserve(lease,R,1 if mode=='bad_cost' else 0,payload,1)
        bridge=Bridge()
        check(dispatch_next(box,lease,bridge).state=='guard_denied')
        check(dispatch_next(box,lease,bridge,permit=lambda:True).state=='ownership_denied')
        check(box.lookup(lease,R).phase=='queued' and not bridge.calls)
        if mode in ('bad_payload','bad_cost'):
            rejects(ValueError,lambda:dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True))
            check(box.lookup(lease,R).phase=='queued' and not bridge.calls)
        elif mode=='changed':
            from dataclasses import replace
            rejects(Conflict,lambda:box.claim(lease,expected=replace(envelope,request=C)))
            check(box.lookup(lease,R).phase=='queued')
        elif mode=='revoked':
            decisions=iter((True,True,False))
            check(dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:next(decisions)).state=='uncertain')
            check(not bridge.calls and box.lookup(lease,R).phase=='uncertain')
        elif mode=='replaced':
            # Replace after claim, before the second transaction acquires its lock.
            original=box.claim
            new=[]
            def claim(*a,**kw):
                result=original(*a,**kw)
                new.append(box.activate(1))
                return result
            box.claim=claim
            rejects(Conflict,lambda:dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True))
            lease=new[0]
            check(not bridge.calls and box.lookup(lease,R).phase=='uncertain')
        else:
            if mode=='failed':
                def fail(*args,**kwargs): raise OSError('simulated write failure')
                bridge.submit_owned_airfield=fail
                rejects(OSError,lambda:dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True))
            elif mode=='wrong_id':
                bridge.submit_owned_airfield=lambda *args,**kwargs:{'id':C,'result':'submitted'}
                rejects(Conflict,lambda:dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True))
            else:
                result=dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True)
                check(result.state=='submitted' and result.envelope==envelope)
                check(bridge.calls==[('Normal',S,R)])
            check(box.lookup(lease,R).phase=='uncertain')
        if box.lookup(lease,R).phase=='uncertain':
            calls=len(bridge.calls)
            check(dispatch_next(box,lease,bridge,owner=bridge,permit=lambda:True).state=='uncertain')
            check(len(bridge.calls)==calls)
            check(box.state()[2]==100)
        box.close()
print(f'{checks} native dispatch assertions passed')
