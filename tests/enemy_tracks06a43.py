import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_tracks,enemy_regions25,release
from debug_bridge import DebugBridge
s='a'*32;t='b'*32
rows=[dict(at=42,role='recon')]
wire='9:42:100:g:1:0:30000:15000'
tracks=enemy_tracks.merge({},wire,s,rows,100)
assert tracks[s+':9']['site']=='0' and enemy_tracks.summary(tracks,100)[0]['confidence']=='recent'
assert enemy_tracks.review_sites(tracks,100)
assert enemy_tracks.review_wire(tracks,100)=="30000:15000:100:g"
assert enemy_tracks.merge(tracks,'none',t,rows,200)==tracks
assert enemy_tracks.merge(tracks,'none',t,rows,1900)=={}
assert enemy_tracks.split('a~b~c~d~e~f~'+wire)==('a~b~c~d~e~f',wire)
for invalid in ('9:42:101:g:1:0:30000:15000','9:999:100:g:1:0:30000:15000',wire+'|'+wire):
    try: enemy_tracks.merge({},invalid,s,rows,100)
    except ValueError: pass
    else: raise AssertionError(invalid)
line=release.prefix()+f'red objectives {s} 100 recon:recon:131:80:selected:offsite-contact-review'.encode()
assert DebugBridge.enemy_objectives(None,s,100,[line])[0]['reason']=='offsite-contact-review'
assert not DebugBridge.enemy_objectives(None,t,100,[line])
print('Persistent session-separated game contacts and live objective wire verified')
