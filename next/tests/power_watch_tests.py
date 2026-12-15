"""Independent AC watchdog and owned-window selection; no DCS launched."""
import ast
import hmac
import io
import json
from pathlib import Path
import subprocess
import sys
import threading
import time
from types import SimpleNamespace
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
from power_watch import PowerWatch
from owned_window import choose_and_close
checks=0


def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')


def until(predicate):
    deadline=time.monotonic()+3
    while time.monotonic()<deadline:
        if predicate(): return True
        time.sleep(0.005)
    return False


class Child:
    pid=73
    def __init__(self, exits=True):
        self.returncode=None
        self.exits=exits
        self.waits=[]
    def poll(self): return self.returncode
    def wait(self,timeout):
        self.waits.append(timeout)
        if not self.exits: raise subprocess.TimeoutExpired('fixture',timeout)
        self.returncode=0
        return 0


for mode in ('normal','timeout','denied','unowned','exited','blocked','clean'):
    child=None if mode=='unowned' else Child(mode!='timeout')
    if mode=='exited': child.returncode=0
    logs=[]; calls=[]; unplug=threading.Event(); release=threading.Event(); entered=threading.Event()
    def read():
        if unplug.is_set():
            if mode=='blocked':
                entered.set(); release.wait(3); return
            raise RuntimeError('fixture unplug')
    def close_request(c):
        calls.append(c)
        return mode!='denied'
    w=PowerWatch(child,logs.append,close_request,read=read,interval=0.02,expiry=0.2,close_timeout=0.1)
    try:
        check(until(w.allowed))
        if mode=='clean':
            w.close();check(not w.allowed() and not w.stop.is_set() and not calls)
            continue
        unplug.set()
        if mode=='blocked': check(entered.wait(1))
        check(w.stop.wait(2) and not w.allowed())
        check(w.done.wait(2))
        expected='manual_stop_required' if mode in ('timeout','denied','unowned') else 'owned_child_exited'
        check(w.outcome==expected)
        check(len(calls)==(0 if mode in ('unowned','exited') else 1))
        check(len(logs)==2 and 'New host orders disabled' in logs[0])
        unplug.clear();release.set()
        check(not w.allowed() and w.stop.is_set())
    finally:
        release.set();w.close()

c=Child();posted=[]
post=lambda hwnd: (posted.append(hwnd) or True)
for windows in ([],[1,2],[3]):
    check(not choose_and_close(c,windows,lambda h:73 if h in (1,2) else 44,post))
check(not posted)
check(choose_and_close(c,[1,3],lambda h:73 if h==1 else 44,post) and posted==[1])
ids=iter((73,44))
check(not choose_and_close(c,[1],lambda _:next(ids),post) and posted==[1])
c.returncode=0
check(not choose_and_close(c,[1],lambda _:73,post))
# Exercise actual legacy monitor early exit: no blocking process-list query.
source=ROOT/'rebuild'/'launch03.py'
node=next(n for n in ast.parse(source.read_text()).body if isinstance(n,ast.FunctionDef) and n.name=='monitor')
exec(compile(ast.Module(body=[node],type_ignores=[]),str(source),'exec'))
stop=threading.Event();stop.set();done=threading.Event();done.set()
reader=SimpleNamespace(power_watch=SimpleNamespace(stop=stop,done=done))
processes=lambda: (_ for _ in ()).throw(AssertionError('must not query process list'))
check(monitor(None,reader,SimpleNamespace(is_alive=lambda:True))==2 and reader.process_status=='power stop')
# Actual Commander POST handler: authenticated mutations denied, status readable.
source=ROOT/'rebuild'/'commander03.py'
node=next(n for n in ast.walk(ast.parse(source.read_text(encoding='utf8'))) if isinstance(n,ast.FunctionDef) and n.name=='do_POST')
exec(compile(ast.Module(body=[node],type_ignores=[]),str(source),'exec'))
MAX=100000
reader=SimpleNamespace(power_watch=SimpleNamespace(allowed=lambda:False))
called=[]
debug=SimpleNamespace(token='fixture',campaign=SimpleNamespace(describe=lambda:{'status':'fixture'}),submit=lambda *_:(called.append('submit') or {}))
for path in ('/api/debug','/api/market','/api/debug-market','/api/campaign','/api/enemy-settings','/api/debug-money'):
    responses=[];raw=b'{}'
    req=SimpleNamespace(path=path,headers={'Host':'127.0.0.1:8765','Origin':'http://127.0.0.1:8765','X-Stasi-Debug':'fixture','Content-Type':'application/json','Content-Length':str(len(raw))},server=SimpleNamespace(server_port=8765),client_address=('127.0.0.1',0),connection=SimpleNamespace(settimeout=lambda _:None),rfile=io.BytesIO(raw),reply_json=lambda status,data:responses.append((status,data)))
    do_POST(req)
    check(responses[0][0]==409 and 'power' in responses[0][1]['error'])
responses=[];raw=b'{"action":"status"}'
req.path='/api/campaign';req.headers['Content-Length']=str(len(raw));req.rfile=io.BytesIO(raw)
do_POST(req);check(responses==[(200,{'status':'fixture'})])
reader.power_watch.allowed=lambda:True
responses=[];raw=b'{}';req.path='/api/debug';req.headers['Content-Length']=str(len(raw));req.rfile=io.BytesIO(raw)
do_POST(req);check(responses==[(202,{})] and called==['submit'])
print(f'{checks} continuous AC, owned-window and HTTP assertions passed')
