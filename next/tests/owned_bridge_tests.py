"""Exercise actual bridge methods with a temporary filesystem and mock host."""
import ast
import logging
import os
from pathlib import Path
import re
import secrets
import sys
import tempfile
import threading
import time

source = Path(__file__).resolve().parents[2]/'rebuild'/'debug_bridge.py'
tree = ast.parse(source.read_text(encoding='utf8'))
cls = next(n for n in tree.body if isinstance(n,ast.ClassDef) and n.name=='DebugBridge')
cls.body = [n for n in cls.body if isinstance(n,ast.FunctionDef) and n.name in ('_send','submit_owned_airfield','claim_owned_dispatch')]
assert len(cls.body)==3
exec(compile(ast.Module(body=[cls],type_ignores=[]),str(source),'exec'))
S,R = 'b'*32,'c'*32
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
    for mode in ('normal','revoked','busy','staged','wrong_session','duplicate','invalid','legacy','ownership','power_initial','power_late','power_owned_late'):
        root=Path(tmp)/mode;root.mkdir()
        b=DebugBridge();b.lock=threading.Lock();b.path=root/'request.txt'
        b.session=S;b.pending=None;b.last=None;b.clock=time.monotonic
        b._status=lambda:dict(session=S,control_enabled=True,enabled=True,message='ready')
        stage=b.path.with_suffix('.tmp')
        owner=b.claim_owned_dispatch(S) if mode not in ('legacy','power_initial','power_late') else None
        invoke=lambda: b.submit_owned_airfield('Normal',S,R,lambda:True,owner=owner)
        if mode.startswith('power_'):
            from types import SimpleNamespace
            readings=iter((False,) if mode=='power_initial' else (True,False))
            b.reader=SimpleNamespace(power_watch=SimpleNamespace(allowed=lambda:next(readings)))
            if mode=='power_initial': rejects(RuntimeError,lambda:b._send(S,'airfield','Normal',1))
            elif mode=='power_late': rejects(PermissionError,lambda:b._send(S,'airfield','Normal',1))
            else: rejects(RuntimeError,invoke)
            check(not b.path.exists() and not stage.exists() and b.pending is None)
        elif mode=='normal':
            check(invoke()['id']==R)
            check(b.path.read_bytes()==f'{S}|{R}|airfield|Normal|1\n'.encode())
            check(b.pending['id']==R and not stage.exists())
        elif mode=='ownership':
            rejects(RuntimeError,lambda:b.claim_owned_dispatch(S))
            rejects(RuntimeError,lambda:b._send(S,'airfield','Normal',1))
            rejects(RuntimeError,lambda:b.submit_owned_airfield('Normal',S,R,lambda:True,owner=object()))
            check(not b.path.exists())
            check(invoke()['id']==R)
        elif mode=='legacy':
            result=b._send(S,'airfield','Normal',1)
            check(re.fullmatch(r'[0-9a-f]{32}',result['id']) is not None)
            check(b.path.read_bytes()==f"{S}|{result['id']}|airfield|Normal|1\n".encode())
        elif mode=='revoked':
            readings=iter((True,False))
            rejects(RuntimeError,lambda:b.submit_owned_airfield('Normal',S,R,lambda:next(readings),owner=owner))
            check(not b.path.exists() and not stage.exists() and b.pending is None)
        elif mode=='busy':
            b.path.write_bytes(b'previous request')
            rejects(RuntimeError,invoke)
            check(b.path.read_bytes()==b'previous request')
        elif mode=='staged':
            stage.write_bytes(b'previous stage')
            rejects(RuntimeError,invoke)
            check(stage.read_bytes()==b'previous stage' and not b.path.exists())
        elif mode=='wrong_session':
            b.session='a'*32
            rejects(RuntimeError,invoke)
            check(not b.path.exists())
        elif mode=='duplicate':
            b.last={'id':R}
            rejects(RuntimeError,invoke)
            check(not b.path.exists())
        else:
            rejects(ValueError,lambda:b.submit_owned_airfield('other',S,R,lambda:True,owner=owner))
            rejects(ValueError,lambda:b.submit_owned_airfield('Normal',S,'bad',lambda:True,owner=owner))
            check(not b.path.exists())
print(f'{checks} exact-ID bridge assertions passed')
