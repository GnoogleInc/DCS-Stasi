"""Persistent native Red flight lifecycle, separate from campaign restore."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'enemy_flights.lua'
STATES={'f','l','h'}
TERMINAL={'l','h'}


def validate(states,rows):
    ids={str(row['at']) for row in rows}
    if not isinstance(states,dict) or any(k not in ids or not isinstance(v,str) or v not in STATES
                                         for k,v in states.items()):
        raise ValueError('Invalid Red aircraft operation ledger')
    return states


def advance(previous,raw):
    old=previous.get('operations',{})
    if raw is None or raw=='pending':
        return old.copy()
    states={}
    if raw!='none':
        for token in raw.split('|'):
            key,sep,state=token.partition(':')
            if not sep or key in states:
                raise ValueError('Invalid Red aircraft snapshot')
            states[key]=state
    validate(states,previous.get('airframes',[]))
    if any(states.get(k)!=v for k,v in old.items() if v in TERMINAL):
        raise ValueError('Red aircraft losses and holds cannot regenerate')
    return states


def manifest(session,state,territory):
    rows=[]
    for row in state.get('airframes',[]):
        key=str(row['at'])
        status=state.get('operations',{}).get(key,'a')
        if status not in TERMINAL and (territory[row['base']]!='red' or row['role'] not in ('fighter','strike')):
            status='x'
        rows.append(':'.join((key,row['base'],row['model'],status)))
    wire=session+'|'+('|'.join(rows) or 'none')
    if len(wire)>=131072:
        raise ValueError('Red aircraft manifest exceeds bridge limit')
    return wire.encode('ascii')


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()).hexdigest()


def patch_runtime(raw):
    for old,new in (
        (b'function StasiDebug.restore(packet)',SOURCE.read_bytes()+b'\nfunction StasiDebug.restore(packet)'),
        (b'..ground.snapshot().."~"..transport.snapshot()',b'..ground.snapshot().."~"..transport.snapshot()..";"..enemyAir.snapshot()'),
        (b'        ground.publishMap(now)',b'        ground.publishMap(now)\n        if enemyAir.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Red aircraft runtime anchor changed')
        raw=raw.replace(old,new)
    return raw
