"""Single-owner, persistent shadow worker over inherited child pipes.

Diagnostic only: no campaign state writes, native dispatch or safety grants.
The executable must be trusted and must not spawn descendants. Keep this
blocking diagnostic client away from DCS callbacks and the safety loop.
"""
from dataclasses import dataclass
from pathlib import Path
from queue import Queue, Empty
from uuid import uuid4
import subprocess
import threading

from shadow_client import MAX_U64, Request, Reply, ShadowError, _encode, _parse


class PersistentWorker:
    def __init__(self, executable):
        path = Path(executable)
        if not path.is_absolute() or not path.is_file():
            raise ValueError('absolute trusted worker executable required')
        self._owner = threading.get_ident()
        self._sequence = 0
        self._closed = False
        self._thread = None
        self._child = subprocess.Popen([str(path), '--shadow-stdio'], stdin=subprocess.PIPE,
                                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                       bufsize=0, shell=False)

    def _check_owner(self):
        if threading.get_ident() != self._owner:
            raise ShadowError('worker client is single-owner')

    @property
    def pid(self):
        return self._child.pid

    def exchange(self, requests, *, timeout=5):
        self._check_owner()
        if self._closed:
            raise ShadowError('worker link closed')
        if type(timeout) not in (int, float) or not 0 < timeout <= 10:
            raise ValueError('invalid shadow timeout')
        # Reuse the one-shot request validator; replace only the link sequence.
        raw = _encode(requests)
        requests = tuple(requests)
        if self._sequence > MAX_U64 - len(requests):
            self.close()
            raise ShadowError('worker sequence exhausted')
        first = self._sequence + 1
        child = self._child
        result = Queue(maxsize=1)

        def transfer():
            try:
                output = []
                for i, frame in enumerate(raw.splitlines(), first):
                    fields = frame.split(b' ')
                    fields[2] = str(i).encode('ascii')
                    remaining = memoryview(b' '.join(fields) + b'\n')
                    while remaining:
                        n = child.stdin.write(remaining)
                        if not n:
                            raise ShadowError('short worker write')
                        remaining = remaining[n:]
                    line = child.stdout.readline(129)
                    # Max response is 128 bytes, including line ending.
                    if len(line) > 128 or not line.endswith(b'\n'):
                        raise ShadowError('worker reply incomplete or oversized')
                    parts = line.split(b' ')
                    if len(parts) != 7 or parts[3] != str(i).encode('ascii'):
                        raise ShadowError('worker sequence mismatch')
                    # _parse checks sequence relative to this batch.
                    parts[3] = str(i-first+1).encode('ascii')
                    output.append(b' '.join(parts))
                result.put(_parse(b''.join(output), requests))
            except Exception as exc:
                result.put(exc)

        self._thread = threading.Thread(target=transfer, daemon=True)
        self._thread.start()
        try:
            reply = result.get(timeout=timeout)
        except Empty as exc:
            self.close()
            raise ShadowError('persistent worker timed out') from exc
        except BaseException:
            self.close()
            raise
        self._thread.join(timeout=1)
        if isinstance(reply, Exception) or self._thread.is_alive() or child.poll() is not None:
            self.close()
            raise ShadowError('persistent worker exchange failed') from (reply if isinstance(reply, Exception) else None)
        self._sequence += len(requests)
        return reply

    def close(self):
        self._check_owner()
        if self._closed:
            return
        self._closed = True
        child = self._child
        try:
            # This child has no mutable state; terminate only our owned process.
            if child.poll() is None:
                child.kill()
            child.wait(timeout=2)
        except (OSError, subprocess.TimeoutExpired) as exc:
            raise ShadowError('worker exit not verified') from exc
        finally:
            if self._thread:
                self._thread.join(timeout=1)
            if not self._thread or not self._thread.is_alive():
                child.stdin.close()
                child.stdout.close()
        if self._thread and self._thread.is_alive():
            raise ShadowError('worker pipe thread did not exit')

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()


@dataclass(frozen=True)
class Review:
    session: str
    epoch: int
    revision: int
    replies: tuple[Reply, ...]


class ShadowSession:
    """In-memory diagnostic replacement fence, not durable authority activation."""
    def __init__(self, executable, revision):
        self._worker = self._candidate(executable, revision)
        self._epoch = 1
        self._session = uuid4().hex

    @staticmethod
    def _candidate(executable, revision):
        worker = PersistentWorker(executable)
        try:
            if worker.exchange([Request('PING', revision)]) != (Reply('PING', revision, (1, 0)),):
                raise ShadowError('candidate failed handshake')
            return worker
        except BaseException:
            worker.close()
            raise

    def review(self, requests):
        if not requests or len({r.revision for r in requests}) != 1:
            raise ValueError('review requires one immutable revision')
        return Review(self._session, self._epoch, requests[0].revision, self._worker.exchange(requests))

    def current(self, review, revision):
        return (not self._worker._closed and self._worker._child.poll() is None and
                review.session == self._session and review.epoch == self._epoch and review.revision == revision)

    def replace(self, executable, revision):
        self._worker._check_owner()
        # Candidate is read-only. Rejection leaves incumbent untouched.
        if self._epoch == MAX_U64:
            raise ShadowError('epoch exhausted')
        candidate = self._candidate(executable, revision)
        try:
            self._worker.close()
        except BaseException:
            candidate.close()
            raise
        self._epoch += 1
        self._worker = candidate

    def close(self):
        self._worker.close()
