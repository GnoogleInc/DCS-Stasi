"""Session-scoped parking diagnostics; neither allocation nor native proof."""
from dataclasses import dataclass
from math import isfinite
import re
from parking_review import ParkingView, SESSION, parse_parking

ROW = re.compile(r'[aohlr]:[A-Za-z0-9_ /.-]{1,80}')
SERIAL = re.compile(r'[1-9][0-9]{0,2}')


@dataclass(frozen=True)
class Association:
    serial: int
    model: str
    state: str
    stand: int


def saved_associations(data):
    """Project an already validated legacy checkpoint, not a live reservation."""
    rows = data['fleet'].split('|')
    stands = data['world']['stands']
    if not 1 <= len(rows) <= 250 or not all(ROW.fullmatch(r) for r in rows) or type(stands) is not dict:
        raise ValueError('invalid legacy fleet or stand records')
    result = []
    used = set()
    for key, stand in stands.items():
        if (type(key) is not str or not SERIAL.fullmatch(key) or int(key)>len(rows) or
                type(stand) is not int or not 0<=stand<=65535 or stand in used):
            raise ValueError('invalid saved stand identity')
        state, model = rows[int(key)-1].split(':',1)
        if state not in ('a','o'):
            raise ValueError('stand assigned to inactive airframe')
        used.add(stand)
        result.append(Association(int(key),model,state,stand))
    return tuple(sorted(result,key=lambda r:r.serial))


class ParkingCache:
    """Single-session, explicitly clocked cache. Replays never extend freshness."""
    def __init__(self, session, sites=(131,), *, ttl=20):
        if (type(session) is not str or not SESSION.fullmatch(session) or type(sites) is not tuple or
                not 1<=len(sites)<=44 or not all(type(s) is int and 1<=s<=1000000 for s in sites) or
                len(set(sites))!=len(sites) or type(ttl) is not int or not 1<=ttl<=20):
            raise ValueError('invalid parking cache configuration')
        self.session, self.sites, self.ttl = session, frozenset(sites), ttl
        self._time = None
        self._entries = {}
        self._high = {}
        self._failed = False

    def _clock(self, now):
        if (type(now) not in (int,float) or not isfinite(now) or now<0 or
                (self._time is not None and now<self._time)):
            self._failed = True
            self._entries.clear()
            raise ValueError('parking clock invalid; replace cache')
        self._time = now
        return not self._failed

    def ingest(self, lines, site, elapsed, now, *, release='06a30'):
        if site not in self.sites:
            raise ValueError('site not configured')
        if not self._clock(now):
            return None
        # Any missing, invalid or older report clears the currently usable view.
        try:
            view = parse_parking(lines,self.session,site,elapsed,release=release)
        except ValueError:
            self._entries.pop(site,None)
            raise
        if view is None:
            self._entries.pop(site,None)
            return None
        high = self._high.get(site)
        if high is not None and view.sequence<=high.sequence:
            if view!=high:
                self._entries.pop(site,None)
            return self.current(site,now,elapsed)
        if high is not None and view.seconds<high.seconds:
            self._entries.pop(site,None)
            return None
        self._high[site]=view
        self._entries[site]=(now,view)
        return view

    def current(self, site, now, elapsed):
        if site not in self.sites:
            raise ValueError('site not configured')
        if not self._clock(now):
            return None
        entry=self._entries.get(site)
        if entry is None:
            return None
        seen,view=entry
        if (now-seen>=self.ttl or type(elapsed) not in (int,float) or not isfinite(elapsed) or
                not -5<=elapsed-view.seconds<=20):
            self._entries.pop(site,None)
            return None
        return view


def review_associations(associations, view):
    if type(view) is not ParkingView or view.site!=131:
        raise ValueError('Rayak observation required for legacy stand IDs')
    indexed={s.id:s for s in view.stands}
    return tuple((a, 'not_observed' if a.stand not in indexed else
                  'reported_free' if indexed[a.stand].reported_free else 'reported_unavailable')
                 for a in associations)


@dataclass(frozen=True)
class ReservationView:
    session: str
    sequence: int
    seconds: int
    nominal_candidates: int
    large: int | None
    plane: int | None


def reservation_view(lines, session, elapsed):
    """Last reported ramp reserve result; separate from parking census time."""
    if (type(session) is not str or not SESSION.fullmatch(session) or
            type(elapsed) not in (int,float) or not isfinite(elapsed) or not 0<=elapsed<1e9 or
            type(lines) not in (tuple,list) or len(lines)>4096 or
            any(type(line) is not bytes or len(line)>4096 for line in lines)):
        raise ValueError('invalid reservation source')
    prefix=f'[STASI-06a30] parkingreserve1 {session} '.encode()
    reports=[line.split(prefix,1)[1].rstrip(b'\r\n') for line in lines if prefix in line]
    if not reports:
        return None
    prior=0
    latest=None
    for raw in reports:
        header=re.fullmatch(rb'([0-9]{1,10}) 131 ([0-9]{1,9}) (.*)',raw)
        if not header:
            return None
        seq,seconds=map(int,header.groups()[:2])
        if not prior<seq<=1000000000 or (latest is not None and seconds<latest[0]):
            return None
        prior=seq;latest=(seconds,header[3])
    seconds,body=latest
    m=re.fullmatch(rb'([0-9]{1,3}) (-|[0-9]{1,7}) (-|[0-9]{1,7})',body)
    if not m or not -5<=elapsed-seconds<=20:
        return None
    n=int(m[1]);large,plane=(None if v==b'-' else int(v) for v in m.groups()[1:])
    ids=[i for i in (large,plane) if i is not None]
    if n>512 or len(ids)>n or len(set(ids))!=len(ids) or any(i>1000000 for i in ids):
        return None
    return ReservationView(session,prior,seconds,n,large,plane)
