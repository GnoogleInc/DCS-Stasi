"""Apply player recovery to the immutable DCS release at build time."""
import hashlib
import release
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'player_recovery.lua'


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+b'|recovery26-v2').hexdigest()


def patch_runtime(raw):
    source=SOURCE.read_bytes()
    before=b'''            -- A roster absence is not a loss or permission to duplicate a live unit.
            local name=id:match("^(.*)#%d+$")
            assert(name,"invalid active identity")
            local u=Unit.getByName(name)
            if u and u:isExist() and key(u)==id then
                r.missing=0 -- native AI/disconnected entity still exists
            else
                r.missing=(r.missing or 0)+1
                if r.missing>=2 and not r.display then
                    Fleet.release(r,id);active[id]=nil
                    r.homeStand=r.lastStand;r.lastStand=nil;r.lastParkPoint=nil
                    log("return/recover to Rayak "..r.id)
                end
            end'''
    after=b'''            if not r.recovery then
                r.recovery={phase="waiting",since=timer.getTime()}
                Fleet.recovery.dirty=true
                log("player recovery waiting "..r.id)
            end'''
    before=release.localise(before.decode()).encode()
    patches=(
        (b'local function reconcile(b,players)',source+b'\nlocal function reconcile(b,players)'),
        (b'        if r and r.kind==p.kind then\n            r.missing=0',
         b'        if r and r.kind==p.kind then\n            r.missing=0\n            if r.recovery then Fleet.recovery.dirty=true end\n            r.recovery=nil;r.departed=nil\n            Fleet.recovery.sample(r,id,p.near,p.airborne)'),
        (b'        if losses[id] then\n            Fleet.loss(r);active[id]=nil',
         b'        if losses[id] and not (r.recovery and r.recovery.phase=="retiring") then\n            Fleet.loss(r);active[id]=nil;Fleet.recovery.dirty=true; if Fleet.weaponDiscard then Fleet.weaponDiscard(id) end'),
        (before,after),
        (b'    elseif e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_EJECTION or',
         b'    elseif E.S_EVENT_PLAYER_LEAVE_UNIT and e.id==E.S_EVENT_PLAYER_LEAVE_UNIT then\n        local ok,id=pcall(key,e.initiator)\n        if ok and active[id] then active[id].departed=timer.getTime(); if Fleet.weaponSample then Fleet.weaponSample(id,e.initiator,timer.getTime()) end end\n    elseif e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_EJECTION or'),
        (b'        local busy=updateDisplays(now,players)',
         b'        local busy=updateDisplays(now,players)\n        if Fleet.recovery.poll(b,players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        if Fleet.recovery.dirty then checkpointRequested=true;Fleet.recovery.dirty=false end'),
        (b'        if r.state=="held" and r.fault then code="a" end',
         b'        if r.state=="held" and r.fault then code="a" end\n        if r.recovery and r.state=="occupied" then code="h" end'),
        (b'        if (r.state=="available" or r.state=="occupied") and stand and not used[stand] then',
         b'        if not r.recovery and (r.state=="available" or r.state=="occupied") and stand and not used[stand] then'),
    )
    for old,new in patches:
        if raw.count(old)!=1:
            raise ValueError('Player recovery runtime anchor changed: '+str(old[:90]))
        raw=raw.replace(old,new)
    return raw

