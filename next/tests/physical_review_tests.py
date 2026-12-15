"""Physical projections using synthetic host frames, no DCS required."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from physical_review import fleet_view,census_view,saved_inventory
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

S='a'*32
frame=dict(release='06a30',status='recent',native=True,hq='Rayak',elapsed=10,stock={'A-10A':4,'Su-25T':2},available=6,occupied=3,parked=4,held=1,lost=2)
f=fleet_view(frame,'06a30')
check(f.available==6 and f.available_not_displayed==2 and f.parked==4)
check(f.occupied==3 and f.held==1 and f.lost==2)
frame['stock']['A-10A']=5
check(dict(f.stock)['A-10A']==4)
rejects(lambda:fleet_view(frame,'06a30'))
frame['stock']['A-10A']=4
rejects(lambda:fleet_view(dict(frame,parked=7),'06a30'))
rejects(lambda:fleet_view(dict(frame,elapsed=float('nan')),'06a30'))
check(fleet_view(dict(frame,status='stale'),'06a30') is None)
check(fleet_view(frame,'wrong') is None)

def unit(name,ident,side=2,category='ground'):
    return dict(side=side,category=category,group='fixture',name=name,type='fixture',x=0,z=0,health=10000,id=ident,refund=0,repair=0)
rows=[unit('one',1),unit('two',2),unit('two-copy',2),unit('red',0,1),unit('plane',0,2,'plane'),unit('inactive',4)]
def parser(lines,session,elapsed,fog):
    check(session==S and elapsed==10)
    return dict(seconds=9,limited=True,units=rows)
c=census_view([],S,10,parser=parser)
check(c.limited and c.fog and len(c.objects)==5)
check(all(u.side!=1 for u in c.objects))
check(len(census_view([],S,10,fog=False,parser=parser).objects)==6)
records=[dict(id=1,alive=True),dict(id=2,alive=True),dict(id=3,alive=True),dict(id=4,alive=False),dict(id=5,alive=False)]
check([r[1] for r in c.ground_matches(records)]==['observed','ambiguous','not_observed','conflict','saved_inactive'])
rows[0]['health']=1
check(c.objects[0].health==10000)
rejects(lambda:c.ground_matches([records[0],records[0]]))
check(census_view([],S,10,parser=lambda *_:None) is None)
rejects(lambda:census_view([],S,10,parser=lambda *_:dict(seconds=100,limited=False,units=[])))
rejects(lambda:census_view([],S,10,parser=lambda *_:dict(seconds=9,limited=False,units=[rows[0],rows[0]])))
rejects(lambda:census_view([],S,10,parser=lambda *_:dict(seconds=9,limited=False,units=[unit('bad',1,1)])))
rejects(lambda:census_view([b'x'*4097],S,10,parser=parser))
rejects(lambda:census_view([],S,True,parser=parser))
from threading import Lock
from types import SimpleNamespace
owners={'131':'blue','132':'blue','133':'red'}
view=dict(seconds=9,fleet={'A-10A':3},ammo={'test':10},airbaseAmmo={'132':{'test':5}},ground=[dict(id=1,alive=True,health=10000)],territory=owners.copy())
bridge=SimpleNamespace(lock=Lock(),session=S,campaign=SimpleNamespace(session=S,inventory_view=view),economy_view=(S,{},[],9),territory_view=(S,owners))
saved=saved_inventory(bridge,S)
check(saved.available==(('A-10A',3),) and saved.hq_ammo==(('test',10),))
check(saved.secondary_ammo==(('132',(('test',5),)),) and saved.ground==((1,True,10000),))
view['ammo']['test']=99
check(saved.hq_ammo==(('test',10),))
view['seconds']=8
check(saved_inventory(bridge,S) is None)
view['seconds']=9
bridge.campaign.session='b'*32
check(saved_inventory(bridge,S) is None)
bridge.campaign.session=S
view['airbaseAmmo']['133']={}
rejects(lambda:saved_inventory(bridge,S))
del view['airbaseAmmo']['133']
view['ground'][0]['health']=0
rejects(lambda:saved_inventory(bridge,S))
print(f'{checks} physical review assertions passed')
