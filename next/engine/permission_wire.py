"""Diagnostic STPERM1 codec, compatible with the guard's C++ codec.
No key provisioning, IPC, or production work authorisation is supplied.
"""
from dataclasses import dataclass
import hmac
import struct

HEADER = struct.Struct('>8sBB6x8Q')
MAGIC = b'STPERM1\0'
LIMIT = (1 << 64) - 1


@dataclass(frozen=True)
class Frame:
    kind: int
    binding: tuple[int, int, int]
    transport: int
    challenge: int
    permit: int
    power: int
    safety: int
    classes: int


def valid(f):
    if type(f) is not Frame or type(f.binding) is not tuple or len(f.binding) != 3:
        return False
    fields = (*f.binding, f.transport, f.challenge, f.permit, f.power, f.safety)
    if any(type(n) is not int or not 0 <= n <= LIMIT for n in fields):
        return False
    if not all(fields[:4]) or type(f.kind) is not int or type(f.classes) is not int or f.classes not in (0, 1, 3):
        return False
    if f.kind == 1:
        return bool(f.challenge and not (f.permit or f.power or f.safety or f.classes))
    if f.kind == 2:
        return bool(f.challenge and f.permit and f.power and f.safety)
    if f.kind == 3:
        return bool(f.power and f.safety and not (f.challenge or f.permit or f.classes))
    if f.kind == 4:
        return not (f.challenge or f.permit or f.power or f.safety or f.classes)
    return False


def encode(key, f):
    if type(key) is not bytes or len(key) != 32 or not valid(f):
        raise ValueError('invalid permission frame or key')
    header = HEADER.pack(MAGIC, f.kind, f.classes, *f.binding, f.transport,
                         f.challenge, f.permit, f.power, f.safety)
    return header + hmac.digest(key, header, 'sha256')


def decode(key, packet):
    if type(key) is not bytes or len(key) != 32 or type(packet) is not bytes or len(packet) != 112:
        return None
    header, tag = packet[:80], packet[80:]
    if not hmac.compare_digest(hmac.digest(key, header, 'sha256'), tag):
        return None
    magic, kind, classes, guard, session, receiver, seq, challenge, permit, power, safety = HEADER.unpack(header)
    if magic != MAGIC or any(header[10:16]):
        return None
    f = Frame(kind, (guard, session, receiver), seq, challenge, permit, power, safety, classes)
    return f if valid(f) else None


class Receiver:
    """One ordered stream, fixed peer binding and direction; never resync."""
    def __init__(self, key, binding, *, guard_side=False):
        if type(key) is not bytes or len(key) != 32 or type(guard_side) is not bool or not valid(Frame(4,binding,1,0,0,0,0,0)):
            raise ValueError('invalid channel configuration')
        self._key, self._binding, self._guard_side = key, binding, guard_side
        self._last, self._fenced = 0, False

    @property
    def fenced(self):
        return self._fenced

    def receive(self, packet):
        if self._fenced:
            return None
        f = decode(self._key, packet)
        if f is None or f.binding != self._binding or f.transport != self._last + 1 or (f.kind == 1) != self._guard_side:
            self._fenced = True
            return None
        self._last = f.transport
        if f.kind == 4:
            self._fenced = True
        return f
