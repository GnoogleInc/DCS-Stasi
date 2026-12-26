"""Use the optional C++ worker for campaign economy; retain the Python fallback."""
import logging
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
import sys

import economy05
from native_bundle import packaged

ROOT = Path(__file__).resolve().parents[1]


def find_worker():
    binary = packaged(ROOT / 'next/engine/worker.cpp', 'StasiWorker.exe')
    if binary:
        return binary
    build = ROOT / 'out' / 'stasi-next'
    name = 'StasiWorker.exe' if sys.platform == 'win32' else 'StasiWorker'
    for folder in (build / 'Release', build):
        path = folder / name
        if path.is_file():
            return path
    return None


def find_msvc():
    """Find a Visual Studio C++ installation even outside its developer prompt."""
    if sys.platform != 'win32':
        return None
    vswhere = shutil.which('vswhere.exe')
    if not vswhere:
        for key in ('ProgramFiles(x86)', 'ProgramFiles'):
            folder = os.environ.get(key)
            if folder:
                candidate = Path(folder) / 'Microsoft Visual Studio' / 'Installer' / 'vswhere.exe'
                if candidate.is_file():
                    vswhere = str(candidate)
                    break
    if not vswhere:
        return None
    try:
        output = subprocess.check_output(
            [vswhere, '-latest', '-products', '*', '-requires',
             'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
             '-property', 'installationPath', '-utf8'],
            timeout=10, encoding='utf-8', errors='replace')
    except (OSError, subprocess.SubprocessError):
        return None
    for installation in output.splitlines():
        if installation.strip():
            vcvars = Path(installation.strip()) / 'VC' / 'Auxiliary' / 'Build' / 'vcvars64.bat'
            if vcvars.is_file():
                return vcvars
    return None


def prepare_worker(report):
    """Build the single translation unit only when a usable compiler is present."""
    found = find_worker()
    if found is not None:
        report('Campaign engine: C++ worker available')
        return found
    source = ROOT / 'next' / 'engine' / 'worker.cpp'
    name = 'StasiWorker.exe' if sys.platform == 'win32' else 'StasiWorker'
    if not compile_target(report, source, name):
        return None
    found = find_worker()
    report('Campaign engine: ' + ('C++ worker available' if found else 'Python fallback'))
    return found


def compile_target(report, source, name, shared=False):
    """Compile one host target and atomically publish it to the build directory."""
    build = ROOT / 'out' / 'stasi-next'
    label = 'campaign library' if shared else 'worker'
    windows = sys.platform == 'win32'
    compiler = shutil.which('g++') or (None if windows else shutil.which('clang++') or shutil.which('c++'))
    cl = shutil.which('cl.exe') if windows else None
    vcvars = find_msvc() if windows and not compiler and not (cl and os.environ.get('INCLUDE') and os.environ.get('LIB')) else None
    if not source.is_file():
        report('Campaign engine: Python (C++ '+label+' source not found)')
        return None
    if not (compiler or cl or vcvars):
        report('Campaign engine: Python (no C++ compiler found; install Visual Studio Build Tools with Desktop development with C++ on Windows)')
        return None
    report('Campaign engine: building C++ '+label+' (' + ('GNU/Clang' if compiler else 'MSVC') + ')')
    try:
        build.mkdir(parents=True, exist_ok=True)
        msvc_flags = ['/LD'] if shared else []
        # Isolated compiler output avoids stale CMake/NMake caches and never
        # publishes a half-built executable. No compiler install is attempted.
        with tempfile.TemporaryDirectory(prefix='worker-', dir=build, ignore_cleanup_errors=True) as folder:
            work = Path(folder)
            temporary = work / name
            if compiler:
                flags = ['-static'] if windows else []
                if shared:
                    flags.extend(['-shared','-fno-fast-math','-ffp-contract=off'])
                    if not windows:
                        flags.append('-fPIC')
                subprocess.run([compiler, '-std=c++20', '-O2', *flags, str(source), '-o', str(temporary)],
                               cwd=work, check=True, timeout=90)
            elif vcvars:
                # vcvars configures PATH, INCLUDE and LIB for the SDK/compiler.
                # Use a local batch file with a simple basename, so cmd's
                # nested quote handling cannot break paths containing spaces.
                env = os.environ.copy()
                env['STASI_VCVARS'] = str(vcvars)
                env['STASI_WORKER_SOURCE'] = str(source)
                script = work / 'build-worker.cmd'
                command = 'cl.exe /nologo /EHsc /std:c++20 /O2 /MT ' + ' '.join(msvc_flags)
                command += ' "%STASI_WORKER_SOURCE%" /Fe:' + name + '\r\n'
                script.write_bytes(b'@echo off\r\n'
                                   b'call "%STASI_VCVARS%" >nul\r\n'
                                   b'if errorlevel 1 exit /b 1\r\n'
                                   + command.encode('ascii') +
                                   b'exit /b %errorlevel%\r\n')
                subprocess.run([os.environ.get('COMSPEC', 'cmd.exe'), '/d', '/c', script.name],
                               cwd=work, env=env, check=True, timeout=90)
            else:
                subprocess.run([cl, '/nologo', '/EHsc', '/std:c++20', '/O2', '/MT', *msvc_flags, str(source), '/Fe:' + name],
                               cwd=work, check=True, timeout=90)
            if not shared:
                # Verify that the result actually starts and speaks the worker protocol
                # before the normal launcher and economy thread can use it.
                reply = subprocess.check_output([str(temporary), '--shadow-stdio'],
                                                input=b'STASI1 PING 1 1\n', timeout=5)
                if reply.strip() != b'STASI1 OK PING 1 1 1 0':
                    raise ValueError('C++ worker handshake failed')
            # Windows scanners can briefly retain the executable after exit.
            # Retry publication; never let temporary cleanup invalidate a good build.
            for attempt in range(20):
                try:
                    temporary.replace(build / name)
                    break
                except OSError as exc:
                    if getattr(exc, 'winerror', None) not in (5, 32, 33) or attempt == 19:
                        raise
                    time.sleep(0.5)
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        report('Campaign engine: C++ build unavailable; using Python (' + str(exc) + ')')
        return None
    return build / name


class EconomyWorker:
    """One worker per campaign save thread, no separate campaign state."""
    def __init__(self, executable=None):
        self.executable = find_worker() if executable is None else Path(executable)
        self.client = None
        self.revision = 0

    def exchange(self, operation, arguments):
        if self.client is None:
            directory = str(ROOT / 'next' / 'engine')
            if directory not in sys.path:
                sys.path.insert(0, directory)
            from persistent_client import PersistentWorker
            self.client = PersistentWorker(self.executable.resolve())
            logging.info('Campaign economy: C++ worker enabled')
        from shadow_client import Request
        self.revision += 1
        reply, = self.client.exchange([Request(operation, self.revision, arguments)], timeout=1)
        return reply.values

    def fallback(self, exc):
        logging.warning('Campaign economy: using Python fallback (%s)', exc)
        self.close()

    def policy(self, sites, base_rate):
        kinds = tuple(sites)
        if self.executable is not None:
            try:
                rate, discount = self.exchange('POLICY', (len(kinds), kinds.count('oil'),
                                                          kinds.count('factory'), base_rate))
                if not 0 <= rate < 10**12 or discount not in (0, 10):
                    raise ValueError('Invalid worker policy result')
                return dict(rate=rate, factory_discount=discount)
            except (ImportError, OSError, RuntimeError, ValueError) as exc:
                self.fallback(exc)
        return economy05.site_policy(kinds, base_rate)

    def income(self, previous, old_seconds, seconds, rate):
        if type(seconds) is not int or seconds < old_seconds:
            raise ValueError('Invalid campaign clock')
        if self.executable is not None:
            try:
                earned, carry = self.exchange('INCOME', (previous['earned'], previous['carry'],
                                                        seconds-old_seconds, rate))
                if not previous['earned'] <= earned < 10**12 or not 0 <= carry < economy05.PERIOD:
                    raise ValueError('Invalid worker income result')
                return earned, carry
            except (ImportError, OSError, RuntimeError, ValueError) as exc:
                self.fallback(exc)
        return economy05.income(previous, old_seconds, seconds, rate)

    def close(self):
        self.executable = None
        if self.client is not None:
            try:
                self.client.close()
            except (OSError, RuntimeError):
                logging.exception('Could not verify economy worker exit')
            self.client = None

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()
