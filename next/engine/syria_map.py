"""Read-only Syria geometry from the existing campaign catalogue.

Frontier edges are map abstractions, not roads, air routes or native observations.
"""
from dataclasses import dataclass
from math import hypot, isfinite
from types import MappingProxyType

KINDS = frozenset(('airbase','outpost','sam','oil','factory'))
OWNERS = frozenset(('blue','red','neutral'))


@dataclass(frozen=True)
class Site:
    id: int
    name: str
    kind: str
    opening: str
    x: float
    z: float
    radius: float
    vertices: tuple
    airbase: str | None


class SyriaMap:
    def __init__(self, sites, edges):
        by_id = {}
        names = set()
        airbases = {}
        for raw in sites:
            site = Site(raw['id'],raw['name'],raw['kind'],raw['owner'],raw['x'],raw['z'],raw['radius'],
                        tuple(tuple(v) for v in raw['vertices']),raw['airbase'])
            if (type(site.id) is not int or site.id in by_id or not site.name or site.name in names or
                    site.kind not in KINDS or site.opening not in OWNERS or
                    not all(type(v) in (int,float) and isfinite(v) for v in (site.x,site.z,site.radius)) or
                    site.radius<=0 or raw['shape'] not in (0,2) or len(site.vertices)!=(4 if raw['shape']==2 else 0) or
                    any(len(p)!=2 or not all(type(v) in (int,float) and isfinite(v) for v in p) for p in site.vertices)):
                raise ValueError('invalid site geometry or identity')
            if site.kind=='airbase':
                if not site.airbase or site.airbase in airbases:
                    raise ValueError('invalid airbase identity')
                airbases[site.airbase]=site.id
            elif site.airbase is not None:
                raise ValueError('unexpected airbase mapping')
            by_id[site.id]=site
            names.add(site.name)
        self.sites=MappingProxyType(by_id)
        self.airbases=MappingProxyType(airbases)
        neighbours={i:set() for i in by_id}
        segments=[]
        for edge in edges:
            if len(edge)!=6 or any(type(v) is not int for v in edge):
                raise ValueError('invalid frontier edge')
            a,b,x,z,y,w=edge
            if a not in by_id or b not in by_id or a==b or b in neighbours[a] or (x,z)==(y,w):
                raise ValueError('invalid frontier endpoints')
            neighbours[a].add(b);neighbours[b].add(a)
            segments.append(tuple(edge))
        self.edges=tuple(segments)
        self.neighbours=MappingProxyType({i:tuple(sorted(n)) for i,n in neighbours.items()})

    def ownership(self, state):
        """Current legacy policy permits original owner or Blue capture only."""
        if type(state) is not dict or set(state)!={str(i) for i in self.sites}:
            raise ValueError('incomplete ownership cut')
        if any(state[str(i)] not in (s.opening,'blue') for i,s in self.sites.items()):
            raise ValueError('invalid legacy ownership')
        return MappingProxyType({i:state[str(i)] for i in self.sites})

    def frontier(self, state):
        owners=self.ownership(state)
        return tuple(('neutral' if 'neutral' in (owners[e[0]],owners[e[1]]) else 'front',e)
                     for e in self.edges if owners[e[0]]!=owners[e[1]])

    def nearest(self, x, z, *, kind=None):
        if not all(type(v) in (int,float) and isfinite(v) for v in (x,z)) or (kind is not None and kind not in KINDS):
            raise ValueError('invalid nearest-site query')
        return min((s for s in self.sites.values() if kind is None or s.kind==kind),
                   key=lambda s:(hypot(s.x-x,s.z-z),s.id),default=None)


def load_syria():
    """Use the already validated legacy sources; caller supplies rebuild import path."""
    import territory06
    import frontline21
    result=SyriaMap(territory06.SITES,frontline21.EDGES)
    if len(result.sites)!=201 or len(result.airbases)!=44 or len(result.edges)!=566 or result.airbases.get('Rayak')!=131:
        raise ValueError('unexpected Syria catalogue version')
    return result
