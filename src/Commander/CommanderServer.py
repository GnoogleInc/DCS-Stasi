"""Local-only commander UI for the Antistasi foundation. Python 3.9+, stdlib."""
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
import HostStatus
import shutil
import time, math
import re, json, uuid, secrets, os, webbrowser, argparse, threading
ROOT=Path(__file__).resolve().parent
# Reference-only game compatibility: join by exact DCS warehouse identity,
# never by session-dependent wN SKU or fuzzy name at runtime.
WEAPON_COMPATIBILITY=json.loads((ROOT/'WeaponCompatibility.json').read_text(encoding='utf-8'))
def compatible_weapons(catalog):
    by_item={}
    for sku,c in catalog.items():
        if isinstance(c,dict) and c.get('kind')=='weapon' and isinstance(c.get('item'),str):
            by_item.setdefault(c['item'],[]).append(sku)
    # No duplicates or guessed substitutes for ambiguous catalogue records.
    items={}
    for item,meta in WEAPON_COMPATIBILITY['items'].items():
        skus=by_item.get(item,[])
        if len(skus)==1:
            items[item]={'sku':skus[0],**meta}
    return {'aircraft':{a:[items[i]['sku'] for i in ids if i in items] for a,ids in WEAPON_COMPATIBILITY['aircraft'].items()},
            'items':{v['sku']:{'label':v['label'],'family':v['family']} for v in items.values()},
            'source':WEAPON_COMPATIBILITY['source']}
SAVES=ROOT/'Runtime'
INBOX=SAVES/'Orders'
# Generated from the packaged mission by Tools/BuildSharedData.py.
CONFIG=json.loads((ROOT/'CampaignDefaults.json').read_text(encoding='utf-8'))\nGROUND_CATALOGUE=json.loads((ROOT/'GroundCatalogue.json').read_text(encoding='utf-8'))
SERVER=secrets.token_hex(16)
BEAT=0
BEAT_LOCK=threading.Lock()
def install(profile):
    global SAVES,INBOX
    SAVES=profile/'AntistasiCommander031i';INBOX=SAVES/'Orders';INBOX.mkdir(parents=True,exist_ok=True)
    hook=profile/'Scripts'/'Hooks'/'AntistasiCommander.lua'
    if hook.is_file() and hook.read_bytes().startswith(b'-- Antistasi Syria '):hook.rename(hook.with_name('AntistasiCommander.lua.disabled-'+uuid.uuid4().hex))
    publish_heartbeat()
    print('Host profile',profile,flush=True)
def publish_heartbeat():
    global BEAT
    with BEAT_LOCK:
        BEAT+=1;tmp=SAVES/'online.tmp';tmp.write_text(f'{SERVER}:{BEAT}',encoding='ascii');os.replace(tmp,SAVES/'online')
def select_profile():
    home=Path.home()/'Saved Games'
    if os.name=='nt':
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER,r'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') as k:
                home=Path(os.path.expandvars(winreg.QueryValueEx(k,'{4C5C32FF-BB9D-43B0-BF94-42E64864E4C7}')[0]))
        except OSError: pass
    choices=sorted(p for p in home.glob('DCS*') if p.is_dir() and ((p/'Config').exists() or (p/'Logs').exists()))
    if home/'DCS' in choices:return home/'DCS'
    if len(choices)==1: return choices[0]
    for i,p in enumerate(choices,1): print(i,p)
    value=input('Enter the number of the host profile or paste its Saved Games folder path: ').strip().strip('"')
    if value.isdigit() and 1<=int(value)<=len(choices): return choices[int(value)-1]
    if value and Path(value).is_dir():return Path(value)
    raise ValueError('No valid host profile selected.')
TOKEN=secrets.token_urlsafe(32)
LOCK=threading.RLock()

def object_map(x): return x if isinstance(x,dict) else {}
# At most two cached decoded frames. Nested data is read-only inside the host.
# Byte equality, not timestamps, is the cache key; all liveness checks still run.
_FRAME_CACHE={}
_FRAME_CACHE_LOCK=threading.Lock()
def decode_frame(slot,body):
    with _FRAME_CACHE_LOCK:
        entry=_FRAME_CACHE.get(slot)
        if entry is None or entry[0]!=body:
            entry=(body,json.loads(body))
            _FRAME_CACHE[slot]=entry
        data=entry[1]
        if not isinstance(data,dict):raise ValueError('invalid frame object')
        return data.copy()

def read_snapshot():
    now=time.time();frames=[];errors=[]
    try:
        session=(SAVES/'session.txt').read_text(encoding='ascii').strip()
        if not re.fullmatch('[a-f0-9]{32}',session):raise ValueError('invalid session')
    except (OSError,ValueError) as e:return {'status':'Waiting for mission session: '+str(e)},'offline'
    for i in range(2):
        try:
            with (SAVES/f'state{i}.frame').open('rb') as f:
                age=now-os.fstat(f.fileno()).st_mtime
                if not -2<=age<8:raise ValueError('stale frame')
                body,tail=f.read(16777400).rsplit(b'\nAS31|',1)
            marker=re.fullmatch(rb'([a-f0-9]{32})\|(\d+)\|(\d+)\n',tail)
            if not marker or marker[1].decode()!=session or int(marker[3])!=len(body):raise ValueError('incomplete/wrong session frame')
            data=decode_frame(i,body)
            if data.get('direct')!=31 or data.get('bridge')!=30 or data.get('server')!=SERVER or data['antistasi']['campaign']!=session:raise ValueError('wrong session/server')
            if not data.get('loading') and (data['antistasi'].get('commandVersion')!=11 or not isinstance(data['antistasi'].get('orders'),dict)):raise ValueError('schema mismatch')
            data['age']=max(0,int(age));frames.append((int(marker[2]),data))
        except (OSError,ValueError,TypeError,AttributeError,KeyError) as e:errors.append(str(e))
    try:
        if (SAVES/'session.txt').read_text(encoding='ascii').strip()!=session:raise ValueError('session changed')
    except (OSError,ValueError):return {'status':'Session changing'},'offline'
    if not frames:return {'status':'No valid direct snapshot: '+'; '.join(errors)},'offline'
    data=max(frames,key=lambda x:x[0])[1]
    if not data.get('active'):return {'status':'Waiting for two-way heartbeat'},'offline'
    data.setdefault('status','Live via direct files');return data,''
def pending_request(q,a,id):
    if not isinstance(q,dict) or not isinstance(q.get('sku'),str) or type(q.get('quantity')) is not int: return False
    if not 0<=q['quantity']<=(40000 if q.get('action')=='freight' else 100) or not re.fullmatch('[0-9a-f]{32}',id): return False
    if not isinstance(q.get('action',''),str): return False
    if q.get('action')=='freight' and (type(q.get('cost')) is not int or q['cost']<0): return False
    return bool(a.get('campaign')) and q.get('campaign')==a.get('campaign') and q.get('server')==SERVER

def snapshot():
    # Serialise inbox cleanup with validation and publication of new requests.
    with LOCK:
        return _snapshot()

def _snapshot():
    raw,suffix=read_snapshot(); a=object_map(raw.get('antistasi')); orders=object_map(a.get('orders')).copy()
    pending=[]
    for p in INBOX.glob('*.json'):
        if not re.fullmatch('[a-f0-9]{32}',p.stem):continue
        try:
            if p.stem in orders:
                p.unlink(missing_ok=True)
                continue
            q=json.loads(p.read_text(encoding='utf-8-sig'))
            if pending_request(q,a,p.stem):
                pending.append(dict(q,id=p.stem,status='awaiting_mission'))
            elif not suffix and a.get('campaign') and isinstance(q,dict) and (q.get('campaign')!=a['campaign'] or q.get('server')!=SERVER):
                # An old session can never execute this order. Preserve it for diagnosis.
                archive=INBOX/'PreviousSessions';archive.mkdir(exist_ok=True)
                os.replace(p,archive/(p.stem+'-'+uuid.uuid4().hex+'.json'))
        except (OSError,ValueError,TypeError): continue
    z=object_map(raw.get('zones')); zones=[{'name':k,'side':v.get('side'),'level':v.get('level'),'airbase':v.get('airbase_name'),'point':v.get('map_point'),'shape':v.get('shape'),'radius':v.get('radius'),'vertices':v.get('vertices') if isinstance(v.get('vertices'),list) else [] ,'zone_type':v.get('zone_type')} for k,v in z.items() if isinstance(v,dict)]
    hq=a.get('hq'); home=next((v['airbase'] for v in zones if v['name']==hq),None)
    wh=object_map(raw.get('warehouses'))
    assets=[dict(x,point={'x':x.get('x'),'z':x.get('z')} if isinstance(x.get('x'),(int,float)) and isinstance(x.get('z'),(int,float)) else None) for x in (raw.get('placed_assets') or []) if isinstance(x,dict) and x.get('coalition')==2] if isinstance(raw.get('placed_assets'),list) else []
    placement_map=raw.get('placementMap') if isinstance(raw.get('placementMap'),list) else []
    destinations=sorted(k for k,v in z.items() if isinstance(v,dict) and v.get('side')==2 and v.get('zone_type')=='AIRBASE' and v.get('airbase_name') and k not in (hq,object_map(raw.get('scenario')).get('red_airbase')))
    sites=sorted(k for k,v in z.items() if isinstance(v,dict) and v.get('side')==2 and v.get('zone_type') in ('AIRBASE','LOGISTICS'))
    ledger=object_map(a.get('treasury'))
    economy=object_map(raw.get('economy'))
    configured=object_map(economy.get('catalog')) if 'catalog' in economy else CONFIG['catalog']
    catalog=object_map(raw.get('catalog')) or configured
    prices=object_map(economy.get('aircraft_prices')) if 'aircraft_prices' in economy else CONFIG['aircraft_prices']
    exports=object_map(economy.get('export_prices')) if 'export_prices' in economy else CONFIG.get('export_prices',{})
    buffer=ledger.get('reserve',economy.get('cash_reserve',CONFIG.get('cash_reserve',0)))
    held=sum(prices.get(o.get('sku'),0) if o.get('action')=='purchase' else configured.get(o.get('sku'),{}).get('price',0)*o.get('quantity',0) for o in pending if o.get('action') in (None,'purchase'))
    held+=sum(o.get("cost",0) for o in pending if o.get("action")=="freight")
    spendable=max(0,(a.get('cash') or 0)-buffer-held)
    return {'groundStreaming':object_map(raw.get('groundStreaming')),'profile':SAVES.parent.name,'stage':HostStatus.stage,'registered':HostStatus.registered,'report':HostStatus.health(),'bridgeDetail':HostStatus.detail,'feed':{'age':raw.get('age',0)+raw.get('feedAge',0),'units':raw['units']} if isinstance(raw.get('units'),list) else None,'age':raw.get('age'),'connection':raw.get('status'),'journal':raw.get('journal'),'missionTime':raw.get('missionTime'),'income':object_map(a.get('income')),'campaign':a.get('campaign'),'revision':raw.get('revision'),'recoveredFrom':raw.get('recoveredFrom'),'treasury':ledger,'reservedCash':held,'availableCash':spendable,'buffer':buffer,'exportPrices':exports,'sites':sites,'trucks':object_map(a.get('haulers')),'recovered':object_map(a.get('recovered')),'commandVersion':a.get('commandVersion'),'destinations':destinations,'moving':a.get('moving'),'depots':object_map(a.get('depots')),'prices':prices,'models':True,'fleet': sorted((r for r in object_map(a.get('fleet')).values() if isinstance(r,dict)),key=lambda r:str(r.get('id'))),'loading':bool(raw.get('loading')),'connected':bool(a) and not raw.get('loading'),'recovery_suffix':suffix,'cash':a.get('cash'),'hq':hq,'earned':a.get('earned'),'parts':object_map(a.get('parts')),'orders':list(orders.values())+pending,'zones':zones,'home_warehouse':object_map(wh.get(home)),'assets':assets,'placementMap':placement_map,'placementMapAge':raw.get('placementAge'),'catalog':catalog,'configuredCatalog':configured,'weaponCompatibility':compatible_weapons(catalog),'groundCatalogue':GROUND_CATALOGUE}

def check_run(state,pending,action,truck,job,origin,target,sku,n,repeat,goal,keep,label):
    vehicle=state['trucks'].get(truck) if isinstance(truck,str) else None
    if not vehicle or any(o.get('truck')==truck for o in pending):
        raise ValueError('Truck missing or another request pending.')
    if action=='label':
        if not isinstance(label,str) or not re.fullmatch(r'[A-Za-z0-9 _-]{0,24}',label): raise ValueError('Use up to 24 letters, numbers, spaces, underscores or hyphens.')
        return
    if action not in ('hold','recall','stop_route') and target not in state['sites']: raise ValueError('Choose a friendly depot.')
    if action!='haul':
        current=next((o for o in state['orders'] if o.get('id')==job and o.get('truck')==truck),None)
        if action=='stop_route':
            if current and current.get('repeatRoute') and job==vehicle.get('job'): return
            raise ValueError('No active recurring route.')
        if action=='recall' and current and current.get('status') in ('driving','held') and not current.get('returning') and current.get('origin') in state['sites'] and job==vehicle.get('job'): return
        if action=='recall': raise ValueError('Recall unavailable.')
        if not job or job!=vehicle.get('job') or not current or current.get('status')!=('held' if action=='resume' else 'driving'):
            raise ValueError('Transfer changed. Refresh the truck list.')
        return
    if vehicle.get('job') or not vehicle.get('stopped') or origin!=vehicle.get('base') or origin not in state['sites'] or target==origin:
        raise ValueError('Truck must be idle at a different friendly depot.')
    if sku=='empty' and n==0 and not repeat: return
    item=state['configuredCatalog'].get(sku)
    if not item or item['kind']!='part' or not 1<=n<=12 or n*item['mass']>4000:
        raise ValueError('Select up to 12 components weighing at most 4,000 kg.')
    if repeat:
        if type(goal) is not int or type(keep) is not int or not 1<=goal<=1000 or not 0<=keep<=1000:
            raise ValueError('Choose a target of 1–1,000 and a source minimum of 0–1,000.')
        return
    held=sum(o['quantity'] for o in pending if not o.get('repeatRoute') and o.get('action') in ('haul','export') and o.get('origin')==origin and o.get('sku')==sku)
    if object_map(state['depots'].get(origin)).get(item['item'],0)<n+held: raise ValueError('Not enough local stock.')

def queue_order(sku,n,action=None,target=None,origin=None,truck=None,job=None,round_trip=False,repeat=False,goal=None,keep=None,label=None,campaign=None,basket=None,transport=None):
    ground=action in ('haul','hold','resume','recall','stop_route','label')
    repeat=action=='haul' and repeat is True
    if any(v is not None and not isinstance(v,str) for v in (action,target,origin,truck,job,transport)):
        raise ValueError('Invalid command fields.')
    if not isinstance(sku,str) or type(n) is not int or not 0<=n<=100: raise ValueError('Invalid command.')
    with LOCK:
        state=snapshot()
        if not state['connected'] or state['recovery_suffix']!='' or state['commandVersion']!=11:
            raise ValueError('Wait for a live Antistasi 0.31x connection.')
        if campaign!=state['campaign']: raise ValueError('Campaign changed. Refresh the page.')
        if ground or action in ('freight','export','cancel_export'): cost=0
        elif action is None:
            c=state['configuredCatalog'].get(sku)
            if not c or not 1<=n<=100 or n*c['mass']>18000: raise ValueError('Invalid item, quantity or 18 tonne shipment limit.')
            cost=n*c['price']
        elif action=='purchase' and n==1:
            cost=state['prices'].get(sku,0)
            if cost<=0: raise ValueError('Unknown aircraft.')
        elif action=='move' and n==1:
            sku='Move HQ'
            cost=0
        else: raise ValueError('Unsupported command.')
        pending=[o for o in state['orders'] if o.get('status')=='awaiting_mission']
        moving=state['moving'] or any(o.get('action')=='move' for o in pending)
        if (action is None or action=='freight') and moving:
            raise ValueError('Wait for the HQ transfer to finish.')
        if action=='move' and any(o.get('status')=='queued' and o.get('action')=='export' for o in state['orders']):
            raise ValueError('Wait for the queued pickup or cancel it first.')
        if action=='freight':
            cap={'C-130':18000,'IL-76MD':40000}.get(transport)
            if not cap or not isinstance(basket,dict) or not basket or origin!=state['hq'] or state['moving']: raise ValueError('Check shipment and HQ.')
            wire=''
            n=mass=cost=0
            sku='Mixed cargo'
            for k,num in basket.items():
                c=state['catalog'].get(k)
                if not re.fullmatch('[a-zA-Z0-9_]+',k) or not c or c['kind'] not in ('part','weapon') or type(num)!=int or not 1<=num<=cap: raise ValueError('Invalid cargo.')
                n+=num
                mass+=num*c['mass']
                cost+=num*c['price']
                wire+=f'{k}={num};'
            if len(wire)>3000 or mass>cap: raise ValueError('Cargo exceeds this transport’s capacity.')
        elif ground: check_run(state,pending,action,truck,job,origin,target,sku,n,repeat,goal,keep,label)
        elif action=='cancel_export':
            current=next((o for o in state['orders'] if o.get('id')==job and o.get('action')=='export'),None)
            if not current or current.get('status') not in ('queued','in_transit','resuming','loading') or current.get('loaded') or any(o.get('job')==job for o in pending):
                raise ValueError('Shipment cannot be cancelled.')
        elif action=='export':
            item=state['configuredCatalog'].get(sku)
            price=state['exportPrices'].get(sku,0)
            if not item or item['kind']!='part' or not 0<price<item['price'] or not 1<=n<=100 or item['mass']*n>18000:
                raise ValueError('Invalid export or capacity exceeded.')
            if origin!=state['hq'] or origin not in state['sites'] or state['moving'] or any(o.get('action')=='move' for o in pending):
                raise ValueError('HQ unavailable or moving.')
            held=sum(o['quantity'] for o in pending if not o.get('repeatRoute') and o.get('action') in ('haul','export') and o.get('origin')==origin and o.get('sku')==sku)
            if object_map(state['depots'].get(origin)).get(item['item'],0)<held+n: raise ValueError('Not enough unreserved HQ stock.')
        elif action:
            if origin!=state['hq'] or target not in state['destinations']: raise ValueError('Choose another friendly airport and refresh HQ.')
            if state['moving'] or any(o.get('action')=='move' for o in pending): raise ValueError('HQ transfer pending.')
            if action=='move' and any(o.get('action') in (None,'purchase','export','freight') for o in pending): raise ValueError('Wait for pending orders to be acknowledged.')
        if cost>state['availableCash']: raise ValueError('Insufficient spendable cash after reserves and pending orders.')
        oid=uuid.uuid4().hex
        dst=INBOX/(oid+'.json')
        temp=INBOX/(oid+'.tmp')
        payload={'sku':sku,'quantity':n,'campaign':state['campaign'],'server':SERVER}
        if action=="freight": payload.update(basket=wire,transport=transport,cost=cost,mass=mass)
        if ground: payload.update(truck=truck,job=job,roundTrip=round_trip is True)
        if repeat: payload.update(repeatRoute=True,targetStock=goal,keepStock=keep)
        if action=='label': payload.update(label=label)
        if action=='cancel_export': payload.update(job=job)
        if action: payload.update(action=action,target=target,origin=origin)
        fields=('action','sku','quantity','target','origin','truck','job','roundTrip','repeatRoute','targetStock','keepStock','label','basket','transport')
        payload['wire']=''.join(k+'='+(str(payload[k]).lower() if isinstance(payload[k],bool) else str(payload[k])).encode().hex()+';' for k in fields if isinstance(payload.get(k),(str,int,bool)))
        encoded=json.dumps(payload).encode('ascii')
        if len(payload['wire'])>16000 or len(encoded)>32768:
            raise ValueError('Order exceeds the mission file limit.')
        try:
            with temp.open('xb') as fp:
                fp.write(encoded)
                fp.flush()
                os.fsync(fp.fileno())
            os.replace(temp,dst)
        finally:
            temp.unlink(missing_ok=True)
        return oid

class Handler(BaseHTTPRequestHandler):
    def reply(self,code,payload,content_type='application/json; charset=utf-8'):
        data=payload if isinstance(payload,bytes) else json.dumps(payload).encode()
        self.send_response(code); self.send_header('Content-Type',content_type); self.send_header('Content-Length',str(len(data))); self.send_header('Cache-Control','no-store'); self.send_header('X-Content-Type-Options','nosniff'); self.end_headers(); self.wfile.write(data)
    def log_message(self,fmt,*args):pass
    def auth(self): return secrets.compare_digest(self.headers.get('X-Commander-Token',''),TOKEN)
    def do_GET(self):
        if self.path=='/': self.reply(200,(ROOT/'Commander.html').read_bytes(),'text/html; charset=utf-8')
        elif self.path=='/api/state' and self.auth():
            with LOCK:data=snapshot()
            self.reply(200,data)
        else: self.reply(403,{'error':'Commander token required or path unavailable.'})
    def do_POST(self):
        if self.path!='/api/order' or not self.auth(): return self.reply(403,{'error':'Commander token required.'})
        try:
            length=int(self.headers.get('Content-Length','0'))
            if not 0<length<=4096: raise ValueError('Invalid request size.')
            data=json.loads(self.rfile.read(length)); oid=queue_order(data.get('sku'),data.get('quantity'),data.get('action'),data.get('target'),data.get('origin'),data.get('truck'),data.get('job'),data.get('roundTrip'),data.get('repeatRoute'),data.get('targetStock'),data.get('keepStock'),data.get('label'),data.get('campaign'),data.get('basket'),data.get('transport')); self.reply(202,{'id':oid,'status':'awaiting_mission'})
        except (ValueError,TypeError,AttributeError,OSError) as e: self.reply(400,{'error':str(e)})

def main():
    p=argparse.ArgumentParser(); p.add_argument('--port',type=int,default=8765); p.add_argument('--no-browser',action='store_true'); p.add_argument('--profile',type=Path); args=p.parse_args()
    http=ThreadingHTTPServer(('127.0.0.1',args.port),Handler)
    install(args.profile or select_profile())
    HostStatus.monitor(SAVES.parent)
    url=f'http://127.0.0.1:{args.port}/#'+TOKEN
    print('Commander (host only): '+url,flush=True)
    publish_heartbeat()
    if not args.no_browser: webbrowser.open(url)
    (ROOT.parent/'Diagnostics').mkdir(exist_ok=True)
    def heartbeat():
        previous=None
        while True:
            try:
                raw,offline=read_snapshot()
                msg=raw.get('status') if offline or raw.get('loading') else ('Live via direct files')
                if msg!=previous: print('Commander |',msg,flush=True)
                previous=msg
                report=HostStatus.health()
                trace='Not yet available'
                try:
                    with (SAVES/'CrashTrace.log').open('rb') as f:
                        f.seek(max(0,f.seek(0,2)-4096));tail=f.read().splitlines()
                    if tail:trace=tail[-1].decode(errors='replace')
                except OSError:pass
                lines=['Antistasi Commander 0.31x',time.strftime('%Y-%m-%d %H:%M:%S'),
                       'DCS profile folder  '+SAVES.parent.name,
                       'Mission connection  '+str(msg),
                       'Current log heartbeat  '+('yes' if report else 'no'),
                       'Campaign script  '+HostStatus.stage,
                       'Last flight/bridge marker  '+HostStatus.detail,
                       'Last crash trace marker  '+trace,
                       'State age seconds  '+str(raw.get('age','unavailable'))]
                (ROOT.parent/'Diagnostics'/'Commander_Status.txt').write_text(chr(10).join(lines),encoding='utf-8')
            except OSError: pass
            try:publish_heartbeat()
            except OSError as e:print('Heartbeat write failed:',e,flush=True)
            time.sleep(2)
    threading.Thread(target=heartbeat,daemon=True).start()
    try: http.serve_forever()
    except KeyboardInterrupt: pass
    finally: http.server_close()
if __name__=='__main__': main()
