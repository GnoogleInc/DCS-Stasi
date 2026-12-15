"""Read-only review of an explicitly selected, verified Syria checkpoint."""
import hashlib
import json
from pathlib import Path
from snapshot_review import EconomySnapshot

MAX_BYTES = 8 * 1024 * 1024


def _unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError('duplicate checkpoint key')
        result[key] = value
    return result


def _nonfinite(value):
    raise ValueError('nonfinite checkpoint number')


def read_review(path, *, revision, seconds, prices=(), legacy=None):
    """Return source digest and immutable review; never mutate or select a save.

    The production default uses the existing host validator. `legacy` permits
    isolated fixtures with a validator, ownership reader and configuration.
    `seconds` is a caller-supplied comparison cut, not proof of elapsed play.
    """
    with Path(path).open('rb') as stream:
        raw = stream.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ValueError('checkpoint too large')
    envelope = json.loads(raw, object_pairs_hook=_unique, parse_constant=_nonfinite)
    if type(envelope) is not dict or set(envelope) != {'data', 'sha256'}:
        raise ValueError('invalid checkpoint envelope')
    data = envelope['data']
    canonical = json.dumps(data, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()
    digest = hashlib.sha256(canonical).hexdigest()
    if envelope['sha256'] != digest:
        raise ValueError('checkpoint digest mismatch')
    if type(data) is not dict or data.get('theatre') != 'Syria' or data.get('version') != 5:
        raise ValueError('only Syria version-5 checkpoints are supported')
    if legacy is None:
        import campaign04
        import territory06
        from manage04 import CONFIG
        legacy = (campaign04.unpack, territory06.owned_kinds, CONFIG)
    unpack, owned_kinds, config = legacy
    verified = unpack(envelope)
    economy = verified['economy']
    snapshot = EconomySnapshot(revision, economy['earned'], economy['carry'],
                               verified['seconds'], seconds, config['territory_rate'],
                               tuple(owned_kinds(verified['territory'])), prices)
    snapshot.requests()  # validate the complete projection before returning
    return digest, snapshot
