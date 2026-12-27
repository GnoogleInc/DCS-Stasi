"""Static campaign boundary geometry shared by native map and Commander.

Each segment is a clipped nearest-site (Voronoi) bisector. Only ownership
changes at runtime. Lines are a map abstraction, not actual unit positions.
"""
import hashlib
import json
import release
from pathlib import Path
import territory06

ROOT=Path(__file__).resolve().parent
SOURCE=ROOT/'lua'/'frontline.lua'
GEOMETRY=ROOT/('caucasus_edges.json' if release.CAUCASUS else 'front_edges21.json')
EDGES=json.loads(GEOMETRY.read_text(encoding='ascii'))['edges']
IDS={s['id'] for s in territory06.SITES}
if len(EDGES)>3*len(IDS) or any(len(e)!=6 or e[0] not in IDS or e[1] not in IDS
        or e[0]==e[1] or any(type(v) is not int for v in e) for e in EDGES):
    raise ValueError('Invalid campaign frontier geometry')


def catalogue():
    return dict(territory06.CATALOGUE,frontEdges=EDGES)


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+GEOMETRY.read_bytes()).hexdigest()


def patch_runtime(raw):
    wire='{'+','.join('{'+','.join(map(str,e))+'}' for e in EDGES)+'}'
    source=SOURCE.read_bytes().replace(b'__FRONT_EDGES__',wire.encode('ascii'))
    for old,new in (
        (b'function StasiDebug.restore(packet)',source+b'\nfunction StasiDebug.restore(packet)'),
        (b'        checkpoint(now)',b'        territoryMap.frontPoll(now)\n        checkpoint(now)'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Frontier runtime anchor changed')
        raw=raw.replace(old,new)
    return raw
