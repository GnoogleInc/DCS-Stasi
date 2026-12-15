"""Build and exercise StasiGuard offline in a fresh temporary directory.

No DCS launch, profile modification, driver installation, or approval of live
protection. Run on the intended Windows host for platform-specific evidence.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT=Path(__file__).resolve().parents[1]
TARGETS=('StasiGuard','guard_policy_tests','supervisor_tests','guard_integration_tests',
         'host_metrics_tests','supervisor_driver_tests','monitor_loop_tests',
         'host_acquisition_tests','permission_issuer_tests','permission_wire_tests',
         'StasiPermissionProbe','sensor_acquisition_tests')
TESTS=('guard_policy','supervisor','guard_integration','host_metrics','supervisor_driver',
       'monitor_loop','host_acquisition','permission_issuer','permission_wire_cpp',
       'permission_wire_python','permission_probe','permission_stream','sensor_acquisition',
       'host_power','launcher_lock','power_watch','owned_bridge','save_receipt')


def command(args, timeout):
    result=subprocess.run(args,stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT,text=True,errors='replace',timeout=timeout,check=False)
    if result.returncode:
        raise RuntimeError(f'{args[0]} exited {result.returncode}\n{result.stdout[-16000:]}')
    return result.stdout


def validate_probe(output):
    values={}
    for line in output.splitlines():
        key,sep,value=line.partition('=')
        if not sep or key in values:
            raise ValueError('invalid or duplicate diagnostic field')
        values[key]=value
    required={'state':'STARTUP_HOLD','normal_work':'false','protection_operational':'false'}
    if any(values.get(k)!=v for k,v in required.items()):
        raise ValueError('diagnostic did not fail closed')
    return values


def qualify(root, build, *, run=command, windows=None):
    windows=os.name=='nt' if windows is None else windows
    targets=TARGETS+('owned_process_tests',) if windows else TARGETS
    tests=TESTS+('owned_process',) if windows else TESTS
    cmake=shutil.which('cmake')
    ctest=shutil.which('ctest')
    if not cmake or not ctest:
        raise RuntimeError('CMake and CTest must already be installed')
    root,build=Path(root),Path(build)
    if any(build.iterdir()):
        raise ValueError('qualification build directory must be empty')
    run([cmake,'-S',str(root),'-B',str(build),'-DBUILD_TESTING=ON','-DCMAKE_BUILD_TYPE=Release'],120)
    run([cmake,'--build',str(build),'--config','Release','--parallel','2','--target',*targets],240)
    listed=json.loads(run([ctest,'--test-dir',str(build),'-C','Release','--show-only=json-v1'],30))
    names={t['name'] for t in listed['tests']}
    missing=set(tests)-names
    if missing:
        raise RuntimeError('Required tests not registered: '+', '.join(sorted(missing)))
    expression='^('+'|'.join(tests)+')$'
    test_output=run([ctest,'--test-dir',str(build),'-C','Release','--no-tests=error',
                     '--output-on-failure','-R',expression],240)
    name='StasiGuard.exe' if windows else 'StasiGuard'
    executables=[p for p in (build/'Release'/name,build/name) if p.is_file()]
    if len(executables)!=1:
        raise RuntimeError('expected exactly one built diagnostic executable')
    probe=validate_probe(run([str(executables[0]),'--probe',str(build)],10))
    return dict(offline_tests_passed=True,platform='Windows' if windows else 'non-Windows',
                required_tests=list(tests),ctest_output=test_output,probe=probe,
                hardware_provider_qualified=False,protection_operational=False)


def main():
    argparse.ArgumentParser(description=__doc__).parse_args()
    with tempfile.TemporaryDirectory(prefix='stasi-guard-qualification-') as directory:
        print(json.dumps(qualify(ROOT,Path(directory)),indent=2))


if __name__=='__main__':
    main()
