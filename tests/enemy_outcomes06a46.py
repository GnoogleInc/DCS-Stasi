"""Saved game outcomes: migration, idempotence, assessment and result clocks."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy07 as flights
import enemy_counter18 as ground
import territory06
session='a'*32
rows=[dict(at=42)]
old=dict(session='b'*32,seen={'42:recon':[2,0,0,0,1]},totals={'42:recon':[2,0,0,0,1]})
flights.validate_outcomes(old,rows)
wire='42:recon:1:0:0:0:0:1:1'
out=flights.merge_outcomes(old,wire,session,rows)
assert out['totals']['42:recon']==[3,0,0,0,1,1,1]
assert flights.merge_outcomes(out,wire,session,rows)==out
assert flights.outcome_summary(out)['recon']['assessedDuty']==1
assert flights.duty_penalty([[2,0,0,0,0]])==0
assert flights.duty_penalty([[2,0,0,0,0,2,2]])==0
assert 0<flights.duty_penalty([[2,0,0,0,0,0,2]])<.8
for invalid in ('42:recon:1:0:0:0:0:2:2','42:recon:2:0:0:0:0:2:3','42:recon:1:0:0:0:0:0:1'):
    try: flights.merge_outcomes(out,invalid,session,rows)
    except ValueError: pass
    else: raise AssertionError(invalid)
# Preserve resolution clock across repeated checkpoint or rehost.
territory=territory06.opening()
site=next(k for k in ground.ELIGIBLE if territory[k]=='red')
territory[site]='blue'
paid={'900':dict(site=site,status='pending')}
paid=ground.confirm(paid,'900',1000,territory)
failed=ground.confirm(paid,'900:u',2700,territory)
assert failed['900']['resolvedAt']==2700
assert ground.confirm(failed,'900:u',2800,territory)==failed
state=dict(cash=250000,observations={site:dict(seconds=3700,losses=1)},counterattacks=failed)
# No retry immediately after the delayed outcome, even though payment is old.
assert all(r['site']!=site for i,r in ground.procure(state,3700,territory,dict(starting_cash=250000),25)['counterattacks'].items() if i!='900')
later=ground.procure(state,5400,territory,dict(starting_cash=250000),25)
assert later['counterattacks']['5400']['site']==site
won=ground.confirm(failed,'900:w',2800,dict(territory,**{site:'red'}))
assert won['900']['resolvedAt']==2800 and ground.outcome_summary(won)['won']==1
print('Game receipt migration, delta validation, reliability and resolution-based retries passed')
