"""Read-only adapter for existing DebugBridge's committed host projections.

Never call _status(), submit(), or modify the bridge. Read paired views
under its existing lock, release the lock before worker exchange, then
compare the source cut again. Not a live lease, a ledger or a native proof.
"""
from dataclasses import dataclass
import hashlib
import json
from snapshot_review import EconomySnapshot
from durable_outbox import ID, valid
from shadow_client import ShadowError


@dataclass(frozen=True)
class HostCut:
    session: str
    source_digest: str
    snapshot: EconomySnapshot


def capture(bridge, session, *, revision, seconds, prices=(), legacy=None):
    if not valid(ID, session):
        raise ValueError('invalid expected session')
    if legacy is None:
        import territory06
        from manage04 import CONFIG
        legacy = (territory06.owned_kinds, CONFIG)
    owned_kinds, config = legacy
    # Existing campaign04 publishes both views under this lock. Do not read
    # Campaign.saved_seconds: commit updates it outside the bridge lock.
    with bridge.lock:
        eco = getattr(bridge, 'economy_view', None)
        territory = getattr(bridge, 'territory_view', None)
        if (getattr(bridge, 'session', None) != session or
                type(eco) is not tuple or len(eco) != 4 or eco[0] != session or
                type(territory) is not tuple or len(territory) != 2 or territory[0] != session or
                type(eco[1]) is not dict or type(territory[1]) is not dict or len(territory[1]) > 201):
            raise ShadowError('paired committed host views unavailable')
        economy, owners, saved_seconds = dict(eco[1]), dict(territory[1]), eco[3]
    kinds = tuple(owned_kinds(owners))
    snapshot = EconomySnapshot(revision, economy['earned'], economy['carry'],
                               saved_seconds, seconds, config['territory_rate'], kinds, prices)
    snapshot.requests()
    source = json.dumps([session, economy, owners, saved_seconds, config['territory_rate']],
                        sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
    return HostCut(session, hashlib.sha256(source).hexdigest(), snapshot)


def review_current(bridge, worker, session, *, revision, seconds, prices=(), legacy=None):
    """Diagnostic calculation; reject if the visible committed cut changes.

    A content comparison does not provide an ABA-safe authority revision.
    Callers must never use this as permission to commit or invoke a command.
    """
    args = dict(revision=revision, seconds=seconds, prices=prices, legacy=legacy)
    before = capture(bridge, session, **args)
    review = worker.review(before.snapshot.requests())
    after = capture(bridge, session, **args)
    if before != after or not worker.current(review, revision):
        raise ShadowError('host view or worker changed during review')
    return before, review
