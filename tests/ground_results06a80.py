"""A second browser must not erase the first browser's ground receipts."""
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
from debug_bridge import DebugBridge, GROUND_HISTORY_LIMIT
from commander03 import map_snapshot, intelligence_snapshot
import release


def ready(session):
    return release.prefix() + f'debug ready session={session}'.encode()


with TemporaryDirectory() as folder:
    reader = SimpleNamespace(path=Path(folder) / 'Logs' / 'dcs.log')
    bridge = DebugBridge(reader, [])
    session = 'a' * 32
    bridge._status([ready(session)], {})
    for i in range(GROUND_HISTORY_LIMIT + 1):
        request = f'{i:032x}'
        bridge.pending = dict(id=request, action='zone_edit', sent=bridge.clock())
        ack = f'debug ack session={session} id={request} result=applied detail=Updated'
        bridge._status([ready(session), release.prefix() + ack.encode()], {})
        assert bridge.pending is None
    assert len(bridge.ground_results) == GROUND_HISTORY_LIMIT
    assert '0' * 32 not in bridge.ground_results
    assert bridge.ground_results[f'{1:032x}']['result'] == 'applied'
    bridge._status([ready('b' * 32)], {})
    assert not bridge.ground_results
print('Ground result retention, eviction and session reset passed')


status = dict(session='b' * 32, last=None, admitted=False, enabled=False)
data = dict(status='stale', hook='active')
assert intelligence_snapshot(bridge, status, [], 0)['enemyObjectives'] == []
assert not map_snapshot(bridge, status, [], data)['groundControl']['enabled']
status.update(admitted=True, enabled=True)
assert not map_snapshot(bridge, status, [], data)['groundControl']['enabled']
data.update(status='recent', release=release.CURRENT)
assert map_snapshot(bridge, status, [], data)['groundControl']['enabled']
assert intelligence_snapshot(bridge, status, [], 0)['enemyObjectives'] == []
print('Commander startup, stale and live map states passed')
