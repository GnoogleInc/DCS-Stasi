"""Nonpersistent neutral ambient fixed-wing traffic."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'civilian_traffic.lua'


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()).hexdigest()


def patch_runtime(raw):
    for old,new in (
        (b'function StasiDebug.restore(packet)',SOURCE.read_bytes()+b'\nfunction StasiDebug.restore(packet)'),
        (b'        checkpoint(now)',b'        if civilianAir.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        checkpoint(now)'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Civilian traffic runtime anchor changed')
        raw=raw.replace(old,new)
    return raw
