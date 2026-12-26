"""Persistent native Red flight lifecycle, separate from campaign restore."""
import hashlib
import strategy
import enemy_loadout09
import enemy_qrf15
import enemy_upgrade16
import enemy_counter18
import enemy_regions25
import enemy_intel13
import enemy_tracks
import territory06
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'enemy_flights.lua'
DIRECTOR_SOURCE=SOURCE.with_name('enemy_director.lua')
PATROL_SOURCE=SOURCE.with_name('enemy_patrol.lua')
WAYPOINT_SOURCE=SOURCE.with_name('enemy_waypoints.lua')
RECON_SOURCE=SOURCE.with_name('enemy_recon.lua')
UPGRADE_SOURCE=SOURCE.with_name('enemy_upgrades.lua')
DELIVERY_SOURCE=SOURCE.with_name('enemy_delivery.lua')
COUNTER_SOURCE=SOURCE.with_name('enemy_counter.lua')
OBJECTIVE_SOURCE=SOURCE.with_name('enemy_objectives.lua')
PACKAGE_SOURCE=SOURCE.with_name('enemy_packages.lua')
STATES={'f','p','r','q','t','l','h'}
TERMINAL={'l','h'}


def validate(states,rows):
    ids={str(row['at']) for row in rows}
    if not isinstance(states,dict) or any(k not in ids or not isinstance(v,str) or v not in STATES
                                         for k,v in states.items()):
        raise ValueError('Invalid Red aircraft operation ledger')
    return states


def flight_receipts(raw):
    states,homes={},{}
    if raw in (None,'pending','none'):
        return states,homes
    seen=set()
    for token in raw.split('|'):
        fields=token.split(':')
        if len(fields) not in (2,3) or fields[0] in seen:
            raise ValueError('Invalid Red aircraft snapshot')
        key,state=fields[:2]
        seen.add(key)
        if state!='a' or len(fields)!=3:
            states[key]=state
        if len(fields)==3:
            homes[key]=fields[2]
    return states,homes


def advance(previous,raw):
    old=previous.get('operations',{})
    if raw is None or raw=='pending':
        return old.copy()
    states,_=flight_receipts(raw)
    validate(states,previous.get('airframes',[]))
    if any(states.get(k)!=v for k,v in old.items() if v in TERMINAL):
        raise ValueError('Red aircraft losses and holds cannot regenerate')
    return states


def recovered_rows(previous,raw,territory):
    """A relocation receipt is published only following native landing and retirement."""
    rows=[r.copy() for r in previous.get('airframes',[])]
    by_id={str(r['at']):r for r in rows}
    states,homes=flight_receipts(raw)
    bases={str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and s['owner']=='red'}
    for key,base in homes.items():
        row=by_id.get(key)
        if not row or base not in bases:
            raise ValueError('Invalid recovered Red aircraft home')
        if base==row.get('home',row['base']):
            continue
        if key in states or previous.get('operations',{}).get(key) in TERMINAL or territory.get(base)!='red':
            raise ValueError('Red relocation without a recovered airframe')
        if base==row['base']:
            row.pop('home',None)
        else:
            row['home']=base
    return rows


def manifest(session,state,territory,grants=None,seconds=None,commitment=None):
    rows=[]
    for row in state.get('airframes',[]):
        key=str(row['at'])
        status=state.get('operations',{}).get(key,'a')
        base=row.get('home',row['base'])
        if status not in TERMINAL and (territory[base]!='red' or row['role'] not in ('fighter','strike','bomber','recon','transport','awacs')):
            status='x'
        rows.append(':'.join((key,base,row['model'],status)))
    wire=session+'|'+('|'.join(rows) or 'none')
    qrf=enemy_qrf15.queue(state,territory,seconds)
    has_recon=any(row['role']=='recon' and state.get('operations',{}).get(str(row['at'])) not in ('l','h')
                  for row in state.get('airframes',[]))
    targets=enemy_regions25.reconnaissance_targets(state,seconds,territory) if has_recon else []
    plan=state.get('commander')
    if plan and has_recon:
        priority=[plan['site'],plan['prediction'],plan['avoid']]
        targets=list(dict.fromkeys(k for k in priority+targets if k))[:13]
    defence=enemy_intel13.defence_wire(state.get('intel',{}),seconds) if seconds is not None else 'none'
    reviews=enemy_tracks.review_wire(state.get('tracks',{}),seconds)
    if commitment is not None or defence!='none' or reviews!='none':
        # Full optional manifest tail; previous short forms remain accepted.
        advanced=commitment['advancedFighters'] if commitment is not None else 0
        if type(advanced) is not int or not 0<=advanced<=100:
            raise ValueError('Invalid fighter commitment')
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if targets else 'none')+'~'+enemy_qrf15.wire(qrf)+'~'+enemy_upgrade16.wire(state.get('upgrades',{}))+'~'+enemy_counter18.wire(state.get('counterattacks',{}),state.get('intel',{}),seconds)+'~'+str(advanced)+':'+defence
        if reviews!='none':
            wire+='~'+reviews
    elif state.get('counterattacks'):
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)+'~'+enemy_upgrade16.wire(state.get('upgrades',{}))+'~'+enemy_counter18.wire(state['counterattacks'],state.get('intel',{}),seconds)
    elif state.get('upgrades'):
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)+'~'+enemy_upgrade16.wire(state['upgrades'])
    elif qrf:
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+('|'.join(targets) if has_recon else 'none')+'~'+enemy_qrf15.wire(qrf)
    elif has_recon:
        wire+='~'+enemy_loadout09.wire(grants or {})+'~'+'|'.join(targets)
    elif grants:
        wire+='~'+enemy_loadout09.wire(grants)
    if plan:
        wire+=strategy.wire(plan)
    if len(wire)>=131072:
        raise ValueError('Red aircraft manifest exceeds bridge limit')
    return wire.encode('ascii')


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+DIRECTOR_SOURCE.read_bytes()+PATROL_SOURCE.read_bytes()+WAYPOINT_SOURCE.read_bytes()+RECON_SOURCE.read_bytes()+UPGRADE_SOURCE.read_bytes()+DELIVERY_SOURCE.read_bytes()+COUNTER_SOURCE.read_bytes()+OBJECTIVE_SOURCE.read_bytes()+PACKAGE_SOURCE.read_bytes()+(SOURCE.parent/'airfield_resolver.lua').read_bytes()+enemy_loadout09.source()).hexdigest()


def patch_runtime(raw):
    source=SOURCE.read_bytes()
    if source.count(b'__RED_LOADOUT_PROFILES__')!=1:
        raise ValueError('Red loadout profile anchor changed')
    source=source.replace(b'__RED_LOADOUT_PROFILES__',enemy_loadout09.source())
    marker=b'-- __RED_PATROL_TASKS__'
    if source.count(marker)!=1:
        raise ValueError('Red patrol task anchor changed')
    source=source.replace(marker,PATROL_SOURCE.read_bytes()+b"\n"+WAYPOINT_SOURCE.read_bytes())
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
    source=source.replace(marker,DIRECTOR_SOURCE.read_bytes()+b"\n"+COUNTER_SOURCE.read_bytes()+b"\n"+OBJECTIVE_SOURCE.read_bytes()+b"\n"+PACKAGE_SOURCE.read_bytes())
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
        # The release template already schedules flights and deliveries.
        (b'        ground.publishMap(now)',b'        if enemyAir.startupPublished then ground.publishMap(now) end'),
    ):
        if raw.count(old)!=1:
            raise ValueError('Red aircraft runtime anchor changed')
        raw=raw.replace(old,new)
    return raw

# Cumulative receipts within a native mission session. Persist only deltas,
# so a repeated checkpoint does not count a completed flight twice.
JOBS=('cap','qrf','strike','recon','delivery','awacs','sead','escort')
OUTCOMES=('returned','lost','held','aborted','contacts','verifiedDuty','assessedDuty')

def counters(v):
    return v+[0]*(len(OUTCOMES)-len(v))

def split_outcomes(raw):
    if raw is not None and raw.count('~')==5:
        return tuple(raw.rsplit('~',1))
    return raw,None

def validate_outcomes(ledger,rows):
    if not ledger:
        if ledger!={}: raise ValueError('Invalid Red sortie results')
        return ledger
    ids={str(r['at']) for r in rows}
    if not isinstance(ledger,dict) or set(ledger)!={'session','seen','totals'}:
        raise ValueError('Invalid Red sortie results')
    session=ledger['session']
    if not isinstance(session,str) or len(session)!=32 or any(c not in '0123456789abcdef' for c in session):
        raise ValueError('Invalid Red sortie session')
    for table in (ledger['seen'],ledger['totals']):
        if not isinstance(table,dict): raise ValueError('Invalid Red sortie results')
        for key,v in table.items():
            fields=key.split(':') if isinstance(key,str) else []
            if len(fields)!=2 or fields[0] not in ids or fields[1] not in JOBS or not isinstance(v,list) or len(v) not in (5,7) or any(type(n) is not int or not 0<=n<10**9 for n in v) or v[4]>sum(v[:4]) or (len(v)==7 and (not 0<=v[5]<=v[6]<=sum(v[:4]) or (fields[1]=='strike' and v[6]))):
                raise ValueError('Invalid Red sortie receipt')
    if any(k not in ledger['totals'] or any(a>b for a,b in zip(counters(v),counters(ledger['totals'][k]))) for k,v in ledger['seen'].items()):
        raise ValueError('Invalid Red sortie totals')
    return ledger

def merge_outcomes(old,raw,session,rows):
    validate_outcomes(old,rows)
    if raw is None:
        return old
    totals={k:counters(v) for k,v in old.get('totals',{}).items()}
    seen={}
    if raw!='none':
        for token in raw.split('|'):
            f=token.split(':')
            if len(f) not in (7,9) or any(not n.isascii() or not n.isdecimal() or len(n)>9 for n in f[2:]):
                raise ValueError('Invalid Red sortie counters')
            k=':'.join(f[:2])
            if k in seen: raise ValueError('Duplicate Red sortie counters')
            seen[k]=counters(list(map(int,f[2:])))
    previous=old.get('seen',{}) if old.get('session')==session else {}
    if not previous.keys()<=seen.keys() or any(a>b for k,v in previous.items() for a,b in zip(counters(v),seen[k])):
        raise ValueError('Red sortie counters regressed')
    for k,v in seen.items():
        delta=[n-p for n,p in zip(v,counters(previous.get(k,[0]*7)))]
        if delta[4]>sum(delta[:4]) or not 0<=delta[5]<=delta[6]<=sum(delta[:4]):
            raise ValueError('Red sortie milestone delta without matching sortie')
        totals[k]=[t+d for t,d in zip(totals.get(k,[0]*7),delta)]
    return validate_outcomes(dict(session=session,seen=seen,totals=totals),rows)

def outcome_summary(ledger):
    totals=ledger.get('totals',{})
    return {job:dict(zip(OUTCOMES,[sum(counters(v)[i] for key,v in totals.items() if key.endswith(':'+job)) for i in range(len(OUTCOMES))])) for job in JOBS}



def duty_penalty(results):
    """Small, smoothed game model reliability term; old counts are unassessed."""
    assessed=sum(counters(v)[6] for v in results)
    verified=sum(counters(v)[5] for v in results)
    return .8*(assessed-verified)/(3+assessed)
