"""Prepared mission patch for bounded native site scenery."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'site_scenery.lua'


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+Path(__file__).read_bytes()).hexdigest()


def patch_runtime(raw):
    patches=(
        (b'function garrison.spawn(r,now)', SOURCE.read_bytes()+b'\nfunction garrison.spawn(r,now)\n    garrison.refreshRoster(r,campaignOffset+math.floor(now-started))'),
        (b'            local p=garrison.position(r,i,placed,rs,ps)',
         b'            local sceneOK,p=pcall(garrison.scenePosition,r,i,kind,placed,rs,ps,now)\n            if not sceneOK then p=nil end'),
        (b'units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=0,skill="Average",playerCanDrive=false}',
         b'units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=p.heading or 0,skill="Excellent",playerCanDrive=false}'),
        (b'        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end',
         b'        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        if garrison.sceneTick(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'),
    )
    for before,after in patches:
        if raw.count(before)!=1:
            raise ValueError('Site scenery runtime anchor changed: '+str(before[:90]))
        raw=raw.replace(before,after)
    return raw

