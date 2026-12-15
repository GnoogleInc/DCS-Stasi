"""Optional diagnostic handoff joining profile lock, existing bridge and log cursor.

Not a launcher. Only trusted local host code may call it. The profile lock
covers cooperating processes only, and no receipt is automatically settled.
"""
from pathlib import Path
from airfield_receipts import ReceiptReview, review_airfield
from log_cursor import LogCursor, LogGap
from native_dispatch import dispatch_next
from profile_lock import ProfileLock


class DispatchWindow:
    def __init__(self, bridge, lock):
        if type(lock) is not ProfileLock or not lock.held():
            raise ValueError('held profile lock required')
        profile = Path(bridge.profile).resolve(strict=True)
        log = Path(bridge.reader.path).resolve(strict=True)
        if lock.path.parent != profile or log.parent.parent != profile:
            raise ValueError('profile and log do not match lock')
        self.bridge, self.lock = bridge, lock
        self.cursor = LogCursor(log)
        self.result = None
        self._attempted = False

    def dispatch(self, box, lease, *, owner, permit):
        if self._attempted or self.cursor._file.closed:
            raise RuntimeError('window is single-use')
        self._attempted = True
        # Opening the cursor precedes publication; include the request's
        # earliest synchronous response. No permission is minted here.
        def allowed():
            return self.lock.held() and callable(permit) and permit() is True
        self.result = dispatch_next(box, lease, self.bridge, owner=owner, permit=allowed)
        return self.result

    def review(self):
        if self.result is None or self.result.state != 'submitted' or not self.lock.held():
            return ReceiptReview('incomplete_window')
        try:
            lines = self.cursor.poll()
        except LogGap:
            return ReceiptReview('incomplete_window')
        return review_airfield(self.result.envelope, lines, window_complete=True)

    def close(self):
        self.cursor.close()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()
