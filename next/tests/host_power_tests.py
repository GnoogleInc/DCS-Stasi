"""Pure Windows power policy and real launcher AST fixtures; no DCS."""
import argparse
import ast
from pathlib import Path
import sys
from types import SimpleNamespace
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'rebuild'))
import host_power
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except RuntimeError: check(True)
    else: check(False)

check(host_power.ctypes.sizeof(host_power.PowerStatus)==12)
for raw in ((1,128,255),(1,8,90),(1,0,11),(1,1,100),(1,2,20)):
    check(host_power.require_ac(lambda:raw) is None)
for raw in ((0,8,90),(255,8,90),(1,255,90),(1,16,90),(1,4,90),(1,12,90),
            (1,8,10),(1,8,255),(True,8,90),(1,-1,90),(2,128,255),(1,8,101)):
    rejects(lambda:host_power.require_ac(lambda:raw))
source=ROOT/'rebuild'/'launch03.py'
tree=ast.parse(source.read_text(encoding='utf8'))
nodes=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('main','run_server')]
check(len(nodes)==2)
exec(compile(ast.Module(body=nodes,type_ignores=[]),str(source),'exec'))
# First gate runs before any path lookup, profile lock, server or native action.
os=SimpleNamespace(name='nt')
default_log=lambda: Path('unused.log')
DEFAULT_DCS=Path('unused.exe')
require_ac=lambda:host_power.require_ac(lambda:(0,0,90))
with patch.object(sys,'argv',['launch03.py']):
    rejects(main)
# Second gate must abort rather than enter the manual-launch fallback.
events=[]
class Thread:
    def __init__(self,**kwargs): pass
    def start(self): events.append('thread_start')
    def join(self): events.append('thread_join')
threading=SimpleNamespace(Thread=Thread)
server=SimpleNamespace(serve_forever=lambda:None,server_port=8765,shutdown=lambda:events.append('shutdown'))
report=lambda *_:None
subprocess=SimpleNamespace(Popen=lambda *_a,**_k:events.append('launch'))
webbrowser=SimpleNamespace(open=lambda *_:events.append('browser'))
args=SimpleNamespace(dcs=Path('unused.exe'),log=Path('unused.log'))
reader=SimpleNamespace()
rejects(lambda:run_server(server,args,'fixture',reader))
check(events==[])
# Allowed power takes the normal route, not a new process-control path.
require_ac=lambda:host_power.require_ac(lambda:(1,128,255))
subprocess.Popen=lambda *_a,**_k: (events.append('launch') or SimpleNamespace(pid=123))
monitor=lambda *_:42
request_close=lambda _:False
PowerWatch=lambda *_: (events.append('watch_start') or SimpleNamespace(close=lambda:events.append('watch_close')))
events.clear()
check(run_server(server,args,'fixture',reader)==42)
check(events==['launch','watch_start','thread_start','browser','shutdown','thread_join','watch_close'])
print(f'{checks} AC startup assertions passed')
