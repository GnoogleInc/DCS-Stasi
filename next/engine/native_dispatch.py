"""Initial exact-ID handoff for existing DCS airfield control only.

Not enabled by any launcher. The caller must own the native bridge exclusively
and provide a fresh, independently authenticated guard predicate. The latter
is deliberately not implemented here. No automatic settlement or resend.
"""
from dataclasses import dataclass
from durable_outbox import Conflict, Envelope

KINDS = frozenset(('Normal', 'Silent', 'RapidOn', 'RapidOff', 'Runway04',
                   'Runway22', 'RunwayAuto', 'AlignOn', 'AlignOff'))


@dataclass(frozen=True)
class Handoff:
    state: str
    envelope: Envelope | None = None


def airfield_kind(envelope):
    if type(envelope) is not Envelope or envelope.amount != 0:
        raise ValueError('only zero-cost airfield control supported')
    try:
        action, kind, quantity = envelope.payload.decode('ascii').split('|')
    except (ValueError, UnicodeError) as exc:
        raise ValueError('invalid airfield payload') from exc
    if action != 'airfield' or kind not in KINDS or quantity != '1':
        raise ValueError('unsupported native control')
    return kind


def dispatch_next(box, lease, bridge, *, permit=None, owner=None):
    """Trusted authority only; claim before publish and never retry uncertainty.

    Uses database then bridge lock order. No caller may hold the bridge lock.
    The database write lock fences epoch activation during the synchronous
    publication, not consumption by DCS. Keep this off simulator callbacks.
    """
    if permit is None or permit() is not True:
        return Handoff('guard_denied')
    if owner is None:
        return Handoff('ownership_denied')
    page = box.recovery_page(lease, limit=1)
    if page.blocked:
        return Handoff('blocked')
    if not page.items:
        return Handoff('idle')
    item = page.items[0]
    if item.phase != 'queued':
        return Handoff('uncertain', item.envelope)
    kind = airfield_kind(item.envelope)
    if permit() is not True:
        return Handoff('guard_denied')
    claimed = box.claim(lease, expected=item.envelope)
    if claimed is None:
        return Handoff('not_claimed')
    # A failure from here onward leaves the durable command uncertain. Even
    # when no file was published we require explicit reconciliation.
    with box.tx():
        state = box._authorise(lease)
        if state[6] or permit() is not True:
            return Handoff('uncertain', claimed)
        result = bridge.submit_owned_airfield(kind, claimed.session,
                                               claimed.request, permit, owner=owner)
        if (type(result) is not dict or result.get('id') != claimed.request or
                result.get('result') != 'submitted'):
            raise Conflict('publication response mismatched; command uncertain')
    return Handoff('submitted', claimed)
