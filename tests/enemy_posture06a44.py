"""Game posture changes neutral purchases without altering their existing price."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_regions25 as regions
import enemy_counter18 as counter
import territory06
territory=territory06.opening()
red=[k for k,v in territory.items() if v=='red']
now=1800
floor=62500
config=dict(starting_cash=250000,cash_reserve=0)
quiet=dict(cash=250000,observations={})
assert regions.strategic_posture(quiet,now,floor)['mode']=='expansion'
busy=dict(quiet,observations={k:dict(seconds=now,losses=1) for k in red[:2]})
assert regions.strategic_posture(busy,now,floor)['mode']=='defensive'
assert counter.procure(busy,now,territory,config,25)==busy
low=dict(busy,cash=floor+15000)
assert regions.strategic_posture(low,now,floor)['mode']=='recovery'
assert counter.procure(low,now,territory,config,25)==low
assert regions.strategic_posture(busy,now+1800,floor)['mode']=='expansion'
# Verified eligible recapture is still allowed during defensive posture.
site=next(k for k in red if k in counter.ELIGIBLE)
changed=dict(territory,**{site:'blue'})
busy['observations'][site]=dict(seconds=now,losses=1)
paid=counter.procure(busy,now,changed,config,25)
assert paid['counterattacks'][str(now)]['site']==site
assert paid['cash']==busy['cash']-counter.COST
print('Strategic posture, expiry, reserve guard and recapture exception passed')
