"""Independent game evidence, persistent risk and reaction posture."""
import sys,re
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_intel13 as intel
import enemy_regions25 as regions
import enemy_qrf15 as qrf
import enemy07
import territory06
territory=territory06.opening()
site=next(k for k,v in territory.items() if v=='red')
source=intel.SURFACE_SOURCE
def report(prior,at,air,ground,defence):
    return intel.merge(prior,f'{site}:{source}:{at}:{air}:{ground}:{defence}',[],at)
r=report({},100,0,4,2)
r=report(r,230,1,0,0)
assert intel.fresh(r,230)[site]['airDefence']==2
assert intel.fresh(r,230)[site]['ground']==4
assert intel.summary(r,230)[0]['airDefenceAge']==130
assert qrf.queue({'intel':r},territory,230)[0]['posture']=='sustained'
assert qrf.wire(qrf.queue({'intel':r},territory,230)).endswith(':s')
r=report(r,300,0,1,0)
assert qrf.queue({'intel':r},territory,300)[0]['seconds']==230
assert intel.fresh(r,1900)[site]['airDefence']==0
w=enemy07.manifest('a'*32,{'intel':r},territory,seconds=300,commitment={'advancedFighters':25}).decode()
assert w.endswith(f'~none~25:{site}:100'),w
assert re.fullmatch(r'[a-zA-Z0-9 _/%.:|~\-]+',w)
assert regions.pressure({'intel':r},300)[regions.region(site)]['posture']=='sustained'
assert not regions.pressure({'intel':r},1200)
# Old rows are accepted and conservatively seed independent evidence.
old={site:dict(airframe=source,seconds=10,air=0,ground=2,airDefence=1)}
assert intel.fresh(old,11)[site]['airDefence']==1
print('Persistent game threat memory and regional posture verified')
