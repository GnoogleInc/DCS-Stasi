"""Commander behaviour and Python -> generated Lua 5.1 -> Python receipts."""
import json
from pathlib import Path
import sys
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'rebuild'))
import enemy06, enemy07, enemy_counter18 as counters, enemy_upgrade16, strategy, territory06, enemy_qrf15
from manage04 import CONFIG

def reject(fn,*args):
    try:
        fn(*args)
    except ValueError:
        return
    raise AssertionError('Accepted invalid plan or receipt')

world=territory06.opening()
a,b,c,d=sorted(enemy06.AIRBASES,key=int)[:4]
state=enemy06.initial(dict(fleet='new',seconds=0),CONFIG)
def decide(t,s=state,w=world,regroup=0):
    p=strategy.decide(s,w,t,10000,regroup)
    strategy.validate(p,t)
    s['commander']=json.loads(json.dumps(p))
    return p

first=decide(0)
assert first['mode']=='expand' and first['site'] in territory06.NEUTRAL_FIELDS
assert decide(1)==first
paid=counters.procure(state,900,world,CONFIG,0)
assert paid['counterattacks']['900']['site']==first['site']
assert decide(900,paid)['reason']=='paid'
won=decide(1000,paid,{**world,first['site']:'red'})
assert won['history'][-1]['result']=='secured'
state['observations']={a:dict(seconds=30,losses=1)}
defence=decide(30)
assert defence['mode']=='defend' and defence['site']==a
assert len(decide(31)['events'])==1
state['intel']={b:dict(air=1,ground=0,airDefence=0,seconds=40,airframe='000000000000')}
assert decide(45)['site']==a
assert decide(46,regroup=646)['mode']=='recover'
assert decide(646)['history'][-1]['result']=='recovered'
assert decide(660,w={**world,a:'blue'})['mode']=='reclaim'
assert decide(661,w={**world,a:'blue'})['history'][-1]['result']=='lost'
reject(strategy.validate,dict(first,site='9999999'),0)
reject(strategy.validate,dict(first,review=True),0)
reject(strategy.validate,dict(first,events=[{}]),0)
reject(strategy.validate,dict(first,history=[{}]),0)
learn=dict(cash=100000,observations={})
for t,k in enumerate((a,b,a,b,a),1):
    learn['observations'][k]=dict(seconds=t*400,losses=t)
    p=decide(t*400,learn)
assert p['prediction']==b and p['confidence']==66
assert not decide(3000,learn)['prediction']
assert not decide(17000,learn)['events']
probe=dict(cash=100000)
for t in (10,710,1410):
    probe['intel']={b:dict(air=1,ground=0,airDefence=0,seconds=t)}
    p=decide(t,probe)
assert p['probe']==b
probe['observations']={a:dict(seconds=1420,losses=2)}
p=decide(1420,probe)
assert p['site']==a and p['probe']==b
assert enemy_qrf15.queue(probe,world,1420)[0]['site']==a
upgrade=enemy_upgrade16.procure(dict(probe,commander=dict(p,site=b)),1420,world,[a+':1',b+':1'],CONFIG,0)
assert b in upgrade['upgrades']
probe['observations'][b]=dict(seconds=1421,losses=1)
assert not decide(1421,probe)['probe']
rows={'900':dict(site=c,status='pending'),'1800':dict(site=d,status='pending')}
changed={**world,c:'blue',d:'blue'}
rows=counters.confirm(rows,'1800:a:1:1900:1',2000,changed)
assert counters.confirm(rows,'1800:a:1:1900:1',2000,changed)==rows
reject(counters.confirm,rows,'1800:a:1:1850:0',2000,changed)
reject(counters.confirm,rows,'1800:a:2:3000:0',2000,changed)
reject(counters.confirm,rows,'1800:a:3:1999:1',2000,changed)
print('Campaign goals, transition memory, probes, reinforcement, recovery and support receipts passed')

if len(sys.argv)>1:
    from lupa import lua51
    lua=lua51.LuaRuntime()
    runtime=Path(sys.argv[1]).read_text()
    lua.execute('''enemyAir={manifest={},grants={},states={},relocated={},next=0,profiles={},pendingSpawn={},flights={},requests={},assignments={},drones={}}
    StasiDebug={};territoryCapture={byId={}};debugSession=string.rep("e",32);ready=true;started=0;campaignOffset=0
    timer={getTime=function()return 2000 end}''')
    for k,s in strategy.SITES.items():
        lua.globals().territoryCapture.byId[int(k)]=lua.table_from(dict(id=int(k),kind=s['kind'],openingOwner=s['owner'],owner=changed[k],x=s['x'],z=s['z']))
    for name in ('enemy_counter','enemy_recon','enemy_upgrades','enemy_objectives'):
        lua.execute((root/f'rebuild/lua/{name}.lua').read_bytes())
    def section(start,stop):
        i=runtime.index(start)
        lua.execute(runtime[i:runtime.index(stop,i)])
    section('function enemyAir.currentPlan','function enemyAir.change')
    section('function enemyAir.guardStation','function enemyAir.launch(r,now')
    section('function enemyAir.coverage','function enemyAir.pickAircraft')
    section('function enemyAir.qrfCandidates','function enemyAir.retaskQrf')
    section('function enemyAir.strikeTarget','function enemyAir.modelRole')
    red=dict(state,counterattacks=rows,commander=dict(p,until=3000,review=2100),observations={a:dict(seconds=1990,losses=2)},intel={b:dict(air=1,ground=0,airDefence=0,seconds=1990)})
    wire=enemy07.manifest('e'*32,red,changed,seconds=2000,commitment={'advancedFighters':5}).decode().split('|',1)[1]
    accept=lua.globals().StasiDebug.enemyAircraft
    assert accept('e'*32,wire)=='accepted'
    assert accept('e'*32,wire+'x')=='invalid'
    lua.globals().a=int(a);lua.globals().b=int(b);lua.globals().c=int(c);lua.globals().d=int(d)
    lua.execute('''
    assert(enemyAir.currentPlan(2000).site==a and not enemyAir.currentPlan(3000))
    function distance(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end
    local home=territoryCapture.byId[a]
    assert(not enemyAir.guardStation(2000,home))
    enemyAir.flights={patrol={base=b,capSite=b}}
    assert(enemyAir.guardStation(2000,home).id==a)
    enemyAir.localDefence[a]=1999
    assert(not enemyAir.guardStation(2000,home))
    enemyAir.localDefence[a]=nil
    enemyAir.flights={}
    assert(enemyAir.counterWire()=="1800:a:1:1900:1")
    assert(enemyAir.qrfCandidates(2000)[1].site==a)
    enemyAir.qrfServed={};enemyAir.qrfCooldown={};enemyAir.localAlerts={}
    enemyAir.flights={dummy={qrf=b}}
    assert(not enemyAir.pickQrf(2000,nil,b))
    enemyAir.flights={}
    assert(enemyAir.pickQrf(2000,nil,b))
    enemyAir.manifest={u={model="UAV",base=a,status="a"}};enemyAir.drones.UAV=true
    local req=enemyAir.counterRequests["1800"]
    assert(enemyAir.counterStage("1800",req,2000)=="awaiting-recon")
    enemyAir.reconObservedVisit[d]=1950
    assert(enemyAir.counterStage("1800",req,2000)=="ready")
    enemyAir.counterRequests["900"].hold=true
    enemyAir.intel[d]={ground=2,air=0,airDefence=0,seconds=2250,groundGroup="test",groundGroupId=9}
    enemyAir.strikeServed={};enemyAir.strikeCooldown={};coalition={side={BLUE=2}}
    Group={getByName=function()return {isExist=function()return true end,getID=function()return 9 end,getCoalition=function()return 2 end}end}
    assert(enemyAir.strikeTarget(2260).operationId=="1800")
    enemyAir.localDefence[d]=2251
    assert(not enemyAir.strikeTarget(2260))
    ''')
    print('Generated mission accepted the host manifest, held a threat and supported the second paid objective')
