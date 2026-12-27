"""Check C++ campaign decisions against the Python implementation."""
from pathlib import Path
import math
import random
import sys
import timeit
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import native_campaign as native
import economy05 as economy
import enemy_counter18 as ops
import enemy_regions25 as regions
import enemy06, commander03, strategy, territory06

native.prepare(print)
assert native.lib and native.lib.campaign_abi()==2
rng=random.Random(95)
keys=sorted(regions.SITES,key=int)
bases=[k for k in keys if regions.SITES[k]['kind']=='airbase']

def compare(fn,*args):
    actual=fn(*args)
    with patch.object(native,'lib',None):
        expected=fn(*args)
    assert actual==expected,(actual,expected)
    return actual

for i in range(100):
    kinds=rng.choices(territory06.KINDS,k=i*2)
    rate=compare(economy.territory_yield,kinds,101)['rate']
    compare(economy.income,dict(carry=rng.randrange(600),earned=i),0,rng.randrange(1000000),rate)
    owned=set(rng.sample(keys,i))
    activity={regions.region(k):rng.random()*100 for k in keys}
    scores=regions.frontier_scores(keys,owned,activity)
    with patch.object(native,'lib',None):
        reference=regions.frontier_scores(keys,owned,activity)
    assert scores.keys()==reference.keys()
    assert all(math.isclose(scores[k],reference[k],rel_tol=0,abs_tol=1e-12) for k in scores)
    active=[dict(base=rng.choice(bases),role=rng.choice(['fighter','recon',None])) for _ in range(i*3)]
    compare(regions.choose_base,bases[::-1],active,activity,'fighter')

for n in (0,1,8,9,201):
    compare(economy.territory_yield,['factory']*n,100)
for delay in (0,1,599,600,601,10**9,10**24):
    compare(economy.income,dict(carry=0,earned=5),0,delay,9876)
assert regions.choose_base(bases[::-1],[],{},None)==min(bases,key=int)
positions=native.Geography({str(i):dict(x=x,z=0) for i,x in enumerate([0,16000,100000,100001])})
assert positions.frontier({'1','2','3'},{'0'},lambda k:20)=={'1':19.8,'2':0.0}

site=min(ops.ELIGIBLE,key=int)
for result in (None,'won','inconclusive','cancelled'):
    for age in (0,1799,1800,2699,2700,3599,3600,7199,7200):
        r=dict(site=site,status='pending')
        if result:
            r.update(status='spent',outcome=result,resolvedAt=1)
        ready,_=compare(ops.history,{'1':r},1+age)
        assert (site in ready)==bool(result and age>=(2700 if result=='inconclusive' else 1800))

owners=territory06.opening()
config=commander03.CONFIG
state=enemy06.initial(dict(fleet='new',seconds=0),config)
state['commander']=compare(strategy.decide,state,owners,0,62500)
order=compare(ops.procure,state,1,owners,config,25)
assert order['counterattacks']['1']['site']==state['commander']['site']
print('Opening decisions, operation history, economy, frontier and base allocation passed')
if '--bench' in sys.argv:
    owned={k for k in keys if owners[k]=='red'}
    for fn,args in [(regions.frontier_scores,(territory06.NEUTRAL_FIELDS,owned,activity)),
                    (regions.choose_base,(bases,active,activity,'fighter'))]:
        def measure():
            return min(timeit.repeat(lambda:fn(*args),repeat=3,number=20))*50
        cpp=measure()
        with patch.object(native,'lib',None):
            py=measure()
        print(f'{fn.__name__} per call in ms, C++ {cpp:.3f}, Python {py:.3f}')
