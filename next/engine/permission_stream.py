"""Persistent denial-only child channel; never used to authorise real work."""
from pathlib import Path
from queue import Queue, Empty
import secrets
import struct
import subprocess
import threading
from permission_wire import Frame, Receiver, encode


class LinkError(RuntimeError):
    pass


class PermissionStream:
    def __init__(self, executable):
        path = Path(executable)
        if not path.is_absolute() or not path.is_file():
            raise ValueError('absolute trusted diagnostic executable required')
        self._owner = threading.get_ident()
        self._key = secrets.token_bytes(32)
        self._binding = tuple(secrets.randbelow((1 << 64)-1)+1 for _ in range(3))
        self._receiver = Receiver(self._key,self._binding)
        self._sequence = 0
        self._closed = False
        self._thread = None
        self._child = subprocess.Popen([str(path),'--stream'],stdin=subprocess.PIPE,
                                       stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
                                       bufsize=0,shell=False)

    def _check_owner(self):
        if threading.get_ident()!=self._owner:
            raise LinkError('single owner required')

    @property
    def pid(self):
        return self._child.pid

    @property
    def closed(self):
        return self._closed

    def exchange(self, *, timeout=3):
        self._check_owner()
        if self._closed:
            raise LinkError('connection fenced')
        if type(timeout) not in (int,float) or not 0<timeout<=3:
            raise ValueError('invalid diagnostic deadline')
        if self._sequence>=4096 or self._child.poll() is not None:
            self.close()
            raise LinkError('connection exhausted or child exited')
        i=self._sequence+1
        raw=encode(self._key,Frame(1,self._binding,i,i,0,0,0,0))
        if i==1:
            raw=self._key+struct.pack('>3QB',*self._binding,0)+raw
        child=self._child
        result=Queue(maxsize=1)

        def transfer():
            try:
                pending=memoryview(raw)
                while pending:
                    n=child.stdin.write(pending)
                    if not n:
                        raise LinkError('short write')
                    pending=pending[n:]
                data=bytearray()
                while len(data)<112:
                    chunk=child.stdout.read(112-len(data))
                    if not chunk:
                        raise LinkError('child disconnected')
                    data.extend(chunk)
                result.put(bytes(data))
            except Exception as exc:
                result.put(exc)

        self._thread=threading.Thread(target=transfer,daemon=True)
        try:
            self._thread.start()
            reply=result.get(timeout=timeout)
            self._thread.join(timeout=0.1)
            if isinstance(reply,Exception) or self._thread.is_alive() or child.poll() is not None:
                raise LinkError('diagnostic transfer failed')
            frame=self._receiver.receive(reply)
            if frame!=Frame(2,self._binding,i,i,i,1,1,0):
                raise LinkError('invalid or non-denying reply')
            self._sequence=i
            return frame
        except BaseException as exc:
            self.close()
            if isinstance(exc,Empty):
                raise LinkError('diagnostic deadline expired') from exc
            raise

    def close(self):
        self._check_owner()
        # Fence before cleanup. Repeat cleanup if prior exit was uncertain.
        self._closed=True
        child=self._child
        try:
            if child.poll() is None:
                child.kill()
            child.wait(timeout=2)
        except (OSError,subprocess.TimeoutExpired) as exc:
            raise LinkError('diagnostic child exit not verified') from exc
        finally:
            if self._thread and self._thread.ident is not None:
                self._thread.join(timeout=1)
            if not self._thread or not self._thread.is_alive():
                child.stdin.close()
                child.stdout.close()
        if self._thread and self._thread.is_alive():
            raise LinkError('diagnostic pipe thread still running')

    def __enter__(self):
        return self

    def __exit__(self,*_):
        self.close()
