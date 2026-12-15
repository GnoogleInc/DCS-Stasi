"""Exercise real launcher entrypoint in an isolated mock host; never start DCS."""
import argparse
import ast
from contextlib import contextmanager
import importlib.util
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'next'/'engine'))
# Also support a partial local mirror whose next directory has a different name.
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from profile_lock import ProfileLock
source=ROOT/'rebuild'/'launch03.py'
tree=ast.parse(source.read_text(encoding='utf8'))
nodes=[n for n in tree.body if isinstance(n,ast.FunctionDef) and n.name in ('profile_authority','main')]
assert len(nodes)==2
exec(compile(ast.Module(body=nodes,type_ignores=[]),str(source),'exec'))
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

with tempfile.TemporaryDirectory() as tmp:
    profile=Path(tmp); (profile/'Logs').mkdir()
    log=profile/'Logs'/'dcs.log'; log.write_bytes(b'log\n')
    DEFAULT_DCS=profile/'DCS.exe'; DEFAULT_DCS.touch()
    MISSION=profile/'mission.miz'; MISSION.touch()
    # Use actual shared lock from the same directory as the fixture.
    ROOT=Path(__file__).resolve().parents[2]
    if not (ROOT/'next'/'engine'/'profile_lock.py').exists():
        ROOT=profile/'checkout'; (ROOT/'next'/'engine').mkdir(parents=True)
        (ROOT/'next'/'engine'/'profile_lock.py').write_bytes((Path(__file__).resolve().parents[1]/'engine'/'profile_lock.py').read_bytes())
    os=SimpleNamespace(name='nt')
    require_ac=lambda: None
    default_log=lambda: log
    CONFIG={'aircraft_prices':{}}
    liveries07=SimpleNamespace(discover=lambda *_:{})
    report=lambda *_:None
    events=[]
    def owned(label):
        try: contender=ProfileLock(profile)
        except OSError: events.append(label)
        else:
            contender.close(); raise AssertionError('lock missing at '+label)
    def processes(): owned('process_check'); return []
    def Reader(path): owned('reader'); return SimpleNamespace(path=path)
    def handler(*_): return None
    @contextmanager
    def ThreadingHTTPServer(*_):
        owned('server_enter')
        try: yield SimpleNamespace()
        finally: owned('server_exit')
    def DebugBridge(*_):
        owned('bridge_constructor')
        return SimpleNamespace(profile=profile,campaign=SimpleNamespace(ready_path='fixture'))
    @contextmanager
    def installed_debug_hook(*_):
        owned('hook_enter')
        try: yield
        finally: owned('hook_exit')
    @contextmanager
    def autosave(*_):
        owned('autosave_enter')
        try: yield
        finally: owned('autosave_exit')
    def run_server(*_): owned('run'); return 42
    with patch.object(sys,'argv',['launch03.py']):
        with ProfileLock(profile):
            try: main()
            except RuntimeError as exc: check('profile ownership' in str(exc))
            else: check(False)
            check(events==[])
        check(main()==42)
        check(events==['process_check','reader','server_enter','bridge_constructor','hook_enter','autosave_enter','run','autosave_exit','hook_exit','server_exit'])
        with ProfileLock(profile) as lock: check(lock.held())
        def run_server(*_): owned('failure'); raise ValueError('fixture failure')
        try: main()
        except ValueError: check(True)
        else: check(False)
        check(events[-4:]==['failure','autosave_exit','hook_exit','server_exit'])
        with ProfileLock(profile) as lock: check(lock.held())
print(f'{checks} launcher ownership assertions passed')
