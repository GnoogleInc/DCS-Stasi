"""Isolated Syria authority/outbox candidate; no live DCS dispatch.

One account, one ordered channel, one unresolved delivery at a time.
Trusted host code only. Epoch tokens fence accidental old writers; they
are not an authentication mechanism or OS process-ownership proof.
"""
from contextlib import contextmanager
from dataclasses import dataclass
import hashlib
from pathlib import Path
import re
import secrets
import sqlite3

APP = 0x53544154
MAX = (1 << 63) - 1
LIMIT = 10**12
ID = re.compile(r'[0-9a-f]{32}')
HASH = re.compile(r'[0-9a-f]{64}')


class Conflict(RuntimeError):
    pass


def valid(pattern, value):
    return type(value) is str and pattern.fullmatch(value) is not None


def number(value, maximum=MAX):
    return type(value) is int and 0 <= value <= maximum


@dataclass(frozen=True)
class Lease:
    epoch: int
    token: str


@dataclass(frozen=True)
class Envelope:
    sequence: int
    request: str
    digest: str
    amount: int
    payload: bytes
    session: str


@dataclass(frozen=True)
class RecoveryItem:
    envelope: Envelope
    phase: str
    accepted_revision: int
    claimed_revision: int | None
    terminal_revision: int | None
    evidence: str | None


@dataclass(frozen=True)
class RecoveryPage:
    revision: int
    blocked: bool
    items: tuple[RecoveryItem, ...]
    next_after: int | None


class Outbox:
    def __init__(self, path, campaign, session, *, opening=None):
        if not valid(ID, campaign) or not valid(ID, session):
            raise ValueError('invalid campaign/session')
        self.campaign, self.session = campaign, session
        path = Path(path).resolve()
        if opening is not None:
            if not number(opening, LIMIT-1):
                raise ValueError('invalid opening amount')
            with path.open('xb'):
                pass
        self.db = sqlite3.connect(path.as_uri()+'?mode=rw', uri=True, isolation_level=None, timeout=2)
        try:
            if opening is None and (self.db.execute('PRAGMA application_id').fetchone() != (APP,) or
                                    self.db.execute('PRAGMA user_version').fetchone() != (1,)):
                raise Conflict('unsupported outbox database')
            self.db.execute('PRAGMA foreign_keys=ON')
            if self.db.execute('PRAGMA journal_mode=WAL').fetchone() != ('wal',):
                raise Conflict('WAL unavailable')
            self.db.execute('PRAGMA synchronous=FULL')
            with self.tx():
                if opening is not None:
                    self.db.execute('CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), campaign TEXT NOT NULL, session TEXT NOT NULL, opening INTEGER NOT NULL, revision INTEGER NOT NULL, epoch INTEGER NOT NULL, token TEXT NOT NULL, cash INTEGER NOT NULL, held INTEGER NOT NULL, next_seq INTEGER NOT NULL, blocked INTEGER NOT NULL CHECK(blocked IN (0,1)), CHECK(held>=0 AND held<=cash))')
                    self.db.execute("CREATE TABLE command (seq INTEGER PRIMARY KEY, request TEXT UNIQUE NOT NULL, digest TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount>=0), payload BLOB NOT NULL, phase TEXT NOT NULL CHECK(phase IN ('queued','uncertain','charged','non_effect')), accepted_revision INTEGER NOT NULL, claimed_revision INTEGER, terminal_revision INTEGER, evidence TEXT)")
                    self.db.execute('INSERT INTO state VALUES (1,?,?,?,0,0,\'\',?,0,1,0)', (campaign,session,opening,opening))
                    self.db.execute(f'PRAGMA application_id={APP}')
                    self.db.execute('PRAGMA user_version=1')
                if self.db.execute('SELECT campaign,session FROM state').fetchone() != (campaign,session):
                    raise Conflict('wrong campaign/session; no automatic rebind')
                if self.db.execute('PRAGMA quick_check').fetchone() != ('ok',):
                    raise Conflict('integrity check failed')
                self._check()
        except BaseException:
            self.db.close()
            raise

    @contextmanager
    def tx(self):
        self.db.execute('BEGIN IMMEDIATE')
        try:
            yield
            self.db.execute('COMMIT')
        except BaseException:
            if self.db.in_transaction:
                self.db.execute('ROLLBACK')
            raise

    def _state(self):
        return self.db.execute('SELECT revision,epoch,token,cash,held,next_seq,blocked,opening FROM state WHERE id=1').fetchone()

    def state(self):
        rev,epoch,_,cash,held,seq,blocked,_ = self._state()
        return rev,epoch,cash,held,seq,bool(blocked)

    def _digest(self, request, amount, payload):
        return hashlib.sha256(b'STASI-OUTBOX-1\0'+bytes.fromhex(self.campaign+self.session+request)+amount.to_bytes(8,'big')+payload).hexdigest()

    def _check(self):
        rev,epoch,token,cash,held,seq,blocked,opening = self._state()
        if (not all(number(n) for n in (rev,epoch,cash,held,seq,opening)) or not seq or
                not number(opening,LIMIT-1) or not (0 <= held <= cash <= opening) or
                epoch > rev or (epoch == 0 and token != '') or (epoch and not valid(ID,token))):
            raise Conflict('invalid state')
        rows = self.db.execute('SELECT seq,request,digest,amount,payload,phase,accepted_revision,claimed_revision,terminal_revision,evidence FROM command ORDER BY seq')
        reserved = charged = uncertain = count = 0
        unfinished = False
        for n,request,digest,amount,payload,phase,accepted,claimed,terminal,evidence in rows:
            count += 1
            if (n != count or not valid(ID,request) or not number(amount,LIMIT-1) or
                    type(payload) is not bytes or not 1 <= len(payload) <= 4096 or
                    digest != self._digest(request,amount,payload) or not number(accepted) or not 0 < accepted <= rev):
                raise Conflict('invalid command identity')
            if phase == 'queued':
                if any(v is not None for v in (claimed,terminal,evidence)):
                    raise Conflict('queued command has effect evidence')
                reserved += amount
                unfinished = True
            else:
                if unfinished or not number(claimed) or not accepted < claimed <= rev:
                    raise Conflict('out of order claim')
                if phase == 'uncertain':
                    if terminal is not None or evidence is not None:
                        raise Conflict('uncertain command has terminal evidence')
                    reserved += amount
                    uncertain += 1
                    unfinished = True
                elif phase in ('charged','non_effect'):
                    if not number(terminal) or not claimed < terminal <= rev or not valid(HASH,evidence):
                        raise Conflict('invalid terminal evidence')
                    charged += amount if phase == 'charged' else 0
                else:
                    raise Conflict('invalid phase')
        if seq != count+1 or uncertain > 1 or reserved != held or opening-charged != cash:
            raise Conflict('outbox conservation failure')

    def activate(self, expected_epoch):
        """Trusted supervisor CAS. Never authorises or replays old effects."""
        if not number(expected_epoch):
            raise ValueError('invalid epoch')
        with self.tx():
            rev,epoch,_,*rest = self._state()
            if epoch != expected_epoch or epoch >= MAX or rev >= MAX:
                raise Conflict('stale or exhausted authority')
            lease = Lease(epoch+1,secrets.token_hex(16))
            self.db.execute('UPDATE state SET revision=?,epoch=?,token=? WHERE id=1',(rev+1,lease.epoch,lease.token))
            return lease

    def _authorise(self, lease):
        s = self._state()
        if type(lease) is not Lease or not s[1] or (lease.epoch,lease.token) != s[1:3]:
            raise Conflict('authority fenced')
        return s

    def reserve(self, lease, request, amount, payload, expected_revision):
        if (not valid(ID,request) or not number(amount,LIMIT-1) or type(payload) is not bytes or
                not 1 <= len(payload) <= 4096 or not number(expected_revision)):
            raise ValueError('invalid command')
        digest = self._digest(request,amount,payload)
        with self.tx():
            rev,_,_,cash,held,seq,blocked,_ = self._authorise(lease)
            old = self.db.execute('SELECT seq,digest FROM command WHERE request=?',(request,)).fetchone()
            if old:
                if old[1] != digest:
                    raise Conflict('request identity reused')
                return Envelope(old[0],request,digest,amount,payload,self.session)
            if blocked or rev != expected_revision or rev >= MAX or seq >= MAX or amount > cash-held:
                raise Conflict('reservation denied')
            self.db.execute("INSERT INTO command VALUES (?,?,?,?,?,'queued',?,NULL,NULL,NULL)",(seq,request,digest,amount,payload,rev+1))
            self.db.execute('UPDATE state SET revision=?,held=?,next_seq=? WHERE id=1',(rev+1,held+amount,seq+1))
            return Envelope(seq,request,digest,amount,payload,self.session)

    def claim(self, lease, *, expected=None):
        """Commit uncertainty BEFORE handing out an envelope. Never resend it."""
        with self.tx():
            rev,_,_,_,_,_,blocked,_ = self._authorise(lease)
            if blocked or self.db.execute("SELECT 1 FROM command WHERE phase='uncertain' LIMIT 1").fetchone():
                return None
            row = self.db.execute("SELECT seq,request,digest,amount,payload FROM command WHERE phase='queued' ORDER BY seq LIMIT 1").fetchone()
            if row is None:
                return None
            if expected is not None and expected != Envelope(*row,self.session):
                raise Conflict('next command changed before claim')
            if rev >= MAX:
                raise Conflict('revision exhausted')
            self.db.execute("UPDATE command SET phase='uncertain',claimed_revision=? WHERE seq=?",(rev+1,row[0]))
            self.db.execute('UPDATE state SET revision=? WHERE id=1',(rev+1,))
            return Envelope(*row,self.session)

    def settle(self, lease, envelope, evidence, outcome, *, verified):
        """Only role-specific verified evidence; a transport ACK is not proof."""
        if (type(envelope) is not Envelope or envelope.session != self.session or
                not valid(HASH,evidence) or outcome not in ('charged','non_effect') or verified is not True):
            raise ValueError('verified terminal evidence required')
        contradiction = False
        with self.tx():
            rev,_,_,cash,held,_,blocked,_ = self._authorise(lease)
            row = self.db.execute('SELECT seq,request,digest,amount,payload,phase,evidence,terminal_revision FROM command WHERE request=?',(envelope.request,)).fetchone()
            if not row or row[:5] != (envelope.sequence,envelope.request,envelope.digest,envelope.amount,envelope.payload):
                raise Conflict('receipt does not match original command')
            phase = row[5]
            if phase == 'queued':
                raise Conflict('command not claimed')
            if phase != 'uncertain':
                if (phase,row[6]) == (outcome,evidence):
                    return row[7]
                # Latch the contradiction durably; do not raise inside transaction.
                if not blocked:
                    self.db.execute('UPDATE state SET blocked=1, revision=? WHERE id=1',(min(rev+1,MAX),))
                contradiction = True
            else:
                if blocked or rev >= MAX or held < envelope.amount:
                    raise Conflict('settlement held')
                new = rev+1
                self.db.execute('UPDATE command SET phase=?,evidence=?,terminal_revision=? WHERE seq=?',(outcome,evidence,new,envelope.sequence))
                self.db.execute('UPDATE state SET revision=?,cash=?,held=? WHERE id=1',(new,cash-envelope.amount if outcome=='charged' else cash,held-envelope.amount))
                return new
        if contradiction:
            raise Conflict('contradictory receipt; durable global hold')

    def recovery_page(self, lease, *, after=0, limit=32, expected_revision=None):
        """Inspect unresolved work without claiming it; pin revision across pages."""
        if (not number(after) or type(limit) is not int or not 1 <= limit <= 64 or
                (expected_revision is not None and not number(expected_revision)) or
                (after and expected_revision is None)):
            raise ValueError('invalid recovery cursor')
        with self.tx():
            rev,_,_,_,_,_,blocked,_ = self._authorise(lease)
            if expected_revision is not None and rev != expected_revision:
                raise Conflict('recovery view changed; restart from first page')
            rows = self.db.execute("SELECT seq,request,digest,amount,payload,phase,accepted_revision,claimed_revision,terminal_revision,evidence FROM command WHERE seq>? AND phase IN ('queued','uncertain') ORDER BY seq LIMIT ?", (after,limit+1)).fetchall()
            items = tuple(self._recovery_item(row) for row in rows[:limit])
            return RecoveryPage(rev,bool(blocked),items,items[-1].envelope.sequence if len(rows)>limit else None)

    def _recovery_item(self, row):
        return RecoveryItem(Envelope(*row[:5],self.session), *row[5:])

    def lookup(self, lease, request):
        """Original durable identity/outcome, never permission to invoke."""
        if not valid(ID,request):
            raise ValueError('invalid request identity')
        with self.tx():
            self._authorise(lease)
            row = self.db.execute('SELECT seq,request,digest,amount,payload,phase,accepted_revision,claimed_revision,terminal_revision,evidence FROM command WHERE request=?',(request,)).fetchone()
            return self._recovery_item(row) if row else None

    def close(self):
        self.db.close()
