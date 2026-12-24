"""Check old and new native flight summaries in Commander."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import debug_bridge
import release

session='a'*32
line=release.prefix()+f'red live flight {session} 120 airborne 90 5 95 escort 131 strike routine 2500 180 165 sam-diverted group=abc loadout=test'.encode()
def read(suffix):
    return debug_bridge.DebugBridge.enemy_live_flights(None,session,90,[line+suffix])['120']
assert 'path' not in read(b'')['routePlan']
row=read(b' route=125000,8,detour')
assert row['returnReason']=='sam-diverted' and row['group']=='abc'
assert row['routePlan']==dict(role='strike',urgency='routine',altitude=2500,speed=180,station=165,metres=125000,points=8,path='detour')
print('Commander route summary and legacy flight lines passed')
