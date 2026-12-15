"""Isolated SQLite transaction/receipt prototype. No live dispatch or save writes.

Only a trusted authority may supply validated receipt evidence. A digest
is an identity, not proof that a native action happened.
"""
from contextlib import contextmanager
from pathlib import Path
import re
import sqlite3

LIMIT = 10**12
MAX_REVISION = (1 << 63) - 1
APP_ID = 0x53544153
ID = re.compile(r'[0-9a-f]{32}')
DIGEST = re.compile(r'[0-9a-f]{64}')


def _valid(pattern, value):
    return isinstance(value, str) and pattern.fullmatch(value) is not None


def _amount(value):
    return type(value) is int and 0 <= value < LIMIT


class Conflict(RuntimeError):
    pass


class Journal:
    def __init__(self, path, campaign, *, opening=None):
        if not _valid(ID, campaign):
            raise ValueError('invalid campaign identity')
        path = Path(path).resolve()
        # Explicit creation only; existing files are never silently reinitialised.
        if opening is not None:
            if not _amount(opening):
                raise ValueError('invalid opening balance')
            with path.open('xb'):
                pass
        self.db = sqlite3.connect(path.as_uri() + '?mode=rw', uri=True, isolation_level=None, timeout=2)
        try:
            if opening is None and (self.db.execute('PRAGMA application_id').fetchone() != (APP_ID,) or
                                    self.db.execute('PRAGMA user_version').fetchone() != (1,)):
                raise Conflict('not a supported Stasi prototype journal')
            if opening is None and self.db.execute('SELECT campaign FROM state WHERE singleton=1').fetchone() != (campaign,):
                raise Conflict('wrong campaign')
            self.db.execute('PRAGMA foreign_keys=ON')
            if self.db.execute('PRAGMA journal_mode=WAL').fetchone()[0] != 'wal':
                raise RuntimeError('WAL unavailable')
            self.db.execute('PRAGMA synchronous=FULL')
            if opening is not None:
                with self._tx():
                    self.db.execute('CREATE TABLE state (singleton INTEGER PRIMARY KEY CHECK(singleton=1), campaign TEXT NOT NULL, opening INTEGER NOT NULL, revision INTEGER NOT NULL, cash INTEGER NOT NULL CHECK(cash>=0), held INTEGER NOT NULL CHECK(held>=0 AND held<=cash))')
                    self.db.execute('CREATE TABLE intent (id TEXT PRIMARY KEY, digest TEXT NOT NULL, amount INTEGER NOT NULL, status TEXT NOT NULL, created_revision INTEGER NOT NULL, terminal_revision INTEGER)')
                    self.db.execute('CREATE TABLE receipt (id TEXT PRIMARY KEY REFERENCES intent(id), digest TEXT NOT NULL, outcome TEXT NOT NULL, revision INTEGER NOT NULL)')
                    self.db.execute('INSERT INTO state VALUES (1,?,?,0,?,0)', (campaign, opening, opening))
                    self.db.execute('PRAGMA user_version=1')
                    self.db.execute(f'PRAGMA application_id={APP_ID}')
            if self.db.execute('PRAGMA user_version').fetchone() != (1,):
                raise Conflict('unsupported journal schema')
            if self.db.execute('SELECT campaign FROM state WHERE singleton=1').fetchone() != (campaign,):
                raise Conflict('wrong campaign')
            if self.db.execute('PRAGMA quick_check').fetchone() != ('ok',):
                raise Conflict('journal integrity failure')
            with self._tx():
                self._check_state()
        except BaseException:
            self.db.close()
            raise

    @contextmanager
    def _tx(self):
        self.db.execute('BEGIN IMMEDIATE')
        try:
            yield
            self.db.execute('COMMIT')
        except BaseException:
            if self.db.in_transaction:
                self.db.execute('ROLLBACK')
            raise

    def _check_state(self):
        revision, cash, held = self.state()
        opening = self.db.execute('SELECT opening FROM state WHERE singleton=1').fetchone()[0]
        count, charged, reserved = self.db.execute("SELECT COUNT(*), COALESCE(SUM(CASE WHEN status='charged' THEN amount ELSE 0 END),0), COALESCE(SUM(CASE WHEN status='held' THEN amount ELSE 0 END),0) FROM intent").fetchone()
        receipts = self.db.execute('SELECT COUNT(*) FROM receipt').fetchone()[0]
        if (cash != opening-charged or held != reserved or revision != count+receipts or
                self.db.execute('PRAGMA foreign_key_check').fetchone() is not None or
                self.db.execute("SELECT 1 FROM intent i LEFT JOIN receipt r ON i.id=r.id WHERE (i.status='held' AND r.id IS NOT NULL) OR (i.status!='held' AND (r.id IS NULL OR r.outcome!=i.status OR r.revision!=i.terminal_revision)) LIMIT 1").fetchone() is not None):
            raise Conflict('journal conservation or receipt invariant broken')

    def state(self):
        return self.db.execute('SELECT revision,cash,held FROM state WHERE singleton=1').fetchone()

    def reserve(self, request_id, digest, amount, expected_revision):
        if not _valid(ID, request_id) or not _valid(DIGEST, digest) or not _amount(amount):
            raise ValueError('invalid intent')
        if type(expected_revision) is not int or expected_revision < 0:
            raise ValueError('invalid revision')
        with self._tx():
            old = self.db.execute('SELECT digest,amount,created_revision FROM intent WHERE id=?', (request_id,)).fetchone()
            if old:
                if old[:2] != (digest, amount):
                    raise Conflict('request identity reused')
                return old[2]
            revision, cash, held = self.state()
            if revision != expected_revision or revision >= MAX_REVISION or amount > cash-held:
                raise Conflict('stale revision or insufficient available balance')
            new = revision+1
            self.db.execute('INSERT INTO intent VALUES (?,?,?,?,?,NULL)', (request_id,digest,amount,'held',new))
            self.db.execute('UPDATE state SET revision=?,held=? WHERE singleton=1', (new,held+amount))
            return new

    def settle(self, request_id, request_digest, evidence_digest, outcome, *, verified):
        if (not _valid(ID, request_id) or not _valid(DIGEST, request_digest) or
                not _valid(DIGEST, evidence_digest) or outcome not in ('charged','non_effect') or verified is not True):
            raise ValueError('verified terminal evidence required')
        with self._tx():
            intent = self.db.execute('SELECT digest,amount,status FROM intent WHERE id=?', (request_id,)).fetchone()
            if not intent or intent[0] != request_digest:
                raise Conflict('unknown or mismatched intent')
            old = self.db.execute('SELECT digest,outcome,revision FROM receipt WHERE id=?', (request_id,)).fetchone()
            if old:
                if old[:2] != (evidence_digest,outcome):
                    raise Conflict('contradictory terminal evidence')
                return old[2]
            if intent[2] != 'held':
                raise Conflict('intent is not held')
            revision,cash,held = self.state()
            amount = intent[1]
            if revision >= MAX_REVISION or held < amount:
                raise Conflict('reservation invariant broken')
            new = revision+1
            self.db.execute('INSERT INTO receipt VALUES (?,?,?,?)', (request_id,evidence_digest,outcome,new))
            self.db.execute('UPDATE intent SET status=?,terminal_revision=? WHERE id=?', (outcome,new,request_id))
            self.db.execute('UPDATE state SET revision=?,cash=?,held=? WHERE singleton=1', (new,cash-amount if outcome=='charged' else cash,held-amount))
            return new

    def close(self):
        self.db.close()
