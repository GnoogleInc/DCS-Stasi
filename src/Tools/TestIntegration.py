"""Shared defaults, file I/O and restored economy regression."""
import copy,json,sys,tempfile,zipfile
from pathlib import Path
from BuildStaticData import run_lua,cut
from BuildSharedData import generate
root=Path(__file__).resolve().parents[1];mission=root/'Antistasi_Syria_031x.miz'
with zipfile.ZipFile(mission) as z:s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
shared=(root/'Tools/SharedRuntime.lua').read_text();assert shared in s
assert generate(mission)==json.loads((root/'Commander/CampaignDefaults.json').read_text())
with tempfile.TemporaryDirectory() as d:
    p=(Path(d)/'state').as_posix()
    print(run_lua(shared+'\nlocal p='+json.dumps(p)+'''\nassert(AS_SHARED.write(p,'hello'));assert(AS_SHARED.read(p,5)=='hello');assert(not AS_SHARED.read(p,4));assert(not AS_SHARED.read(p..'missing',5));assert(not AS_SHARED.write(p..'/missing','x'));local r='PASS: shared real-disk write/readback, bounded reads and errors';if arg then io.write(r)end;return r'''))
sys.path.insert(0,str(root/'Commander'));import CommanderServer as C
with tempfile.TemporaryDirectory() as d:
    C.SAVES=Path(d);C.INBOX=C.SAVES/'Orders';C.INBOX.mkdir();session='a'*32
    catalog=copy.deepcopy(C.CONFIG['catalog']);catalog['truck']['price']=12345
    market=copy.deepcopy(catalog);market['w999']={'kind':'weapon','item':'test','label':'test','mass':100,'price':777}
    prices={'Su-25T':42000};exports={'truck':100}
    C.read_snapshot=lambda:({'antistasi':{'campaign':session,'cash':100000,'hq':'Rayak','commandVersion':11,'orders':{}},'zones':{'Rayak':{'side':2,'zone_type':'AIRBASE','airbase_name':'Rayak'}},'economy':{'catalog':catalog,'aircraft_prices':prices,'export_prices':exports,'cash_reserve':1000},'catalog':market},'')
    state=C.snapshot();assert state['prices']==prices and state['exportPrices']==exports and state['buffer']==1000 and state['catalog']['truck']['price']==12345
    C.queue_order('truck',2,campaign=session);assert C.snapshot()['reservedCash']==24690
    try:C.queue_order('w999',1,campaign=session)
    except ValueError:pass
    else:raise AssertionError('Dynamic SKU cannot be sent as legacy single item')
    C.queue_order('Mixed cargo',0,action='freight',origin='Rayak',basket={'w999':2},transport='C-130',campaign=session)
    assert C.snapshot()['reservedCash']==24690+1554
    print('PASS: saved prices, reserve, live catalogue, pending cash and dynamic freight match authoritative mission data')
