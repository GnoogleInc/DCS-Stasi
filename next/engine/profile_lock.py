"""Cooperative, nonblocking OS lock for a single candidate host profile.

All cooperating writers must acquire before touching the spool. Does not
fence an unmodified legacy host, another user, or DCS hook consumption.
"""
import os
from pathlib import Path


class ProfileBusy(RuntimeError):
    pass


class ProfileLock:
    def __init__(self, profile):
        root = Path(profile).resolve(strict=True)
        if not root.is_dir():
            raise ValueError('profile must be a directory')
        self.path = root / '.stasi-next-authority.lock'
        self._file = self.path.open('a+b', buffering=0)
        try:
            # Windows permits a byte-range lock beyond EOF. No initial write
            # is necessary. Never truncate or unlink the lock file.
            self._file.seek(0)
            if os.name == 'nt':
                import msvcrt
                msvcrt.locking(self._file.fileno(), msvcrt.LK_NBLCK, 1)
            elif os.name == 'posix':
                import fcntl
                fcntl.flock(self._file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            else:
                raise ProfileBusy('unsupported lock platform')
            self._pid = os.getpid()
            if not self.held():
                raise ProfileBusy('lock identity unavailable')
        except BaseException:
            self._file.close()
            raise

    def held(self):
        if self._file.closed or os.getpid() != self._pid:
            return False
        try:
            a, b = os.fstat(self._file.fileno()), self.path.stat()
            return bool(a.st_ino and (a.st_dev,a.st_ino)==(b.st_dev,b.st_ino))
        except OSError:
            return False

    def close(self):
        # Closing our handle releases the OS lock; never remove the file.
        self._file.close()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()
