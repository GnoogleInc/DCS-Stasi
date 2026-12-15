"""Legacy host AC watchdog. No forced termination or new checkpoint claim."""
import subprocess
import threading
import time
from host_power import require_ac


class PowerWatch:
    """One read thread and independent decision thread, one host lifetime."""
    def __init__(self, child, report, close_request, *, read=require_ac,
                 interval=1.0, expiry=3.0, close_timeout=15.0):
        self.child, self.report, self.close_request = child, report, close_request
        self.read, self.interval, self.expiry = read, interval, expiry
        self.close_timeout = close_timeout
        self.stop = threading.Event()
        self.done = threading.Event()
        self._halt = threading.Event()
        self._lock = threading.Lock()
        self._started = time.monotonic()
        self._fresh = None
        self.reason = None
        self.outcome = None
        self._reader = threading.Thread(target=self._acquire, daemon=True)
        self._decision = threading.Thread(target=self._supervise, daemon=True)
        self._reader.start()
        self._decision.start()

    def _trip(self, reason):
        with self._lock:
            if not self.stop.is_set() and not self._halt.is_set():
                self.reason = reason
                self.stop.set()

    def _acquire(self):
        while not self._halt.is_set() and not self.stop.is_set():
            started = time.monotonic()
            try:
                self.read()
            except Exception as exc:
                self._trip('AC verification failed: '+str(exc))
                return
            with self._lock:
                if not self.stop.is_set() and not self._halt.is_set():
                    now = time.monotonic()
                    base = self._started if self._fresh is None else self._fresh
                    if now < started or started < base or now-base >= self.expiry:
                        self.reason = 'AC telemetry expired'
                        self.stop.set()
                    else:
                        self._fresh = started
            if self._halt.wait(self.interval):
                return

    def allowed(self):
        with self._lock:
            now = time.monotonic()
            base = self._started if self._fresh is None else self._fresh
            if not self.stop.is_set() and (now < base or now-base >= self.expiry):
                self.reason = 'AC telemetry expired'
                self.stop.set()
            return not self._halt.is_set() and not self.stop.is_set() and self._fresh is not None

    def _supervise(self):
        while not self._halt.is_set():
            self.allowed()
            if self.stop.wait(min(self.interval, 0.25)):
                break
        if not self.stop.is_set():
            return
        try:
            self.report('STASI POWER STOP: '+self.reason+'. New host orders disabled.')
            if self.child is None:
                self.outcome = 'manual_stop_required'
            elif self.child.poll() is not None:
                self.outcome = 'owned_child_exited'
            elif self.close_request(self.child) is True:
                try:
                    self.child.wait(timeout=self.close_timeout)
                    self.outcome = 'owned_child_exited'
                except subprocess.TimeoutExpired:
                    self.outcome = 'manual_stop_required'
            else:
                self.outcome = 'manual_stop_required'
        except Exception:
            self.outcome = 'manual_stop_required'
        finally:
            try:
                self.report('Owned DCS process exited; no new checkpoint verified.' if self.outcome=='owned_child_exited'
                            else 'Close DCS manually now; automatic exit not verified.')
            finally:
                self.done.set()

    def close(self):
        self._halt.set()
        # A stuck read cannot delay host cleanup. No second reader is started.
        self._decision.join(timeout=self.close_timeout+1)
        self._reader.join(timeout=0.1)
