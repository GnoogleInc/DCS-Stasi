"""Disable the historical bankruptcy terminal path in generated Lua."""
import hashlib
from pathlib import Path


def patch_runtime(raw):
    for old,new in (
        (b'if flight~="none" and defeated~="1" then',b'if flight~="none" then'),
        (b'terminal=defeated=="1"',b'terminal=false'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Sandbox economy runtime anchor changed')
        raw=raw.replace(old,new)
    start=raw.index(b'function StasiDebug.defeat(session,seconds)')
    end=raw.index(b'local requestId,lastRequest',start)
    return raw[:start]+b'function StasiDebug.defeat(session,seconds)\n    return "disabled"\nend\n'+raw[end:]


def fingerprint():
    return hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
