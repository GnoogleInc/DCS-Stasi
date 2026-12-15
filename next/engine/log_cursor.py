"""Bounded append-only evidence window; diagnostic, not native effect proof."""
import os
from pathlib import Path


class LogGap(RuntimeError):
    pass


class LogCursor:
    MAX_BYTES = 256 * 1024
    MAX_LINES = 512
    MAX_LINE = 4096
    ANCHOR = 256

    def __init__(self, path):
        self.path = Path(path).resolve(strict=True)
        self._file = self.path.open('rb', buffering=0)
        self._failed = False
        self._lines = []
        self._bytes = 0
        self._partial = b''
        try:
            info = os.fstat(self._file.fileno())
            self._identity = self._id(info)
            self._offset = info.st_size
            self._anchor = self._tail(self._offset)
            if self._offset and not self._anchor.endswith(b'\n'):
                raise LogGap('initial log ends in partial record')
            self._verify()
        except BaseException:
            self._file.close()
            raise

    @staticmethod
    def _id(info):
        if not info.st_ino:
            raise LogGap('file identity unavailable')
        return info.st_dev, info.st_ino

    def _tail(self, offset):
        n = min(offset, self.ANCHOR)
        self._file.seek(offset-n)
        data = self._file.read(n)
        if len(data) != n:
            raise LogGap('short anchor read')
        return data

    def _verify(self):
        info = os.fstat(self._file.fileno())
        if (self._id(info) != self._identity or
                self._id(self.path.stat()) != self._identity or
                info.st_size < self._offset or self._tail(self._offset) != self._anchor):
            raise LogGap('log identity, size or anchor changed')
        return info.st_size

    def poll(self):
        """Return the accumulated complete records; latch on discontinuity."""
        if self._failed or self._file.closed:
            raise LogGap('evidence cursor closed or fenced')
        try:
            size = self._verify()
            pending = size-self._offset
            if self._bytes + pending > self.MAX_BYTES:
                raise LogGap('evidence byte budget exhausted')
            self._file.seek(self._offset)
            data = self._file.read(pending)
            if len(data) != pending or not data.startswith(self._partial):
                raise LogGap('short read or partial record changed')
            self._verify()
            end = data.rfind(b'\n')+1
            complete, partial = data[:end], data[end:]
            records = complete.split(b'\n')[:-1] if end else []
            if (len(partial)>self.MAX_LINE or any(len(r)>self.MAX_LINE for r in records) or
                    len(self._lines)+len(records)>self.MAX_LINES):
                raise LogGap('evidence record budget exhausted')
            # Derive the next anchor from bytes actually observed, not a later reread.
            anchor = (self._anchor+complete)[-self.ANCHOR:]
            self._offset += end
            self._bytes += end
            self._anchor = anchor
            self._partial = partial
            self._verify()
            self._lines.extend(records)
            return tuple(self._lines)
        except (OSError, LogGap) as exc:
            self._failed = True
            raise LogGap('evidence continuity lost') from exc

    def close(self):
        self._file.close()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()
