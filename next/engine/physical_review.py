"""Read-only game-state projections; never grant spawn, repair or purchase rights."""
from dataclasses import dataclass
from math import isfinite
import re

ID = re.compile(r'[0-9a-f]{32}')
MODEL = re.compile(r'[A-Za-z0-9_ /.-]{1,80}')


def count(n, limit=10000):
    return type(n) is int and 0 <= n <= limit


def stock(raw):
    if type(raw) is not dict or len(raw)>512 or any(type(k) is not str or not MODEL.fullmatch(k) or not count(v) for k,v in raw.items()):
        raise ValueError('invalid fleet counts')
    return tuple(sorted(raw.items()))


@dataclass(frozen=True)
class FleetView:
    elapsed: float
    stock: tuple
    available: int
    occupied: int
    parked: int
    held: int
    lost: int

    @property
    def available_not_displayed(self):
        return self.available-self.parked


def fleet_view(snapshot, release):
    """Heartbeat is an observation, not a session-bound allocation or capacity."""
    if (snapshot.get('release')!=release or snapshot.get('status')!='recent' or
            snapshot.get('native') is not True or snapshot.get('hq')!='Rayak'):
        return None
    elapsed=snapshot.get('elapsed')
    if type(elapsed) not in (int,float) or not isfinite(elapsed) or not 0<=elapsed<1e9:
        raise ValueError('invalid observation time')
    items=stock(snapshot.get('stock'))
    counts=tuple(snapshot.get(k) for k in ('available','occupied','parked','held','lost'))
    if not all(count(n,5120000) for n in counts) or counts[0]!=sum(n for _,n in items) or counts[2]>counts[0]:
        raise ValueError('inconsistent fleet observation')
    return FleetView(elapsed,items,*counts)


@dataclass(frozen=True)
class NativeObject:
    side: int
    category: str
    group: str
    name: str
    model: str
    x: int
    z: int
    health: int
    record_id: int
    refund: int
    repair: int


@dataclass(frozen=True)
class Census:
    session: str
    seconds: int
    limited: bool
    fog: bool
    objects: tuple

    def ground_matches(self, records):
        """Join only explicit Blue persistent ground IDs, never by proximity."""
        index={}
        for unit in self.objects:
            if unit.side==2 and unit.category=='ground' and unit.record_id:
                index.setdefault(unit.record_id,[]).append(unit)
        result=[]
        seen=set()
        for r in records:
            ident=r['id']
            if not count(ident,300) or not ident or ident in seen or type(r['alive']) is not bool:
                raise ValueError('invalid saved ground identity')
            seen.add(ident)
            matches=index.get(ident,[])
            if len(matches)>1: state='ambiguous'
            elif not r['alive']: state='conflict' if matches else 'saved_inactive'
            else: state='observed' if matches else 'not_observed'
            result.append((ident,state,matches[0] if len(matches)==1 else None))
        return tuple(result)


def census_view(lines, session, elapsed, *, fog=True, parser=None):
    """Reuse legacy multipart checksum/freshness parser; no native calls."""
    if (type(session) is not str or not ID.fullmatch(session) or type(fog) is not bool or
            type(elapsed) not in (int,float) or not isfinite(elapsed) or not 0<=elapsed<1e9 or
            type(lines) not in (tuple,list) or len(lines)>4096 or
            any(type(line) is not bytes or len(line)>4096 for line in lines)):
        raise ValueError('invalid census source')
    if parser is None:
        from unitmap07 import latest as parser
    raw=parser(lines,session,elapsed,fog)
    if raw is None:
        return None
    if (type(raw['seconds']) is not int or not -5<=elapsed-raw['seconds']<=20 or
            type(raw['limited']) is not bool or type(raw['units']) is not list or len(raw['units'])>2000):
        raise ValueError('invalid census frame')
    objects=[]
    seen=set()
    for row in raw['units']:
        unit=NativeObject(*(row[k] for k in ('side','category','group','name','type','x','z','health','id','refund','repair')))
        key=(unit.side,unit.category,unit.name)
        if (type(unit.side) is not int or unit.side not in (0,1,2) or unit.category not in ('ground','plane','helicopter','ship') or
                any(type(s) is not str or not 1<=len(s)<=160 for s in (unit.group,unit.name,unit.model)) or
                any(type(n) is not int or abs(n)>1000000 for n in (unit.x,unit.z)) or
                not count(unit.health) or not unit.health or not count(unit.record_id,300) or
                not count(unit.refund,100000) or not count(unit.repair,100000) or
                (unit.record_id and unit.side!=2) or (not unit.record_id and (unit.refund or unit.repair)) or key in seen):
            raise ValueError('invalid native object')
        seen.add(key)
        if not fog or unit.side!=1:
            objects.append(unit)
    return Census(session,raw['seconds'],raw['limited'],fog,tuple(objects))


@dataclass(frozen=True)
class SavedInventory:
    session: str
    seconds: int
    available: tuple
    hq_ammo: tuple
    secondary_ammo: tuple
    ground: tuple


def ammo(raw):
    if (type(raw) is not dict or len(raw)>4096 or any(type(k) is not str or not 1<=len(k)<=128 or not count(v,1000000) for k,v in raw.items())):
        raise ValueError('invalid saved ammunition projection')
    return tuple(sorted(raw.items()))


def saved_inventory(bridge, session):
    """Capture the host's validated display projection, not live availability."""
    if type(session) is not str or not ID.fullmatch(session):
        raise ValueError('invalid session')
    with bridge.lock:
        campaign=getattr(bridge,'campaign',None)
        view=getattr(campaign,'inventory_view',None)
        eco=getattr(bridge,'economy_view',None)
        territory=getattr(bridge,'territory_view',None)
        if (getattr(bridge,'session',None)!=session or getattr(campaign,'session',None)!=session or
                type(view) is not dict or type(eco) is not tuple or len(eco)!=4 or eco[0]!=session or
                type(territory) is not tuple or len(territory)!=2 or territory[0]!=session or
                view.get('seconds')!=eco[3] or view.get('territory')!=territory[1]):
            return None
        seconds=view['seconds']
        if not count(seconds,999999999):
            raise ValueError('invalid checkpoint seconds')
        secondary=view['airbaseAmmo']
        if type(secondary) is not dict or len(secondary)>43 or any(type(k) is not str or territory[1].get(k)!='blue' for k in secondary):
            raise ValueError('invalid secondary inventory projection')
        records=view['ground']
        if type(records) is not list or len(records)>300:
            raise ValueError('invalid ground projection')
        ground=[]
        for i,r in enumerate(records,1):
            if type(r['id']) is not int or r['id']!=i or type(r['alive']) is not bool or not count(r['health']) or r['alive']!=(r['health']>0):
                raise ValueError('invalid ground record')
            ground.append((i,r['alive'],r['health']))
        return SavedInventory(session,seconds,stock(view['fleet']),ammo(view['ammo']),
                              tuple(sorted((k,ammo(v)) for k,v in secondary.items())),tuple(ground))
