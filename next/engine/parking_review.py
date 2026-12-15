"""Read-only native stand observations; never authorise parking or spawning."""
from dataclasses import dataclass
import re
import zlib

SESSION = re.compile(r'[a-f0-9]{32}')
RELEASE = re.compile(r'[A-Za-z0-9.]{1,24}')
END = re.compile(rb'end ([0-9]{1,2}) ([a-f0-9]{8})')
PART = re.compile(rb'([0-9]{1,2}) ([0-9:|\-]{1,600})!')

@dataclass(frozen=True)
class Stand:
    id: int
    kind: int
    x: int
    y: int
    z: int
    reported_free: bool

@dataclass(frozen=True)
class ParkingView:
    session: str
    site: int
    sequence: int
    seconds: int
    stands: tuple[Stand, ...]

    def candidates(self, mode):
        """Existing Parking.fits compatibility only; universal stands overlap."""
        types = {'plane': (72,104), 'helicopter': (40,104), 'large': (104,)}
        if mode not in types:
            raise ValueError('invalid parking mode')
        return tuple(s for s in self.stands if s.reported_free and s.kind in types[mode])


def parse_parking(lines, session, site, elapsed, *, release='06a30'):
    if (type(session) is not str or not SESSION.fullmatch(session) or
            type(release) is not str or not RELEASE.fullmatch(release) or
            type(site) is not int or not 1<=site<=1000000 or
            type(elapsed) not in (int,float) or not 0<=elapsed<1e9 or
            type(lines) not in (tuple,list) or len(lines)>4096 or
            any(type(line) is not bytes or len(line)>4096 for line in lines)):
        raise ValueError('invalid parking observation source')
    prefix = f'[STASI-{release}] parking1 {session} '.encode()
    frames = []
    for line in lines:
        if prefix not in line:
            continue
        body = line.split(prefix,1)[1].rstrip(b'\r\n')
        fields = body.split(b' ',3)
        if len(fields)!=4 or not all(re.fullmatch(rb'[0-9]{1,10}',v) for v in fields[:3]):
            return None
        seq, sid, seconds = map(int,fields[:3])
        if sid==site:
            if not 1<=seq<=1000000000 or not 0<=seconds<1e9:
                return None
            frames.append((seq,seconds,fields[3]))
    if not frames:
        return None
    # A later incomplete or inconsistent frame cannot be hidden by an older one.
    seq, seconds, tail = frames[-1]
    if not -5<=elapsed-seconds<=20 or any(f[0]>seq for f in frames):
        return None
    end = END.fullmatch(tail)
    if not end:
        return None
    n = int(end[1])
    if n>48:
        return None
    selected = [f for f in frames if f[0]==seq]
    if len(selected)!=n+1 or any(f[1]!=seconds for f in selected):
        return None
    chunks=[]
    for i,(_,_,part) in enumerate(selected[:-1],1):
        m=PART.fullmatch(part)
        if not m or int(m[1])!=i:
            return None
        chunks.append(m[2])
    raw=b''.join(chunks)
    if f'{zlib.adler32(raw):08x}'.encode()!=end[2]:
        return None
    stands=[]
    for row in raw.split(b'|') if raw else ():
        if len(stands)>=512 or not re.fullmatch(rb'[0-9]{1,7}:(40|72|104):(-?[0-9]{1,7}:){3}[01]',row):
            return None
        ident,kind,x,y,z,free=map(int,row.split(b':'))
        if ident>1000000 or (stands and ident<=stands[-1].id) or any(abs(v)>1000000 for v in (x,y,z)):
            return None
        stands.append(Stand(ident,kind,x,y,z,bool(free)))
    return ParkingView(session,site,seq,seconds,tuple(stands))
