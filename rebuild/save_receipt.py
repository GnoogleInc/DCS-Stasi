"""Identity-bound checkpoint receipts; no alternative campaign writer."""
from dataclasses import dataclass, asdict
import re
import math
import time

ID = re.compile(r'[0-9a-f]{32}')
REV = re.compile(r'[0-9a-f]{24}')
DIGEST = re.compile(r'[0-9a-f]{8}')


@dataclass(frozen=True)
class SaveTicket:
    session: str
    revision: str
    request: str
    sequence: int
    seconds: int
    issued: float


@dataclass(frozen=True)
class SaveReceipt:
    ticket: SaveTicket
    sequence: int
    seconds: int
    wire_checksum: str
    confirmed_at: float


def ticket(session, revision, request, sequence, seconds, issued):
    if (not isinstance(session,str) or not ID.fullmatch(session) or
            not isinstance(revision,str) or not REV.fullmatch(revision) or
            not isinstance(request,str) or not ID.fullmatch(request) or
            type(sequence) is not int or sequence < 0 or
            type(seconds) is not int or seconds < 0 or
            type(issued) not in (int,float) or not math.isfinite(issued)):
        raise ValueError('Invalid checkpoint request identity')
    return SaveTicket(session,revision,request,sequence,seconds,issued)


def confirm(t, session, revision, request, sequence, seconds, digest, now):
    """Call only after Campaign.commit has returned from verified store/readback."""
    if (type(t) is not SaveTicket or (session,revision,request)!=(t.session,t.revision,t.request) or
            type(sequence) is not int or sequence <= t.sequence or
            type(seconds) is not int or seconds < t.seconds or
            not isinstance(digest,str) or not DIGEST.fullmatch(digest) or
            type(now) not in (int,float) or not math.isfinite(now) or now < t.issued):
        return None
    return SaveReceipt(t,sequence,seconds,digest,now)


def view(receipt):
    return asdict(receipt) if type(receipt) is SaveReceipt else None


def review(campaign, expected, deadline, *, clock=time.monotonic):
    """Bounded, read-only receipt lookup; never wait for the campaign lock.

    This is not a request API, hardware safety proof, or independent disk audit.
    The stop supervisor must own the deadline and qualified safety predicate.
    """
    now=clock()
    if type(expected) is not SaveTicket or not expected.issued <= now < deadline <= expected.issued+10:
        return 'expired'
    if not campaign.guard.acquire(blocking=False):
        return 'busy'
    try:
        if (campaign.session,campaign.revision)!=(expected.session,expected.revision):
            return 'session_changed'
        receipt=getattr(campaign,'save_receipt',None)
        if type(receipt) is SaveReceipt and receipt.ticket==expected:
            # Receipt and observation must both precede the stop deadline.
            return 'verified' if expected.issued <= receipt.confirmed_at <= now < deadline else 'expired'
        if campaign.waiting==expected.request and getattr(campaign,'save_ticket',None)==expected:
            return 'pending'
        return 'unconfirmed'
    finally:
        campaign.guard.release()
