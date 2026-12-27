"""Optional stateless C++ host. All buffers belong to a single call."""
import ctypes as ct
from native_bundle import packaged, source_digest
import os
from pathlib import Path
import struct
import sys

import release

ROOT = Path(__file__).resolve().parents[1]
lib = None


def prepare(report):
    global lib
    if os.environ.get('STASI_PYTHON_ONLY') == '1':
        lib = None
        report('Campaign library disabled by STASI_PYTHON_ONLY')
        return
    if lib is not None:
        return
    from native_bundle import compile_library
    source = ROOT / 'next/engine/campaign.cpp'
    try:
        version = source_digest(source)[:16]
        suffix = '.dll' if sys.platform == 'win32' else '.so'
        name = f'StasiCampaign-{version}-{ct.sizeof(ct.c_void_p)*8}{suffix}'
        path = packaged(source, 'StasiCampaign.dll') or ROOT / 'out/stasi-next' / name
        if not path.exists() and not compile_library(report, source, name):
            return
        dll = ct.CDLL(str(path))
        if dll.campaign_abi() != 2:
            raise ValueError('Campaign library version mismatch')
        buf, num, text = ct.c_void_p, ct.c_int, ct.c_char_p
        dll.territory_yield.argtypes = [num,num,num,ct.c_int64,buf]
        dll.campaign_income.argtypes = [ct.c_int64]*4+[buf]
        dll.frontier.argtypes = [buf,num,buf,buf,buf]
        dll.frontier.restype = None
        dll.reserve_base.argtypes = [num,buf,buf,buf,num,buf]
        dll.operation_history.argtypes = [num,buf,num,buf,buf]
        dll.index_log.argtypes = [text, num, text, buf, num]
        dll.census.argtypes = [text, num, buf, num, buf]
        dll.route_points.argtypes = [text, num, buf]
        dll.forecast.argtypes = [buf, num, ct.c_int64, buf]
        dll.nearest.argtypes = [buf, num, buf, num, buf]
        dll.recon.argtypes = [buf, num, buf, buf]
        dll.relief_pixels.argtypes = [text, buf]
        dll.nearest.restype = dll.recon.restype = dll.relief_pixels.restype = None
        if pixels({}, dll) != bytes(224*897):
            raise ValueError('Campaign library self-test failed')
        result = (ct.c_int64*2)()
        if not dll.territory_yield(9,1,2,100,result) or tuple(result)!=(915,12):
            raise ValueError('Campaign economy self-test failed')
        lib = dll
        report('C++ campaign library enabled (Commander, terrain, units, reconnaissance, strategy, economy, operations)')
    except (AttributeError, OSError, ValueError, ct.ArgumentError) as exc:
        report(f'Campaign library unavailable, using Python ({exc})')


class Reports(list):
    """Preserve complete order for protocols where intervening lines count."""
    def __init__(self):
        super().__init__()
        self.groups = {}
        self.control = []
        self.positions = {b'fire':[], b'capture':[]}


def select(lines, key):
    return lines.groups.get(key, ()) if isinstance(lines, Reports) else lines


def reverse_indices(lines, key):
    if isinstance(lines, Reports):
        return reversed(lines.positions[key])
    return range(len(lines)-1,-1,-1)


def read_log(raw):
    if lib and len(raw) <= 2*1024*1024:
        capacity = min(32768, len(raw)//8)
        offsets = (ct.c_int * (4*capacity))()
        count = lib.index_log(raw, len(raw), release.prefix(), offsets, capacity)
        if count >= 0:
            lines = Reports()
            for start, end, pos, size in struct.iter_unpack('=4i', memoryview(offsets)[:count*4]):
                line = raw[start:end]
                lines.append(line)
                if pos < 0:
                    continue
                key = raw[pos:pos+size]
                if key in (b'debug', b'transport', b'ferry', b'depot', b'warehouse',
                           b'landing', b'airfield', b'arrival', b'runway'):
                    lines.control.append(line)
                if key in lines.positions:
                    lines.positions[key].append(len(lines)-1)
                lines.groups.setdefault(key, []).append(line)
            return lines
    return [line for line in raw.splitlines() if b'[STASI-' in line]


def pixels(rows, dll):
    missing = bytes([255])*224
    grid = b''.join(bytes(rows[i]) if i in rows else missing for i in range(224))
    if len(grid) != 224*224:
        raise ValueError('Invalid relief raster size')
    out = ct.create_string_buffer(224*896)
    dll.relief_pixels(grid, out)
    data = out.raw
    return b''.join(b'\0'+data[i:i+896] for i in range(0,len(data),896))


def units(raw, fog, count):
    fields = (ct.c_int * (count*11))()
    names = ct.create_string_buffer(len(raw)//2)
    if lib.census(raw, len(raw), fields, count, names) != count:
        return None
    data = names.raw
    result, seen, start = [], set(), 0
    for side, category, a,b,c,x,z,health,ident,refund,repair in struct.iter_unpack('=11i',fields):
        name = data[a:b].decode('utf8','replace')
        key = (side,category,name)
        if key in seen:
            raise ValueError('Duplicate native object')
        seen.add(key)
        if not fog or side != 1:
            result.append(dict(side=side,category=('ground','plane','helicopter','ship')[category],
                               group=data[start:a].decode('utf8','replace'),name=name,
                               type=data[b:c].decode('utf8','replace'),x=x,z=z,health=health,
                               id=ident,refund=refund,repair=repair))
        start=c
    return result


def prediction(events, now):
    rows = [e for e in events if e['kind']!='air']
    keys = {}
    data = (ct.c_int64*(3*len(rows)))(*(v for e in rows for v in
            (keys.setdefault(e['site'],len(keys)),e['first'],e['last'])))
    confidence = ct.c_int()
    i = lib.forecast(data,len(rows),now,ct.byref(confidence))
    return (rows[i]['site'],confidence.value) if i>=0 else ('',0)


class Geography:
    def __init__(self, sites):
        self.ids = sorted(sites,key=int)
        self.index = {key:i for i,key in enumerate(self.ids)}
        self.xy = (ct.c_double*(2*len(sites)))(*(sites[k][axis] for k in self.ids for axis in ('x','z')))

    def frontier(self, candidates, owned, weights):
        n = len(self.ids)
        flags = (ct.c_ubyte*n)(*((k in owned) + 2*(k in candidates) for k in self.ids))
        values = (ct.c_double*n)(*(weights(k) if k in candidates else 0 for k in self.ids))
        scores = (ct.c_double*n)()
        lib.frontier(self.xy,n,flags,values,scores)
        return {k:scores[i] for i,k in enumerate(self.ids) if scores[i]>-1e29}

    def reserve(self, pool, active, activity, role, cells, indices):
        n = len(self.ids)
        allowed = (ct.c_ubyte*n)()
        for k in pool:
            allowed[self.index[k]] = 1
        levels = (ct.c_double*n)(*(activity.get(c,0) for c in cells))
        rows = (ct.c_int*(2*len(active)))(*(v for a in active for v in
                (self.index[a['base']],bool(role) and a.get('role')==role)))
        i = lib.reserve_base(n,indices,levels,allowed,len(active),rows)
        return self.ids[i] if i>=0 else None

    def history(self, records):
        n = len(self.ids)
        data = (ct.c_int*(3*len(records)))(*(v for k,age,w in records for v in
                (self.index[k],min(age,7200),w)))
        ready, penalties = (ct.c_ubyte*n)(), (ct.c_double*n)()
        if not lib.operation_history(n,data,len(records),ready,penalties):
            raise ValueError('Invalid campaign operation history')
        return {k for i,k in enumerate(self.ids) if ready[i]},dict(zip(self.ids,penalties))

    def nearest(self, points):
        n = len(points)
        coords = (ct.c_double*(2*n))(*(r[axis] for r in points for axis in ('x','z')))
        out = (ct.c_int*n)()
        lib.nearest(self.xy,len(self.ids),coords,n,out)
        return [self.ids[i] for i in out]

    def targets(self, reports):
        n = len(self.ids)
        data = (ct.c_double*(10*n))(*(v for k in self.ids for v in reports(k)))
        scores = (ct.c_double*n)()
        lib.recon(self.xy,n,data,scores)
        ranked = sorted((i for i,s in enumerate(scores) if s>=0),key=lambda i:-scores[i])
        return [self.ids[i] for i in ranked[:13]]


def route(raw):
    fields = (ct.c_int * (129*4))()
    count = lib.route_points(raw,len(raw),fields)
    if count < 0:
        raise ValueError('Invalid map route')
    return [dict(x=x,z=z,y=y,speed=s) for x,z,y,s in
            struct.iter_unpack('=4i',memoryview(fields)[:count*4])]
