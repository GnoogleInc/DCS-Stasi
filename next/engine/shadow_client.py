"""Bounded read-only client for a locally built, trusted StasiWorker executable.

No DCS bridge, live dispatch, ledger writes or network listener. The caller
owns the immutable input revision and must discard results if it changes.
"""
from dataclasses import dataclass
from pathlib import Path
import subprocess

MAX_BATCH = 256
MAX_U64 = (1 << 64) - 1
ARG_COUNTS = {'PING': 0, 'INCOME': 4, 'POLICY': 4, 'PRICE': 2}

class ShadowError(RuntimeError):
    pass

@dataclass(frozen=True)
class Request:
    operation: str
    revision: int
    arguments: tuple[int, ...] = ()

@dataclass(frozen=True)
class Reply:
    operation: str
    revision: int
    values: tuple[int, int]

def _unsigned(value):
    return type(value) is int and 0 <= value <= MAX_U64

def _encode(requests):
    if type(requests) not in (tuple, list) or not 1 <= len(requests) <= MAX_BATCH:
        raise ValueError('invalid shadow batch size')
    frames = []
    for sequence, request in enumerate(requests, 1):
        if (type(request) is not Request or type(request.operation) is not str or
                request.operation not in ARG_COUNTS or not _unsigned(request.revision) or
                not request.revision or type(request.arguments) is not tuple or
                len(request.arguments) != ARG_COUNTS[request.operation] or
                not all(_unsigned(a) for a in request.arguments)):
            raise ValueError('invalid shadow request')
        fields = ('STASI1', request.operation, sequence, request.revision, *request.arguments)
        frames.append(' '.join(map(str, fields)).encode('ascii') + b'\n')
    return b''.join(frames)

def _parse(data, requests):
    if len(data) > MAX_BATCH * 128 or not data.endswith(b'\n'):
        raise ShadowError('invalid shadow output size or framing')
    lines = data.replace(b'\r\n', b'\n').split(b'\n')[:-1]
    if len(lines) != len(requests):
        raise ShadowError('incomplete or extra shadow responses')
    results = []
    for sequence, (line, request) in enumerate(zip(lines, requests), 1):
        fields = line.split(b' ')
        prefix = [b'STASI1', b'OK', request.operation.encode('ascii'),
                  str(sequence).encode('ascii'), str(request.revision).encode('ascii')]
        if len(fields) != 7 or fields[:5] != prefix:
            raise ShadowError('shadow response does not match request')
        values = []
        for field in fields[5:]:
            if not 1 <= len(field) <= 20 or not field.isdigit() or (len(field)>1 and field.startswith(b'0')):
                raise ShadowError('invalid shadow integer')
            value = int(field)
            if not _unsigned(value):
                raise ShadowError('shadow integer overflow')
            values.append(value)
        results.append(Reply(request.operation, request.revision, tuple(values)))
    return tuple(results)

def run_shadow(executable, requests, *, timeout=5):
    """Start a fresh trusted child for one batch. Never apply returned values."""
    payload = _encode(requests)
    requests = tuple(requests)
    path = Path(executable)
    if not path.is_absolute() or not path.is_file():
        raise ValueError('absolute trusted worker executable required')
    if type(timeout) not in (int, float) or not 0 < timeout <= 10:
        raise ValueError('invalid shadow timeout')
    try:
        child = subprocess.run([str(path), '--shadow-stdio'], input=payload,
                               capture_output=True, timeout=timeout, shell=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ShadowError('shadow worker unavailable') from exc
    if child.returncode != 0 or child.stderr:
        raise ShadowError('shadow worker rejected batch')
    return _parse(child.stdout, requests)
