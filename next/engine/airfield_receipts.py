"""Conservative read-only evidence review of 06a30 airfield log records.

A candidate is not authority to settle. The caller must supply a contiguous
post-publication window from a trusted log reader; no reader is wired yet.
"""
from dataclasses import dataclass
import hashlib
import re
from native_dispatch import airfield_kind

PREFIX = b'[STASI-06a30] '
ACK = re.compile(re.escape(PREFIX) + rb'debug ack session=([a-f0-9]{32}) id=([a-f0-9]{32}) result=(queued|applied|rejected|review) detail=([^\r\n]{0,180})$')
REPORT = re.compile(re.escape(PREFIX) + rb'airfield ([a-f0-9]{32}) (normal|silent|unknown) (on|off) (none|spawning|occupied|not_on_runway|retiring|cleared|review) (\d{1,10}) (\d{1,10}) (04|22|automatic)$')
EXPECTED = {'Normal': (2,b'normal'), 'Silent': (2,b'silent'),
            'RapidOn': (3,b'on'), 'RapidOff': (3,b'off'),
            'Runway04': (7,b'04'), 'Runway22': (7,b'22'), 'RunwayAuto': (7,b'automatic')}

@dataclass(frozen=True)
class ReceiptReview:
    state: str
    evidence_digest: str | None = None


def review_airfield(envelope, lines, *, window_complete=False):
    kind = airfield_kind(envelope)
    if (type(lines) not in (tuple,list) or len(lines)>512 or
            any(type(line) is not bytes or len(line)>4096 for line in lines)):
        raise ValueError('invalid bounded evidence window')
    if window_complete is not True:
        return ReceiptReview('incomplete_window')
    session, request = envelope.session.encode('ascii'), envelope.request.encode('ascii')
    queued = False
    terminal = None
    candidate = None
    prior = None
    for raw in lines:
        line = raw.rstrip(b'\r\n')
        if b'\n' in line or b'\r' in line:
            raise ValueError('embedded line break')
        if PREFIX not in line:
            continue
        ack = ACK.search(line)
        if ack and (ack[1],ack[2]) == (session,request):
            if ack[3] == b'queued':
                if terminal is not None:
                    return ReceiptReview('contradictory')
                queued = True
            elif terminal is not None:
                # Do not collapse multiple terminal reports into one presumed effect.
                return ReceiptReview('contradictory')
            else:
                terminal = ack[3]
                if queued and terminal == b'applied' and kind in EXPECTED and prior is not None:
                    observed = REPORT.search(prior)
                    idx, expected = EXPECTED[kind]
                    if observed and observed[1] == session and observed[idx] == expected:
                        digest = hashlib.sha256(b'STASI-AIRFIELD-REVIEW-1\0'+bytes.fromhex(envelope.digest))
                        for evidence in (prior,line):
                            digest.update(len(evidence).to_bytes(4,'big')); digest.update(evidence)
                        candidate = digest.hexdigest()
        prior = line
    if terminal == b'applied':
        return ReceiptReview('corroborated_candidate',candidate) if candidate else ReceiptReview('applied_unverified')
    if terminal is not None:
        return ReceiptReview('terminal_review_required')
    return ReceiptReview('queued' if queued else 'unknown')
