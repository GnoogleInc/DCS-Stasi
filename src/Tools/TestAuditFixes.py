"""Targeted regressions for 0.31v audit, with strict DCS search mocks and real pending files."""
from pathlib import Path
import os, sys, json, tempfile, time, zipfile
from BuildStaticData import cut,run_lua
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
print(run_lua('''utils={tableContains=function(t,v) for _,x in pairs(t)do if x==v then return true end end return false end};ZoneHandler={}
Object={Category={UNIT=1,STATIC=3}};local objects={};local lastVolume
world={VolumeType={SPHERE=1},searchObjects=function(c,v,cb) lastVolume=v;for _,o in ipairs(objects)do if cb(o)~=true then break end end end}
AS_TRACE={call=function(_,f,...)return f(...)end};land={getHeight=function(p)return 42 end}
mist={utils={get2DDist=function(a,b)return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)end}}
local function obj(n,side,alive,x)
 return {getName=function()return n end,isExist=function()return alive end,isActive=function()return true end,getCoalition=function()return side end,getPoint=function()return {x=x,y=42,z=0} end,getLife=function()return 100 end}
end
local zone={zone={point={x=0,y=42,z=0},radius=100},calcVolume=function()return {}end,isCircle=function()return true end}
'''+cut(s,'function utils.getUnitsInZoneObj','---@param friendly_coalition')+cut(s,'    function ZoneHandler:isPointClearOfUnits','    --- Adds Capture Helicopters')+'''
objects={obj('dead',1,false,0),obj('blue',2,true,0),obj('red1',1,true,10),obj('outside',1,true,200),obj('red2',1,true,15)}
assert(#utils.getUnitsInZoneObj(zone,1)==2)
assert(#utils.getStaticsInZoneObj(zone,{'blue','red1'})==1)
assert(not ZoneHandler:isPointClearOfUnits({x=9,y=8},20))
assert(lastVolume.params.point.x==9 and lastVolume.params.point.z==8 and lastVolume.params.point.y==42)
objects={};assert(ZoneHandler:isPointClearOfUnits({x=9,y=5,z=8},20));assert(lastVolume.params.point.y==5)
assert(not ZoneHandler:isPointClearOfUnits(nil,20) and not ZoneHandler:isPointClearOfUnits({x=9,y=8},0))
local result='PASS: search enumeration continues after irrelevant objects; coalition and static exclusion filters; valid vec3 clearance and malformed-input rejection.'
if arg then io.write(result) end;return result
'''))
print(run_lua('''local A={ready=true,state={orders={}}};local bridgeSession='session';local executions=0
function A.runOrder(o,q) executions=executions+1;o.status='queued';assert(q.sku=='truck')end
'''+cut(s,'local accepted={freight=true','local function journal(now)')+'''
local function run(wire,n) return A.commanderOrder('session',string.format('%032x',n),wire) end
local valid='sku=747275636b;quantity=31;'
assert(run(valid,1)=='recorded' and executions==1);assert(run(valid,1)=='recorded' and executions==1)
for i,w in ipairs({valid..'garbage',valid..'sku=61;',valid..'unknown=61;','sku=747275636;quantity=31;',valid..'quantity=32;','sku=747275636b;quantity=3430303031;action=66726569676874;'})do assert(run(w,i+1)=='invalid')end
assert(executions==1)
local result='PASS: valid command, idempotent acknowledgement, malformed/duplicate/unknown/odd-hex and excessive quantity rejection.'
if arg then io.write(result)end;return result
'''))
print(run_lua('''local A={config={catalog={weapon={kind='weapon',item='w',price=100,label='W'}}},state={parts={}}};local quantity=0;local refund=0
local w={getItemCount=function()return quantity end,addItem=function(_,item,n)quantity=quantity+math.min(n,2)end};local function warehouse()return w end
function A.post(n) refund=refund+n end
AS_TRACE={method=function(_,o,k,...)return o[k](o,...)end}
'''+cut(s,'function A.unload(o,w)','local function persist()')+'''
local o={sku='weapon',quantity=5,cost=500,id='x'};assert(A.applyDelivery(o));assert(quantity==2 and refund==300 and o.lines[1].received==2)
assert(A.applyDelivery(o));assert(quantity==2 and refund==300);o.credited=true;assert(not A.applyDelivery(o))
local result='PASS: single-item partial delivery credits actual stock, refunds missing quantity and never repeats completed line.'
if arg then io.write(result)end;return result
'''))
sys.path.insert(0,str(root/'Commander'));import CommanderServer as C
with tempfile.TemporaryDirectory() as d:
    C.SAVES=Path(d);C.INBOX=C.SAVES/'Orders';C.INBOX.mkdir();session='a'*32
    def frame(active=True,orders=None):
        return {'antistasi':{'campaign':session,'orders':orders or {},'cash':250000},'groundStreaming':{'groups':5,'dormant':10},'loading':not active},''
    C.read_snapshot=lambda:frame()
    def request(id,campaign=session,server=C.SERVER):
        p=C.INBOX/(id+'.json');p.write_text(json.dumps({'sku':'truck','quantity':1,'campaign':campaign,'server':server}));os.utime(p,(time.time()-600,)*2);return p
    p=request('1'*32);stale=request('2'*32,'b'*32);same_session_old_server=request('3'*32,server='wrong')
    C.read_snapshot=lambda:({'status':'offline'},'offline');C.snapshot();assert p.exists() and stale.exists() and same_session_old_server.exists()
    C.read_snapshot=lambda:frame();data=C.snapshot();assert p.exists() and data['reservedCash']==6000 and data['groundStreaming']['dormant']==10
    assert not stale.exists() and not same_session_old_server.exists() and len(list((C.INBOX/'PreviousSessions').glob('*.json')))==2
    C.read_snapshot=lambda:frame(orders={'1'*32:{'id':'1'*32,'status':'queued'}});C.snapshot();assert not p.exists()
print('PASS: pending order survives offline/paused interval; cash reservation retained; stale sessions archived; acknowledged order removed; streaming statistics exposed.')
