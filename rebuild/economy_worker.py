"""Use the optional C++ worker for campaign economy; retain the Python fallback."""
import logging
import shutil
import subprocess
from pathlib import Path
import sys

import economy05

ROOT = Path(__file__).resolve().parents[1]


def find_worker():
    build = ROOT / 'out' / 'stasi-next'
    name = 'StasiWorker.exe' if sys.platform == 'win32' else 'StasiWorker'
    for folder in (build / 'Release', build):
        path = folder / name
        if path.is_file():
            return path
    return None


def prepare_worker(report):
    """Build once when a compiler is available. A missing toolchain never blocks DCS."""
    found = find_worker()
    if found is not None:
        report('Campaign engine: C++ worker available')
        return found
    cmake = shutil.which('cmake')
    compiler = shutil.which('g++')
    source = ROOT / 'next' / 'engine' / 'worker.cpp'
    build = ROOT / 'out' / 'stasi-next'
    if not source.is_file() or not (cmake or compiler):
        report('Campaign engine: Python (optional C++ build tools not installed)')
        return None
    report('Campaign engine: building C++ worker')
    try:
        if cmake:
            subprocess.run([cmake, '-S', str(ROOT / 'next'), '-B', str(build),
                            '-DBUILD_TESTING=OFF'], check=True, timeout=90)
            subprocess.run([cmake, '--build', str(build), '--config', 'Release'],
                           check=True, timeout=90)
        else:
            build.mkdir(parents=True, exist_ok=True)
            name = 'StasiWorker.exe' if sys.platform == 'win32' else 'StasiWorker'
            temporary = build / (name + '.tmp')
            subprocess.run([compiler, '-std=c++20', '-O2', str(source), '-o', str(temporary)],
                           check=True, timeout=90)
            temporary.replace(build / name)
    except (OSError, subprocess.SubprocessError) as exc:
        report('Campaign engine: C++ build unavailable; using Python (' + str(exc) + ')')
        return None
    found = find_worker()
    report('Campaign engine: ' + ('C++ worker available' if found else 'Python fallback'))
    return found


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
