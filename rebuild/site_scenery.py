"""Prepared mission patch for bounded native site scenery."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'site_scenery.lua'


def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+b'|site-scenery-v1').hexdigest()


def patch_runtime(raw):
    patches=(
        (b'function garrison.spawn(r,now)', SOURCE.read_bytes()+b'\nfunction garrison.spawn(r,now)'),
        (b'            local p=garrison.position(r,i,placed,rs,ps)',
         b'            local sceneOK,p=pcall(garrison.scenePosition,r,i,kind,placed,rs,ps,now)\n            if not sceneOK or not p then p=garrison.position(r,i,placed,rs,ps) end'),
        (b'heading=0,skill="Average",playerCanDrive=false}', b'heading=p.heading or 0,skill="Average",playerCanDrive=false}'),
        (b'        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end',
         b'        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end\n        if garrison.sceneTick(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'),
    )
    for before,after in patches:
        if raw.count(before)!=1:
            raise ValueError('Site scenery runtime anchor changed: '+str(before[:90]))
        raw=raw.replace(before,after)
    return raw
