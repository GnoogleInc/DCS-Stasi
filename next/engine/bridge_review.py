"""Read-only hints from the existing DebugBridge status projection.

Use already-collected status and saved_receipts under the existing host's
lock. Do not invoke _status, clear requests, submit commands or settle cash.
Even an 'applied' acknowledgement is not independent role-specific proof.
"""
from dataclasses import dataclass
from durable_outbox import Envelope


@dataclass(frozen=True)
class BridgeHint:
    state: str
    requires_verification: bool = True


def review_bridge(envelope, status, saved_receipts=None):
    if type(envelope) is not Envelope or type(status) is not dict:
        raise ValueError('invalid bridge projection')
    if status.get('session') != envelope.session:
        return BridgeHint('session_mismatch')
    if status.get('live') is not True or status.get('admitted') is not True:
        return BridgeHint('bridge_not_ready')
    if (type(saved_receipts) is tuple and len(saved_receipts)==2 and
            saved_receipts[0]==envelope.session and type(saved_receipts[1]) is dict and
            envelope.request in saved_receipts[1]):
        return BridgeHint('saved_delivery_candidate')
    last=status.get('last')
    if type(last) is not dict or last.get('id') != envelope.request:
        return BridgeHint('unknown')
    result=last.get('result')
    if type(result) is str and result in ('submitted','queued','applied','rejected','review'):
        return BridgeHint(result)
    return BridgeHint('unknown')
