"""Offline checks for 031x patch. Uses the bundled mission and temporary files."""
import json,sys,tempfile,zipfile
from pathlib import Path
from unittest.mock import patch
from BuildStaticData import cut,run_lua
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'Commander'))
import CommanderServer as C, HostStatus as H

with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
print(run_lua("""
local job={status='held',target='New destination',id='job'}
local A={state={hq='Home',haulers={truck={}},orders={},cash=500},running={truck=job}}
local menu={}
local request
function A.runOrder(o,q) request=q end
local mc={addSubMenuForGroup=function()menu={} end,removeItemForGroup=function()end,
addCommandForGroup=function(_,label,_,callback)menu[label]=callback end}
trigger={action={outTextForGroup=function()end}}
"""+cut(s,'local function keys(t)','local attached={}')+"""
attach(1)
menu.Trucks()
menu['truck en route']()
menu.resume()
menu['Confirm resume truck']()
assert(request.target==job.target and request.job=='job')
job.status='waiting';job.repeatRoute=true
menu.Trucks();menu['truck en route']()
assert(menu.stop_route and not menu.recall)
local result='PASS: F10 held truck resumes to actual target and waiting routes only offer valid actions'
if arg then io.write(result) end;return result
"""))
print(run_lua("""
local A={state={moving='id',hq='Home'},config={catalog={}}}
"""+cut(s,'function A.freight(o,q)','-- A write may mutate')+cut(s,'function A.runOrder(o,q,roadOK)','function A.updateCampaign')+"""
local o={status='rejected'}
A.runOrder(o,{sku='truck',quantity=1})
assert(o.reason=='HQ move in progress')
A.runOrder(o,{action='freight',transport='C-130',basket='truck=1;',origin='Home'})
assert(o.action=='freight' and o.status=='rejected')
local result='PASS: moving HQ blocks both cargo paths in mission'
if arg then io.write(result)end;return result
"""))
with tempfile.TemporaryDirectory() as tmp:
    C.SAVES=Path(tmp);C.INBOX=C.SAVES/'Orders';C.INBOX.mkdir()
    sid='a'*32
    site={'side':2,'zone_type':'AIRBASE','airbase_name':'Field'}
    frame={'antistasi':{'campaign':sid,'cash':100000,'hq':'Home','commandVersion':11,'orders':{}},
           'zones':{'Home':site,'Other':site},'economy':{'catalog':{'truck':dict(C.CONFIG['catalog']['truck'],price=457)}}}
    C.read_snapshot=lambda:(frame,'')
    def send(action):
        return C.queue_order('truck',1,action=action,campaign=sid,origin='Home',target='Other',basket={'truck':1},transport='C-130')
    def rejected(action):
        try:send(action)
        except ValueError:return
        raise AssertionError(action)
    for first,second in [('move','freight'),('freight','move'),('move',None),(None,'move')]:
        oid=send(first);rejected(second)
        if first!='move':assert C.snapshot()['reservedCash']==457
        (C.INBOX/(oid+'.json')).unlink()
    with patch.object(C.os,'replace',side_effect=OSError('locked')):
        try:send('freight')
        except OSError:pass
        else:raise AssertionError('Expected failed publish')
    assert not list(C.INBOX.iterdir())
    frame['antistasi']['orders']['x']={'action':'export','status':'queued','id':'x'}
    rejected('move')
    print('PASS: order conflicts in both directions, fallback pricing, failed publish cleanup, queued pickup')
    logs=C.SAVES/'Logs';logs.mkdir();log=logs/'dcs.log'
    beat=b'AS30LIVE|60|123|1|9\n'
    log.write_bytes(b'x'*(4*1024*1024)+b'\n'+beat)
    r=H.Reader(C.SAVES);r.poll();r.poll();assert H.health() is None
    with log.open('ab') as f:f.write(b'[AS31I] test\n'+beat)
    r.poll();assert H.health()['cash']==123 and H.detail=='test'
    log.write_bytes(b'new log\n');r.poll()
    assert H.health() is None and not H.registered and H.detail!='test'
    print('PASS: historical log chunks ignored, appended heartbeat detected, rotated log clears diagnostics')
