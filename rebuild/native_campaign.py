"""C++ campaign host bridge. Python owns all buffers and file handles."""
import ctypes as ct
from native_bundle import packaged, source_digest
import os
from pathlib import Path
import struct
import sys

import release

ROOT = Path(__file__).resolve().parents[1]
lib = None


def prepare(report, *, packaged_only=False):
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
        path = packaged(source, 'StasiCampaign.dll')
        if not path:
            if packaged_only:
                return
            version = source_digest(source)[:16]
            suffix = '.dll' if sys.platform == 'win32' else '.so'
            name = f'StasiCampaign-{version}-{ct.sizeof(ct.c_void_p)*8}{suffix}'
            path = ROOT / 'out/stasi-next' / name
            if not path.exists() and not compile_library(report, source, name):
                return
        dll = ct.CDLL(str(path))
        if dll.campaign_abi() != 3:
            raise ValueError('Campaign library version mismatch')
        buf, num, text = ct.c_void_p, ct.c_int, ct.c_char_p
        configure_host(dll)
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
        if not dll.territory_yield(9,1,2,100,result) or tuple(result)!=(1000,12):
            raise ValueError('Campaign economy self-test failed')
        lib = dll
        report('C++ campaign library enabled (Commander, terrain, units, reconnaissance, strategy, economy, operations, host, saves)')
    except (AttributeError, OSError, ValueError, ct.ArgumentError) as exc:
        report(f'Campaign library unavailable, using Python ({exc})')


def configure_host(dll):
    buf, num, text = ct.c_void_p, ct.c_int, ct.c_char_p
    dll.host_listen.argtypes = [ct.c_ssize_t,text,num,num]
    dll.host_request.argtypes = [num,text,text,num,text,text,text,num,num,num,num,text,num,text,num]
    dll.read_checkpoint.argtypes = [ct.c_ssize_t,buf,num]
    dll.airfield_layout.argtypes = [text,num,ct.c_double,ct.c_double,buf,num]
    dll.zone_points.argtypes = [text,num,num,buf,num]
    dll.write_verified.argtypes = [ct.c_ssize_t,text,num]
    dll.assembly_size.argtypes = []
    dll.put_piece.argtypes = [buf,num,text,num]
    dll.finish_save.argtypes = [buf,num,ct.c_uint32,buf,num]
    dll.save_lines.argtypes = [text,num,text,buf,num]
    dll.host_status.argtypes = [num,num,ct.c_double,buf]
    dll.theatre_heartbeat.argtypes = [text,num,text,buf,num,text]
    dll.weapon_account.argtypes = [ct.c_int64]*7+[buf]
    dll.service_account.argtypes = [ct.c_int64]*3+[num,buf,buf,buf]
    dll.capture_ledger.argtypes = [text,num,buf,text,num,buf]
    dll.restore_territory.argtypes = [buf,text,text,text,num,buf,num]
    dll.garrison_losses.argtypes = [buf,buf,num,text,num]
    dll.checkpoint_fleet.argtypes = [text,num,buf,num]
    dll.journeys.argtypes = [text,num,buf]
    dll.terrain_row.argtypes = [text,num,buf]
    if sys.platform=='win32':
        dll.dcs_processes.argtypes = [buf,num]
        dll.launch_dcs.argtypes = [ct.c_wchar_p,ct.c_wchar_p,ct.c_wchar_p,buf,buf]
        dll.launch_dcs.restype = ct.c_uint32
        dll.dcs_alive.argtypes = [buf]
        dll.release_dcs.argtypes = [buf]
        dll.release_dcs.restype = None


def processes():
    names=('dcs.exe','dcs_server.exe','dcs_updater.exe')
    rows=(ct.c_uint32*256)()
    count=lib.dcs_processes(rows,128)
    if count<0:
        return None
    return sorted((names[rows[i*2]],str(rows[i*2+1])) for i in range(count))


class DcsChild:
    """Own only the launch handle. Closing the handle never terminates DCS."""
    def __init__(self,command,directory):
        import subprocess
        self.dll=lib
        self.handle=ct.c_void_p()
        pid=ct.c_uint32()
        line=ct.create_unicode_buffer(subprocess.list2cmdline(command))
        error=self.dll.launch_dcs(command[0],line,directory,ct.byref(self.handle),ct.byref(pid))
        if error:
            raise ct.WinError(error)
        self.pid=pid.value

    def poll(self):
        # Unknown is treated as still running.
        return 0 if self.dll.dcs_alive(self.handle)==0 else None

    def close(self):
        if self.handle.value:
            self.dll.release_dcs(self.handle)
            self.handle.value=None


class HostStatus:
    labels={-1:'unknown',0:'waiting for DCS',1:'updating',2:'running',3:'stopped'}

    def __init__(self,launched):
        self.clock=(ct.c_double*2)(int(launched),-1)

    def update(self,processes,child_alive,now):
        state=(-1 if processes is None else 0 if not processes else
               2 if any(name!='dcs_updater.exe' for name,_ in processes) else 1)
        if lib:
            return self.labels[lib.host_status(state,child_alive,now,self.clock)]
        if state==2:
            self.clock[0]=1
        if not self.clock[0] or child_alive or state!=0:
            self.clock[1]=-1
        elif self.clock[1]<0:
            self.clock[1]=now
        elif now-self.clock[1]>=30:
            return 'stopped'
        return self.labels[state]


def file_handle(fd):
    if sys.platform=='win32':
        import msvcrt
        return msvcrt.get_osfhandle(fd)
    return fd


def read_checkpoint(path,limit):
    with path.open('rb',buffering=0) as f:
        length=os.fstat(f.fileno()).st_size
        if length>limit:
            raise ValueError('File too large')
        if not lib:
            data=f.read(length+1)
            if len(data)!=length:
                raise OSError('Checkpoint changed during read')
            return data
        data=bytearray(length)
        buffer=(ct.c_char*length).from_buffer(data)
        if not lib.read_checkpoint(file_handle(f.fileno()),buffer,length):
            raise OSError('Checkpoint read failed or file size changed')
        return data


def write_verified(fd,data):
    fd=file_handle(fd)
    if len(data)>0x7fffffff or not lib.write_verified(fd,data,len(data)):
        raise OSError('Checkpoint write, flush or verification failed')


def save_lines(raw):
    if lib and raw:
        cap=min(8192,len(raw)//8)
        offsets=(ct.c_int*(2*cap))()
        n=lib.save_lines(raw,len(raw),release.prefix(),offsets,cap)
        if n>=0:
            for i in range(n):
                yield raw[offsets[2*i]:offsets[2*i+1]]
            return
    for line in raw.split(b'\n'):
        if release.prefix() in line:
            yield line


class Checkpoint:
    """One assembly per active campaign. Discard abandoned sequences."""
    def __init__(self):
        self.seq=None
        self.data=None
        self.dll=lib

    def add(self,seq,index,text):
        if not 1<=index<=1497 or len(text)>700 or not text.isascii():
            raise ValueError('Bad checkpoint chunk')
        if self.seq is not None and seq<self.seq:
            return
        if seq!=self.seq:
            self.data=ct.create_string_buffer(self.dll.assembly_size()) if self.dll else {}
            self.seq=seq
        if self.dll:
            if not self.dll.put_piece(self.data,index,text.encode('ascii'),len(text)):
                raise ValueError('Bad checkpoint chunk')
        else:
            self.data[index]=text

    def finish(self,seq,count,digest):
        import zlib
        if not 1<=count<=1497:
            raise ValueError('Bad checkpoint size')
        if self.seq is not None and seq<self.seq:
            return None
        pending,data=self.seq,self.data
        self.seq=self.data=None
        error='Incomplete mission checkpoint'
        if seq!=pending or len(digest)!=8 or any(c not in '0123456789abcdef' for c in digest):
            raise ValueError(error)
        if self.dll:
            out=ct.create_string_buffer(count*700)
            n=self.dll.finish_save(data,count,int(digest,16),out,len(out))
            if n>=0:
                return out[:n].decode('ascii')
            if n!=-2:
                raise ValueError(error)
        else:
            if len(data)!=count or any(i not in data for i in range(1,count+1)):
                raise ValueError(error)
            raw=''.join(data[i] for i in range(1,count+1))
            if zlib.adler32(raw.encode('ascii'))!=int(digest,16):
                raise ValueError(error)
            if raw.count(';') in (8,9):
                return raw
        raise ValueError('Missing '+release.CURRENT+' warehouse snapshot')


def heartbeat(raw):
    fields=(ct.c_int*(9+3*256))()
    count=lib.theatre_heartbeat(raw,len(raw),release.prefix(),fields,256,(" "+release.HQ+" | stock=").encode())
    if count<0:
        return None if count==-1 else NotImplemented
    start,pos,size,event,occupied,parked,held,lost,available=fields[:9]
    stock={}
    for i in range(9,9+3*count,3):
        j,n,value=fields[i:i+3]
        stock[raw[j:j+n].decode('ascii')]=value
    return start,dict(release=release.CURRENT,elapsed=float(raw[pos:pos+size]),
        event='heartbeat' if event else 'status',hq=release.HQ,native=True,stock=stock,
        available=available,occupied=occupied,parked=parked,held=held,lost=lost)


def checkpoint_fleet(value):
    raw = value.encode('ascii')
    records = (ct.c_int * (250 * 3))()
    count = lib.checkpoint_fleet(raw, len(raw), records, 250)
    if count < 1:
        raise ValueError('Invalid fleet')
    return {value[start:start+length]: amount
            for start, length, amount in (records[i:i+3] for i in range(0, count*3, 3))}


def journeys(raw):
    fields=(ct.c_int*20)()
    count=lib.journeys(raw,len(raw),fields)
    phases=('pending','moving','missing','landing','deployed')
    return [dict(site=k,mode='ground' if mode else 'air',phase=phases[phase],x=x,z=z)
            for k,mode,phase,x,z in struct.iter_unpack('=5i',memoryview(fields)[:count*5])]


def zone_points(raw,width):
    capacity=256 if width==3 else 16
    fields=(ct.c_int*(capacity*width))()
    count=lib.zone_points(raw,len(raw),width,fields,capacity)
    if count<0:
        raise ValueError('Invalid zone geometry')
    return [fields[i:i+width] for i in range(0,count*width,width)]


def layout(raw,site):
    fields=(ct.c_int*(5*300))()
    count=lib.airfield_layout(raw,len(raw),site['x'],site['z'],fields,300)
    if count==-1:
        return NotImplemented
    if count<0:
        return None
    runways,parking=[],[]
    for x,z,course,length,width in struct.iter_unpack('=5i',memoryview(fields)[:5*count]):
        if length:
            runways.append(dict(x=x,z=z,course=course/1000,length=length,width=width))
        else:
            parking.append(dict(x=x,z=z))
    return dict(runways=runways,parking=parking)


def terrain_row(raw):
    out=(ct.c_ubyte*224)()
    if not lib.terrain_row(raw,len(raw),out):
        raise ValueError('Invalid terrain row')
    return list(out)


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
