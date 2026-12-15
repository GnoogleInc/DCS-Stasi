"""Use the optional C++ worker for campaign income; retain the Python fallback."""
import logging
from pathlib import Path
import sys

import economy05

ROOT = Path(__file__).resolve().parents[1]


def find_worker():
    build = ROOT / 'out' / 'stasi-next'
    for folder in (build / 'Release', build):
        for name in ('StasiWorker.exe', 'StasiWorker'):
            path = folder / name
            if path.is_file():
                return path
    return None


class EconomyWorker:
    """One worker per campaign save thread, no separate campaign state."""
    def __init__(self, executable=None):
        self.executable = find_worker() if executable is None else Path(executable)
        self.client = None
        self.revision = 0

    def income(self, previous, old_seconds, seconds, rate):
        if self.executable is not None:
            try:
                if self.client is None:
                    directory = str(ROOT / 'next' / 'engine')
                    if directory not in sys.path:
                        sys.path.insert(0, directory)
                    from persistent_client import PersistentWorker
                    self.client = PersistentWorker(self.executable.resolve())
                    logging.info('Campaign income: C++ worker enabled')
                from shadow_client import Request
                if type(seconds) is not int or seconds < old_seconds:
                    raise ValueError('Invalid campaign clock')
                self.revision += 1
                request = Request('INCOME', self.revision,
                                  (previous['earned'], previous['carry'], seconds-old_seconds, rate))
                reply, = self.client.exchange([request], timeout=1)
                earned, carry = reply.values
                if not previous['earned'] <= earned < 10**12 or not 0 <= carry < economy05.PERIOD:
                    raise ValueError('Invalid worker income result')
                return earned, carry
            except (ImportError, OSError, RuntimeError, ValueError) as exc:
                logging.warning('Campaign income: using Python fallback (%s)', exc)
                self.close()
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
