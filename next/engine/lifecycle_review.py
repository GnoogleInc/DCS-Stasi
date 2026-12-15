"""Read-only differences between validated checkpoints in one campaign.
No native mutation, delivery credit, refund or inferred casualty.
"""
from dataclasses import dataclass
from parking_state import saved_associations, ROW


@dataclass(frozen=True)
class Aircraft:
    serial: int
    model: str
    state: str
    saved_stand: int | None


@dataclass(frozen=True)
class Ground:
    id: int
    recipe: str
    site: str
    alive: bool
    health: int


@dataclass(frozen=True)
class Cut:
    campaign: str
    seconds: int
    aircraft: tuple[Aircraft, ...]
    ground: tuple[Ground, ...]


def project(data, campaign):
    """Caller must have passed existing campaign04.unpack/validate first."""
    if type(campaign) is not str or not campaign or len(campaign)>128:
        raise ValueError('invalid campaign identity')
    if data.get('version')!=5 or data.get('theatre')!='Syria' or type(data.get('seconds')) is not int or not 0<=data['seconds']<10**9:
        raise ValueError('invalid checkpoint header')
    associations={a.serial:a.stand for a in saved_associations(data)}
    aircraft=[]
    for serial,row in enumerate(data['fleet'].split('|'),1):
        state,model=row.split(':',1)
        aircraft.append(Aircraft(serial,model,state,associations.get(serial)))
    ground=[]
    records=data.get('ground',[])
    if type(records) is not list or len(records)>300:
        raise ValueError('invalid ground ledger')
    for i,r in enumerate(records,1):
        if (type(r['id']) is not int or r['id']!=i or type(r['alive']) is not bool or
                type(r['health']) is not int or not 0<=r['health']<=10000 or r['alive']!=(r['health']>0) or
                any(type(r[k]) is not str or not 1<=len(r[k])<=128 for k in ('recipe','site'))):
            raise ValueError('invalid ground record')
        ground.append(Ground(i,r['recipe'],r['site'],r['alive'],r['health']))
    return Cut(campaign,data['seconds'],tuple(aircraft),tuple(ground))


@dataclass(frozen=True)
class Change:
    category: str
    identity: int
    kind: str
    before: object
    after: object


def compare(old, new):
    """Report recorded changes, not events inferred between checkpoints."""
    if type(old) is not Cut or type(new) is not Cut or old.campaign!=new.campaign or new.seconds<old.seconds:
        raise ValueError('incomparable checkpoints')
    changes=[]
    for category,before,after in (('aircraft',old.aircraft,new.aircraft),('ground',old.ground,new.ground)):
        if len(after)<len(before):
            raise ValueError('persistent ledger shortened')
        for a,b in zip(before,after):
            if category=='aircraft':
                if (a.serial,a.model)!=(b.serial,b.model):
                    raise ValueError('aircraft identity changed')
                # A held display fault can be saved as available; do not infer repair.
                if a.state in ('l','r') and a.state!=b.state:
                    raise ValueError('terminal aircraft record changed')
                ident=a.serial
            else:
                if (a.id,a.recipe,a.site)!=(b.id,b.recipe,b.site) or (not a.alive and b.alive):
                    raise ValueError('ground identity or terminal condition changed')
                ident=a.id
            if a!=b:
                changes.append(Change(category,ident,'record_changed',a,b))
        for b in after[len(before):]:
            changes.append(Change(category,b.serial if category=='aircraft' else b.id,'record_added',None,b))
    return tuple(changes)
