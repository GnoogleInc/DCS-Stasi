"""Synthetic geometry and optional actual checked-in Syria catalogue parity."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from syria_map import SyriaMap, load_syria

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

def site(i,owner,x,kind='outpost',airbase=None):
    return dict(id=i,name=str(i),kind=kind,owner=owner,x=x,z=0,radius=10,shape=0,vertices=[],airbase=airbase)

sites=[site(1,'blue',0,'airbase','Fixture'),site(2,'red',10),site(3,'neutral',20)]
edges=[[1,2,5,-1,5,1],[2,3,15,-1,15,1]]
m=SyriaMap(sites,edges)
state={'1':'blue','2':'red','3':'neutral'}
check(m.neighbours[2]==(1,3) and m.airbases['Fixture']==1)
check(m.frontier(state)==(('front',tuple(edges[0])),('neutral',tuple(edges[1]))))
check(m.frontier(dict(state,**{'2':'blue'}))==(('neutral',tuple(edges[1])),))
check(m.nearest(5,0).id==1 and m.nearest(19,0).id==3)
check(m.nearest(19,0,kind='airbase').id==1 and m.nearest(0,0,kind='oil') is None)
rejects(lambda:m.ownership({'1':'blue'}))
rejects(lambda:m.ownership(dict(state,**{'1':'red'})))
rejects(lambda:m.nearest(float('nan'),0))
rejects(lambda:SyriaMap(sites,edges+[[2,1,5,1,5,-1]]))
rejects(lambda:SyriaMap(sites,edges+[[1,4,0,0,1,1]]))
rejects(lambda:SyriaMap(sites+[sites[0]],edges))
sites[0]['x']=999;edges[0][2]=999
check(m.sites[1].x==0 and m.edges[0][2]==5)
if '--fixture-only' not in sys.argv:
    sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'rebuild'))
    import territory06, frontline21
    actual=load_syria()
    opening=territory06.opening()
    check(len(actual.sites)==201 and len(actual.airbases)==44 and len(actual.edges)==566)
    check(actual.neighbours[131]==(132,493,741,746,1968,1969))
    check(actual.nearest(actual.sites[131].x,actual.sites[131].z).id==131)
    for i,s in actual.sites.items(): check(s.opening==opening[str(i)])
    expected=tuple(('neutral' if 'neutral' in (opening[str(e[0])],opening[str(e[1])]) else 'front',tuple(e))
                   for e in frontline21.EDGES if opening[str(e[0])]!=opening[str(e[1])])
    check(actual.frontier(opening)==expected)
    seen={131};todo=[131]
    while todo:
        for n in actual.neighbours[todo.pop()]:
            if n not in seen: seen.add(n);todo.append(n)
    check(len(seen)==201)
print(f'{checks} Syria map assertions passed')
