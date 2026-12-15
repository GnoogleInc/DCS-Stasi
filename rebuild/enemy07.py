"""Persistent native Red flight lifecycle, separate from campaign restore."""
import hashlib
import enemy_loadout09
import enemy_qrf15
import enemy_upgrade16
import enemy_counter18
import enemy_regions25
import enemy_intel13
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'enemy_flights.lua'
PATROL_SOURCE=SOURCE.with_name('enemy_patrol.lua')
RECON_SOURCE=SOURCE.with_name('enemy_recon.lua')
UPGRADE_SOURCE=SOURCE.with_name('enemy_upgrades.lua')
DELIVERY_SOURCE=SOURCE.with_name('enemy_delivery.lua')
COUNTER_SOURCE=SOURCE.with_name('enemy_counter.lua')
STATES={'f','p','r','q','t','l','h'}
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


def manifest(session,state,territory,grants=None,seconds=None):
    rows=[]
    for row in state.get('airframes',[]):
        key=str(row['at'])
        status=state.get('operations',{}).get(key,'a')
        if status not in TERMINAL and (territory[row['base']]!='red' or row['role'] not in ('fighter','strike','bomber','recon','transport')):
            status='x'
        rows.append(':'.join((key,row['base'],row['model'],status)))
    wire=session+'|'+('|'.join(rows) or 'none')
    reports=state.get('observations',{})
    intel=state.get('intel',{})
    keys=set(reports)|set(intel)
    if seconds is not None:
        keys={k for k in keys if 0<=seconds-max(reports.get(k,{}).get('seconds',-1),intel.get(k,{}).get('seconds',-1))<enemy_regions25.TTL}
    targets=sorted(keys,key=lambda k:(-max(reports.get(k,{}).get('seconds',0),intel.get(k,{}).get('seconds',0)),int(k)))[:12]
    qrf=enemy_qrf15.queue(state,territory,seconds)
    has_recon=any(row['role']=='recon' for row in state.get('airframes',[]))
    if has_recon:
        import territory06
        hq=next(str(site['id']) for site in territory06.SITES if site['owner']=='blue')
        targets=list(dict.fromkeys([hq]+targets+[k for k in sorted(territory,key=int) if territory[k]=='blue']))[:13]
    if state.get('counterattacks'):
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)+'~'+enemy_upgrade16.wire(state.get('upgrades',{}))+'~'+enemy_counter18.wire(state['counterattacks'])
    elif state.get('upgrades'):
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)+'~'+enemy_upgrade16.wire(state['upgrades'])
    elif qrf:
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)
    elif has_recon:
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+'|'.join(targets)
    elif grants:
        wire+='~'+enemy_loadout09.wire(grants)
    if len(wire)>=131072:
        raise ValueError('Red aircraft manifest exceeds bridge limit')
    return wire.encode('ascii')


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+PATROL_SOURCE.read_bytes()+RECON_SOURCE.read_bytes()+UPGRADE_SOURCE.read_bytes()+DELIVERY_SOURCE.read_bytes()+COUNTER_SOURCE.read_bytes()+(SOURCE.parent/'airfield_resolver.lua').read_bytes()+enemy_loadout09.source()).hexdigest()


def patch_runtime(raw):
    source=SOURCE.read_bytes()
    if source.count(b'__RED_LOADOUT_PROFILES__')!=1:
        raise ValueError('Red loadout profile anchor changed')
    source=source.replace(b'__RED_LOADOUT_PROFILES__',enemy_loadout09.source())
    marker=b'-- __RED_PATROL_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red patrol task anchor changed')
    source=source.replace(marker,PATROL_SOURCE.read_bytes())
    marker=b'-- __RED_RECON_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red reconnaissance runtime anchor changed')
    source=source.replace(marker,RECON_SOURCE.read_bytes())
    marker=b'-- __RED_UPGRADE_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red upgrade runtime anchor changed')
    source=source.replace(marker,UPGRADE_SOURCE.read_bytes())
    marker=b'-- __RED_DELIVERY_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red delivery runtime anchor changed')
    source=source.replace(marker,DELIVERY_SOURCE.read_bytes())
    marker=b'-- __RED_COUNTER_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red counterattack runtime anchor changed')
    source=source.replace(marker,COUNTER_SOURCE.read_bytes())
    native_start=raw.index(b'function territoryCapture.native(s,side)')
    native_end=raw.index(b'function territoryCapture.ground(side)',native_start)
    if raw.count(b'function territoryCapture.native(s,side)')!=1 or raw.count(b'function territoryCapture.ground(side)')!=1:
        raise ValueError('Airfield resolver anchor changed')
    raw=raw[:native_start]+(SOURCE.parent/'airfield_resolver.lua').read_bytes()+b'\n'+raw[native_end:]
    for old,new in (
        (b'function StasiDebug.restore(packet)',source+b'\nfunction StasiDebug.restore(packet)'),
        (b'..ground.snapshot().."~"..transport.snapshot()',b'..ground.snapshot().."~"..transport.snapshot()..";"..enemyAir.snapshot()'),
        (b'        if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil) then busy=true end',
         b'        if enemyAir.synced then\n            enemyAir.upgradePoll(players)\n            if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil) then busy=true end\n        end'),
        (b'        depot.sync(b,now,false)',b'        depot.sync(b,now,false)\n        if not enemyAir.startupPublished then\n            enemyAir.startupTick(b,now)\n            return\n        end'),
        (b'    if not ok then warn("poll error: "..tostring(err)) end\n    return now+2',
         b'    if not ok then warn("poll error: "..tostring(err)) end\n    if ok and not enemyAir.startupPublished and enemyAir.startupFast then return now+0.25 end\n    return now+2'),
        (b'        publish(b,stock,safe and now>=pauseSyncUntil)',b'        publish(b,stock,safe and now>=pauseSyncUntil)\n        if enemyAir.startupPublished and not enemyAir.openingDecision and now-started>=1 then enemyAir.openingDecision=true;checkpointRequested=true end'),
        (b'        if territoryCapture.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end',b'        if territoryCapture.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        if enemyAir.counterCapturePoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'),
        # Distant airfield ownership is lower priority than friendly restoration
        # and ramp creation. Preserve the one-native-mutation-per-tick rule.
        (b'        if safe and not busy and now>=pauseSyncUntil and territoryCapture.syncNative(now) then busy=true end\n',b''),
        (b'if made then nextRamp=now+2;spawned=true;lastRampReport="";break end',b'if made then nextRamp=now+2;spawned=true;busy=true;lastRampReport="";break end'),
        (b'        if checkpointRequested or math.floor(now-started)>=math.min(nextSave,nextIncome) then depot.sync(b,now,true) end',
         b'        if safe and not busy and now>=pauseSyncUntil and territoryCapture.syncNative(now) then busy=true end\n        if checkpointRequested or math.floor(now-started)>=math.min(nextSave,nextIncome) then depot.sync(b,now,true) end'),
        (b'        ground.publishMap(now)',b'        if enemyAir.startupPublished then ground.publishMap(now) end\n        if enemyAir.poll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Red aircraft runtime anchor changed')
        raw=raw.replace(old,new)
    return raw
