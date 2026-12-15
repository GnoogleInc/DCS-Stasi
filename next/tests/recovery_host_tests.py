"""Recovery views and actual worker shadow review of a fixture host projection."""
from pathlib import Path
import sys
import tempfile
from threading import Lock
from types import SimpleNamespace
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'engine'))
from durable_outbox import Outbox, Conflict
from host_review import capture, review_current
from persistent_client import ShadowSession
from shadow_client import ShadowError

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

with tempfile.TemporaryDirectory() as tmp:
    p = Path(tmp)/'queue.sqlite'
    box = Outbox(p,C,S,opening=1000)
    lease = box.activate(0)
    for i in range(70):
        box.reserve(lease,f'{i+1:032x}',1,b'fixture',box.state()[0])
    first = box.claim(lease)
    page = box.recovery_page(lease,limit=64)
    check(len(page.items)==64 and page.next_after==64)
    check(page.items[0].envelope==first and page.items[0].phase=='uncertain')
    check(all(x.phase=='queued' for x in page.items[1:]))
    tail = box.recovery_page(lease,after=page.next_after,expected_revision=page.revision)
    check(len(tail.items)==6 and tail.next_after is None)
    check(box.state()[0]==page.revision and box.claim(lease) is None)
    rejects(ValueError, lambda: box.recovery_page(lease,after=1))
    rejects(ValueError, lambda: box.recovery_page(lease,limit=65))
    check(box.lookup(lease,R) is None)
    box.close()
    box = Outbox(p,C,S)
    new = box.activate(1)
    rejects(Conflict,lambda:box.recovery_page(lease))
    rejects(Conflict,lambda:box.lookup(lease,first.request))
    rejects(Conflict,lambda:box.recovery_page(new,after=64,expected_revision=page.revision))
    item = box.lookup(new,first.request)
    check(item.envelope==first and item.phase=='uncertain' and box.claim(new) is None)
    settled = box.settle(new,item.envelope,'d'*64,'charged',verified=True)
    item = box.lookup(new,first.request)
    check(item.phase=='charged' and item.terminal_revision==settled and item.evidence=='d'*64)
    check(box.recovery_page(new).items[0].envelope.sequence==2)
    rejects(Conflict,lambda:box.settle(new,first,'e'*64,'non_effect',verified=True))
    check(box.recovery_page(new).blocked and box.claim(new) is None)
    box.close()

bridge = SimpleNamespace(lock=Lock(),session=S,economy_view=(S,{'earned':10,'carry':599,'cash':100},[],599),territory_view=(S,{'1':'blue'}))
legacy=(lambda owners: tuple('airbase' for value in owners.values() if value=='blue'), {'territory_rate':100})
args=dict(revision=1,seconds=600,prices=(99,),legacy=legacy)
worker=ShadowSession(Path(sys.argv[1]).resolve(),1)
try:
    cut,result=review_current(bridge,worker,S,**args)
    check([r.values for r in result.replies]==[(100,0),(110,0),(99,0)])
    check(cut.snapshot.old_seconds==599 and bridge.economy_view[1]['cash']==100)
    bridge.territory_view=(C,{'1':'blue'})
    rejects(ShadowError,lambda:capture(bridge,S,**args))
    bridge.territory_view=(S,{'1':'blue'})
    bridge.session=C
    rejects(ShadowError,lambda:capture(bridge,S,**args))
    bridge.session=S
    class ChangingWorker:
        def review(self,requests):
            review=worker.review(requests)
            # This would deadlock if the bridge lock were held during exchange.
            with bridge.lock:
                bridge.economy_view[1]['cash']=101
            return review
        def current(self,*args): return worker.current(*args)
    rejects(ShadowError,lambda:review_current(bridge,ChangingWorker(),S,**args))
    check(capture(bridge,S,**args).source_digest!=cut.source_digest)
    class StaleWorker:
        def review(self,requests): return worker.review(requests)
        def current(self,*args): return False
    rejects(ShadowError,lambda:review_current(bridge,StaleWorker(),S,**args))
finally:
    worker.close()
print(f'{checks} recovery and host projection assertions passed')
