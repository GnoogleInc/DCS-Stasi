"""Offline, read-only DCS campaign planning laboratory. Standard library only."""
from dataclasses import dataclass
from collections import Counter

TTL = 1800
LIMIT = 4096
ACTIVE = frozenset(('f', 'p', 'q', 'r', 't'))

@dataclass(frozen=True)
class Site:
    key: str
    kind: str
    opening: str
    owner: str
    report_age: int | None
    loss_age: int | None

@dataclass(frozen=True)
class Aircraft:
    key: str
    base: str
    role: str
    model: str
    state: str

@dataclass(frozen=True)
class AIWorldState:
    seconds: int
    cash: int
    reserve: int
    sites: tuple
    aircraft: tuple
    stock: tuple
    history: tuple

    @property
    def spendable(self):
        return max(0, self.cash - self.reserve)


def integer(value):
    if type(value) is not int or value < 0:
        raise ValueError('expected nonnegative integer')
    return value


def build(seconds, catalogue, owned, enemy, reserve):
    """Project validated Red ledger and own-site IDs, never full map ownership.

    Catalogue contains only static scenario definitions. Intel is positive
    historical evidence, not a claim of present ownership or clear airspace.
    Native readiness is deliberately unavailable at this stage.
    """
    seconds, reserve = integer(seconds), integer(reserve)
    if len(catalogue) > LIMIT or len(enemy.get('airframes', ())) > LIMIT:
        raise ValueError('snapshot exceeds lab limits')
    owned = frozenset(owned)
    defs = {str(s['id']): s for s in catalogue}
    if len(defs) != len(catalogue) or not owned <= defs.keys():
        raise ValueError('invalid site identity')
    reports = enemy.get('intel', {})
    losses = enemy.get('observations', {})
    if not reports.keys() <= defs.keys() or not losses.keys() <= defs.keys():
        raise ValueError('unknown evidence site')
    def age(rows, key):
        if key not in rows:
            return None
        value = seconds - integer(rows[key]['seconds'])
        if value < 0:
            raise ValueError('future evidence')
        return value
    sites = tuple(Site(k, s['kind'], s['owner'], 'red' if k in owned else 'unknown',
                       age(reports, k), age(losses, k)) for k, s in sorted(defs.items()))
    ops = enemy.get('operations', {})
    aircraft = []
    seen = set()
    for a in enemy.get('airframes', ()):
        k, base = str(integer(a['at'])), str(a['base'])
        if k in seen or base not in defs or int(k) > seconds:
            raise ValueError('invalid aircraft identity')
        seen.add(k)
        op = ops.get(k, 'a')
        if op not in ACTIVE | {'a', 'h', 'l'}:
            raise ValueError('invalid aircraft state')
        state = ('lost' if op == 'l' else 'held' if op == 'h' else
                 'inaccessible' if base not in owned else
                 'committed' if op in ACTIVE else 'reserve-unverified')
        aircraft.append(Aircraft(k, base, a['role'], a['model'], state))
    if not ops.keys() <= seen:
        raise ValueError('unknown operation aircraft')
    stock = []
    for base, basket in sorted(enemy.get('ammo', {}).get('bases', {}).items()):
        if base not in defs:
            raise ValueError('unknown stock base')
        for sku, row in sorted(basket.items()):
            n = integer(row['bought']) - integer(row['issued'])
            if n < 0:
                raise ValueError('negative stock')
            stock.append((base, sku, n, base in owned))
            if len(stock) > LIMIT:
                raise ValueError('stock exceeds lab limits')
    history = tuple((s.key, s.loss_age) for s in sites if s.loss_age is not None)
    return AIWorldState(seconds, integer(enemy['cash']), reserve, sites,
                        tuple(sorted(aircraft, key=lambda a: a.key)), tuple(stock), history)


def evaluate(world):
    """Rank administrative game objectives, not dispatch or combat actions."""
    counts = Counter(a.state for a in world.aircraft)
    stale = sum(s.report_age is not None and s.report_age >= TTL for s in world.sites)
    unknown = sum(s.report_age is None for s in world.sites)
    rows = []
    def add(key, score, reasons, requirements=()):
        rows.append(dict(id=key, score=min(100, score), reasons=list(reasons),
                         prerequisites=list(requirements), status='review', executable=False))
    if world.cash <= world.reserve:
        add('budget-review', 100, ('Treasury at or below reserve floor',))
    else:
        add('budget-review', 20, ('Uncommitted cash available; no purchases authorised',))
    if counts['held'] or counts['inaccessible']:
        add('inventory-reconciliation', 90, ('Held or inaccessible ledger records',))
    if counts['reserve-unverified'] or counts['committed']:
        add('readiness-review', 70, ('Ledger status is not native readiness',), ('verified telemetry',))
    if stale or unknown:
        add('knowledge-review', 50, (f'{unknown} sites without reports; {stale} stale reports',))
    add('operations-review', 40, ('Live assignments are not imported into this lab',), ('verified operations feed',))
    rows.sort(key=lambda r: (-r['score'], r['id']))
    return dict(seconds=world.seconds, spendable=world.spendable,
                aircraft=dict(sorted(counts.items())), objectives=rows,
                mode='offline-preview', dispatchEnabled=False)
