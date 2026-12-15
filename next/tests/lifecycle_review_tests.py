"""Synthetic validated-shape checkpoints; no native operations."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from lifecycle_review import project,compare
from parking_candidate import prepare,SETUP,POLL,RESERVE
from copy import deepcopy

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def rejects(fn):
    try: fn()
    except ValueError: check(True)
    else: check(False)

base=dict(version=5,theatre='Syria',seconds=100,fleet='a:Su-25T|o:A-10A|l:MiG-21Bis',world={'stands':{'1':3,'2':4}},ground=[dict(id=1,recipe='fixture',site='131',alive=True,health=10000)])
a=project(base,'fixture')
check(a.aircraft[0].serial==1 and a.aircraft[0].saved_stand==3)
check(a.aircraft[1].state=='o' and a.aircraft[2].saved_stand is None)
check(compare(a,a)==())
new=deepcopy(base);new.update(seconds=200,fleet='o:Su-25T|a:A-10A|l:MiG-21Bis|a:F-15C');new['world']['stands']={'2':4};new['ground'][0]['health']=5000;new['ground'].append(dict(id=2,recipe='fixture',site='131',alive=True,health=10000))
b=project(new,'fixture')
changes=compare(a,b)
check([(x.category,x.identity,x.kind) for x in changes]==[('aircraft',1,'record_changed'),('aircraft',2,'record_changed'),('aircraft',4,'record_added'),('ground',1,'record_changed'),('ground',2,'record_added')])
check(changes[0].before.saved_stand==3 and changes[0].after.saved_stand is None)
check(changes[-2].after.health==5000)
new['ground'][0]['health']=10
check(b.ground[0].health==5000)
rejects(lambda:compare(b,a))
rejects(lambda:compare(a,project(base,'other')))
for fleet in ('a:Su-25T|a:A-10A','a:Other|o:A-10A|l:MiG-21Bis','a:Su-25T|o:A-10A|a:MiG-21Bis'):
    rejects(lambda:compare(a,project(dict(base,fleet=fleet),'fixture')))
rejects(lambda:compare(a,project(dict(base,ground=[]),'fixture')))
rejects(lambda:compare(a,project(dict(base,ground=[dict(base['ground'][0],recipe='changed')]),'fixture')))
dead=project(dict(base,ground=[dict(base['ground'][0],alive=False,health=0)]),'fixture')
rejects(lambda:compare(dead,a))
rejects(lambda:project(dict(base,ground=[dict(base['ground'][0],health=0)]),'fixture'))
rejects(lambda:project(dict(base,world={'stands':{'3':4}}),'fixture'))
rejects(lambda:project(dict(base,theatre='other'),'fixture'))
source=b'local landingTests={}\n'+SETUP+b'function fixture()\n'+POLL+RESERVE+b'end\n'
patched=prepare(source)
check(patched.count(b'now,campaignOffset+math.floor(now-started),')==2)
print(f'{checks} lifecycle assertions passed')
