"""Validate the offline qualification orchestrator with simulated tools."""
from pathlib import Path
import json
import sys
import tempfile
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'tools'))
from qualify_guard import qualify,validate_probe,TESTS,TARGETS
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(kind,fn):
    try: fn()
    except kind: check(True)
    else: check(False)

probe='state=STARTUP_HOLD\nnormal_work=false\nprotection_operational=false\n'
check(validate_probe(probe)['state']=='STARTUP_HOLD')
for bad in ('',probe+'state=STARTUP_HOLD\n',probe.replace('normal_work=false','normal_work=true'),probe.replace('protection_operational=false','protection_operational=true')):
    rejects(ValueError,lambda:validate_probe(bad))
for windows in (False,True):
    with tempfile.TemporaryDirectory() as directory:
        build=Path(directory); calls=[]
        def run(args,timeout):
            calls.append(args)
            if '--build' in args:
                check(all(t in args for t in TARGETS))
                check(('owned_process_tests' in args)==windows)
                (build/('StasiGuard.exe' if windows else 'StasiGuard')).touch()
            if '--show-only=json-v1' in args:
                return json.dumps({'tests':[{'name':t} for t in TESTS+(('owned_process',) if windows else ())]})
            if '--probe' in args: return probe
            return 'fixture passed'
        with patch('qualify_guard.shutil.which',side_effect=lambda n:n):
            result=qualify(build,build,run=run,windows=windows)
        check(result['offline_tests_passed'] and not result['protection_operational'])
        check(not result['hardware_provider_qualified'])
        check(len(calls)==5 and '--no-tests=error' in calls[3])
        check(('owned_process' in result['required_tests'])==windows)
with tempfile.TemporaryDirectory() as directory:
    build=Path(directory)
    with patch('qualify_guard.shutil.which',side_effect=lambda n:n):
        rejects(RuntimeError,lambda:qualify(build,build,run=lambda *_:'{"tests":[]}',windows=False))
print(f'{checks} qualification orchestration assertions passed')
