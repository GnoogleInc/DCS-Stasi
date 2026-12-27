"""Stasi Commander. Read-only campaign data and optional local host debug bridge."""
import native_campaign as native
from debug_bridge import GROUND_ACTIONS
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
import logging
import commander_map
import gzip
import market03
import world04
import territory06
import frontline21
import unitmap07
import supply06
import ground06
import opening_stock
from manage04 import MAX
import release
import argparse, json, re, time, threading, os, hmac, base64, ipaddress

ROOT=Path(__file__).resolve().parents[1]
CONFIG=json.loads((ROOT/'src/Commander/CampaignDefaults.json').read_text(encoding='utf-8'))
# Adapted from the legacy Commander's profile selection and bounded frame reader.
FLEET=re.compile(rb'\[STASI-('+release.alt(release.DISPLAY).encode()+rb')\] elapsed=(\d+(?:\.\d+)?) (heartbeat|status) Rayak \| stock=([A-Za-z0-9_ /.,:\-]+) \| occupied=(\d+) \| parked=(\d+) \| held=(\d+) \| lost=(\d+)\s*$')
LIMIT=256*1024
STALE=35

def parse_tail(raw):
    if native.lib and len(raw)<=LIMIT:
        found=native.heartbeat(raw)
        if found is not NotImplemented:
            return found
    # Never accept a partial line, unrelated legacy version, or private roster text.
    end=raw.rfind(b'\n')
    # Walk backwards without building a match object for every log line.
    while end>=0:
        start=raw.rfind(b'\n',0,end)+1
        line=raw[start:end]
        end=start-1
        if b'] elapsed=' not in line:
            continue
        fleet=FLEET.search(line)
        if fleet:
            tag,elapsed,event,rawstock,occupied,parked,held,lost=fleet.groups()
            elapsed=float(elapsed)
            stock={}
            try:
                for pair in rawstock.decode('ascii').split(','):
                    kind,value=pair.split(':')
                    if not kind or kind in stock or not value.isdigit(): raise ValueError()
                    stock[kind]=int(value)
            except ValueError:
                continue
            occupied,parked,held,lost=map(int,(occupied,parked,held,lost))
            if not 0<=elapsed<1e9 or any(n>10000 for n in (*stock.values(),occupied,parked,held,lost)) or parked>sum(stock.values()): continue
            return start,dict(release=tag.decode(),elapsed=elapsed,event=event.decode(),hq='Rayak',native=True,stock=stock,available=sum(stock.values()),occupied=occupied,parked=parked,held=held,lost=lost)
    return None


class Reader:
    def __init__(self,path,clock=time.monotonic):
        self.shared=commander_map.Snapshot()
        self.terrain=commander_map.Terrain()
        self.path=Path(path);self.clock=clock;self.key=None;self.seen=None;self.lock=threading.Lock()
    def snapshot(self):
        with self.lock:
            return self._snapshot()
    def _snapshot(self):
        now=self.clock()
        try:
            with self.path.open('rb') as f:
                st=os.fstat(f.fileno());start=max(0,st.st_size-LIMIT)
                f.seek(start);raw=f.read(LIMIT)
            found=parse_tail(raw)
            if found is None:
                self.key=self.seen=None
                return {'status':'waiting','message':'No complete Stasi heartbeat'}
            offset,data=found
            key=(st.st_dev,st.st_ino,start+offset,tuple(data.items()))
            if self.key is None:
                self.key=key;self.seen=None
            elif self.key!=key:
                self.key=key;self.seen=now
            age=None if self.seen is None else max(0,now-self.seen)
            data.update(status='historical' if age is None else 'recent' if age<=STALE else 'stale',age=age)
            return data
        except OSError:
            self.key=self.seen=None
            return {'status':'waiting','message':'Cannot read DCS log'}

OPENING=opening_stock.fleet()

def catalog():
    # Use the old authoritative price and parking catalogue. No new prices.
    return [{'model':m,'price':v,'parking':CONFIG['aircraft_parking'].get(m),
             'opening':OPENING.get(m,0)}
            for m,v in sorted(CONFIG['aircraft_prices'].items())]

def default_log():
    home=Path.home()/'Saved Games'
    if os.name=='nt':
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER,r'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') as k:
                home=Path(os.path.expandvars(winreg.QueryValueEx(k,'{4C5C32FF-BB9D-43B0-BF94-42E64864E4C7}')[0]))
        except OSError: pass
    return home/'DCS'/'Logs'/'dcs.log'

# The presentation lives in a separate file. It uses the old catalogue and pylon
# references, but never treats those references as live stock or authoritative prices.
HTML=(ROOT/'rebuild'/'Commander.html').read_text(encoding='utf-8')

def reference_catalog():
    source=json.loads((ROOT/'src/Commander/WeaponCompatibility.json').read_text(encoding='utf-8'))
    weapons={}
    for item,meta in source['items'].items():
        weapons[item]={'item':item,'label':meta.get('label',item),
                       'family':meta.get('family',meta.get('label',item))}
    equipment=[]
    for sku,entry in CONFIG['catalog'].items():
        item=entry['item']
        if entry['kind']=='weapon':
            row=weapons.setdefault(item,{'item':item,'label':entry['label'],'family':entry['label']})
            row.update(price=entry['price'],mass=entry['mass'])
        elif entry['kind']=='part':
            equipment.append({'item':item,'label':entry['label'],'price':entry['price'],'mass':entry['mass']})
    sku={v['item']:k for k,v in CONFIG['catalog'].items() if v['kind']=='weapon'}
    mapped={'aircraft':{a:[sku[i] for i in ids if i in sku] for a,ids in source['aircraft'].items()},
            'items':{sku[i]:v for i,v in source['items'].items() if i in sku}}
    preset=json.loads((ROOT/'src/Commander/OpeningStockNext.json').read_text(encoding='utf8'))
    for row in preset['items']:
        k=row['sku']
        mapped['items'].setdefault(k,{'label':row['label'],'family':row['label']})
        for aircraft in row['aircraft']:
            ids=mapped['aircraft'].setdefault(aircraft,[])
            if k not in ids: ids.append(k)
    return {'goods':CONFIG['catalog'],'construction':supply06.reference(),'manualGround':list(ground06.MANUAL.values()),'captureCost':ground06.CAPTURE_COST,'mapped':mapped,'budget':CONFIG['starting_cash']-CONFIG['cash_reserve'],'weapons':sorted(weapons.values(),key=lambda w:w['label'].casefold()),
            'equipment':sorted(equipment,key=lambda w:w['label'].casefold()),
            'compatibility':source['aircraft'],'source':source.get('source','Legacy simulator reference')}

REFERENCE=reference_catalog()

def intelligence_snapshot(debug, status, lines, elapsed):
    """Only expose observations from an admitted campaign."""
    if not status['admitted']:
        return dict(enemyObjectives=[], enemyPresence=None, enemyHoldReasons={},
                    enemyOperationPlans={}, enemySectorAlerts=[], enemyLiveFlights={},
                    redIntelligence=None, blueIntelligence=None)
    session = status['session']
    return dict(
        enemyObjectives=debug.enemy_objectives(session, elapsed, native.select(lines,b'red objectives')),
        enemyPresence=debug.enemy_presence(session, elapsed, native.select(lines,b'red presence')),
        enemyHoldReasons=debug.enemy_hold_reasons(session, native.select(lines,b'red hold')),
        enemyOperationPlans=debug.enemy_operation_plans(session, elapsed, native.select(lines,b'red operation')),
        enemySectorAlerts=debug.enemy_sector_alerts(session, elapsed, native.select(lines,b'red sector')),
        enemyLiveFlights=debug.enemy_live_flights(session, elapsed, native.select(lines,b'red live')),
        redIntelligence=debug.red_intelligence(session, elapsed, native.select(lines,b'red intel')),
        blueIntelligence=debug.blue_intelligence(session, elapsed, native.select(lines,b'blue intel')),
    )


def map_snapshot(debug, status, lines, data):
    """Use the same heartbeat, session and acknowledgement for every map layer."""
    session, last = status['session'], status['last']
    admitted, elapsed = status['admitted'], data.get('elapsed')
    live = data.get('hook') == 'active' and data.get('status') == 'recent'
    enabled = bool(live and status['enabled'])
    fog = data.get('fogOfWar', True)
    units = None
    if live and data.get('release') == release.CURRENT:
        units = unitmap07.latest(native.select(lines,b'unitmap'), session, elapsed, fog)
    ground = dict(session=session, enabled=enabled, results=dict(debug.ground_results),
                  last=last if last and last.get('action') in GROUND_ACTIONS else None)
    recovery = dict(session=session, enabled=bool(units and enabled),
                    last=last if last and last.get('action') in ('recover', 'repair') else None)
    return dict(
        groundControl=ground, recoveryControl=recovery, unitMap=units,
        garrisons=debug.garrison_status(session, native.select(lines,b'garrison status')),
        garrisonDetails=debug.garrison_details(session, native.select(lines,b'garrison detail')) if admitted and fog is False else {},
        captures=debug.capture_status(session, native.select(lines,b'capture')),
        civilianTraffic=debug.civilian_status(session, native.select(lines,b'civilian')),
        airbaseBounds=debug.airbase_bounds(session, native.select(lines,b'airbase bounds')) if admitted else {},
        airbaseLayouts=debug.airbase_layouts(session, native.select(lines,b'airbase layout')) if admitted else {},
        fireOrders=debug.fire_orders(session, elapsed, lines) if admitted and live else {},
        journeys=commander_map.journeys(session,elapsed,native.select(lines,b'blue journeys')) if admitted and live else [],
        captureRoutes=debug.capture_routes(session, elapsed, lines) if admitted and live else [],
        deployZones=debug.deploy_zones(session, native.select(lines,b'deploy')) if admitted and live else [],
    )


def connection(reader, debug, include_debug=False):
    data = reader.snapshot()
    data['process'] = getattr(reader, 'process_status', 'unchecked')
    data['hook'] = 'unavailable'
    if debug and hasattr(debug,'campaign'):
        c=debug.campaign
        data['fogOfWar']=getattr(c,'fog_of_war',False)
        if hasattr(c,'host_folder'):
            data['nextMission']=c.world_error or ('Preparing mission…' if c.world_dirty else str(c.ready_path))
            data['nextTime']=world04.clock(c.world_seconds,c.world_offset).isoformat(' ')
            data['weather']=c.world_weather
            if 'elapsed' in data:
                data['worldTime']=world04.clock(int(data['elapsed']),c.running_offset).isoformat(' ')
        data['autosave']=('Recovered backup · ' if c.fallback else '')+c.message
        if (data.get('release') in release.COMPATIBLE and data.get('status')=='recent'
            and c.saved_seconds is not None and data['elapsed']>c.saved_seconds+75):
            data['autosave']='Autosave overdue · '+data['autosave']
    data['territoryReady'] = False
    data['ack'] = 'none'
    if debug:
        try:
            age = time.time() - (debug.root / 'hook.pulse').stat().st_mtime
            data['hook'] = 'active' if 0 <= age <= 15 else 'stale'
        except OSError:
            data['hook'] = 'waiting'
        # Collect receipts even when the browser leaves the Debug tab.
        with debug.lock:
            lines = debug._read()
            status = debug._status(lines, snapshot=data)
            data['startup']=status['startup']
            data['admitted']=status['admitted']
            outages=getattr(getattr(debug,'campaign',None),'outages',{})
            data['outages']={key:end for key,end in outages.items()
                             if data.get('fogOfWar') is False or getattr(debug.campaign,'territory',{}).get(key)=='blue'}
            campaign=getattr(debug,'campaign',None)
            services=dict(getattr(campaign,'services',{})) if campaign and campaign.session==status['session'] else {}
            if data.get('fogOfWar') is not False:
                for key in ('red','redDue','losses','regroup','sead'):
                    services.pop(key,None)
                services['repairs']={k:v for k,v in services.get('repairs',{}).items()
                                     if getattr(campaign,'territory',{}).get(k[1:])=='blue'}
            data['services']=services
            data.update(intelligence_snapshot(debug, status, lines, data.get('elapsed')))
            if data['admitted'] and status['session'] and data['hook']=='active' and data.get('status')=='recent':
                if hasattr(reader,'terrain'):
                    data['terrainRows']=reader.terrain.collect(status['session'],native.select(lines,b'terrain'))
                if data.get('fogOfWar') is False:
                    commander_map.tracks(status['session'],data['enemyLiveFlights'],native.select(lines,b'red path'))
            if include_debug:
                data['debug']=status
            last = status['last']
            data['depot']=({k:None if k in debug.depot_unavailable else v for k,v in debug.depot.items()}
                           if isinstance(debug.depot,dict) else debug.depot)
            data['depotUnavailable']=sorted(debug.depot_unavailable)
            data['airbaseAmmo']=debug.depot_sites
            data['checkpointInventory']=getattr(getattr(debug,'campaign',None),'inventory_view',None)
            data['warehouseCandidates']=getattr(debug,'warehouse_candidates',None)
            data.update(map_snapshot(debug, status, lines, data))
            territory_view=getattr(debug,'territory_view',(None,None))
            data['territoryReady']=bool(status['admitted'] and status['session'] and territory_view[0]==status['session'])
            if data['territoryReady']:
                data['territory']=territory_view[1].copy()
                enemy_view=getattr(debug,'enemy_view',(None,None))
                if enemy_view[0]==status['session']:
                    data['enemy']=enemy_view[1]
                    if data.get('fogOfWar',True):
                        data['enemy']={k:v for k,v in data['enemy'].items() if k not in ('garrisonInventory','commander')}
            if data.get('release') in release.MARKET and status['session']:
                data['market']={**market03.summary(debug,CONFIG),'session':status['session'],'transports':dict(debug.transports),'ferryGroups':dict(debug.ferry_groups),
                                'enabled':status['enabled'] and data['hook']=='active'}
                data['cash']=data['market']['cash']
                data['defeated']=data['market']['defeated']
            if last:
                data['ack'] = last['result']
    status = (data['status'], data['hook'], data['ack'])
    if getattr(reader, 'last_connection', None) != status:
        logging.info("Mission %s | hook %s | last command %s", *status)
        reader.last_connection = status
    return data


LAN_NETWORKS=tuple(ipaddress.IPv4Network(n) for n in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16'))

def private_ipv4(value):
    try:
        address=ipaddress.IPv4Address(value)
    except (ValueError,TypeError):
        return False
    return any(address in network for network in LAN_NETWORKS)


def handler(reader,debug=None,lan_address=None,lan_password=None):
    # LAN mode is opt-in, bound to one private IPv4 interface, and every
    # endpoint requires the launcher's temporary browser credentials.
    if lan_address is not None and (not private_ipv4(lan_address) or not lan_password):
        raise ValueError('LAN mode requires a private IPv4 address and password')
    expected_auth=(b'Basic '+base64.b64encode(('stasi:'+lan_password).encode('ascii'))) if lan_address else None
    shared=getattr(reader,"shared",commander_map.Snapshot())
    class Handler(BaseHTTPRequestHandler):
        def authorised(self):
            port=self.server.server_port
            host=self.headers.get('Host','')
            client=self.client_address[0]
            if lan_address:
                if not private_ipv4(client) or host not in (lan_address,f'{lan_address}:{port}'):
                    self.send_error(403);return False
                if not hmac.compare_digest(self.headers.get('Authorization','').encode('utf8'),expected_auth):
                    self.send_response(401)
                    self.send_header('WWW-Authenticate','Basic realm="Stasi Commander"')
                    self.send_header('Cache-Control','no-store')
                    self.send_header('Content-Length','0')
                    self.end_headers()
                    return False
            elif client!='127.0.0.1' or host not in ('127.0.0.1','localhost',f'127.0.0.1:{port}',f'localhost:{port}'):
                self.send_error(403);return False
            return True
        def do_GET(self):
            if not self.authorised():return
            if self.path=='/':
                try:
                    html=(ROOT/'rebuild'/'Commander.html').read_text(encoding='utf-8')
                except OSError:
                    html=HTML
                body=html.replace('__STASI_DEBUG_TOKEN__',debug.token if debug else '').encode();kind='text/html; charset=utf-8'
            elif self.path.startswith('/api/terrain.png?'):
                body=getattr(getattr(reader,'terrain',None),'png',None)
                if not body:
                    self.send_error(404);return
                kind='image/png'
            elif self.path=='/api/state':
                def build():
                    raw=json.dumps(connection(reader,debug),allow_nan=False,separators=(',',':')).encode()
                    return raw,gzip.compress(raw,compresslevel=1) if len(raw)>4096 else None
                body,packed=shared.read(build)
                if packed and 'gzip' in self.headers.get('Accept-Encoding','').lower().split(', '):
                    body=packed
                    self.send_response(200)
                    self.send_header('Content-Encoding','gzip')
                    self.send_header('Vary','Accept-Encoding')
                    self.send_header('Content-Type','application/json')
                    self.send_header('Content-Length',str(len(body)))
                    self.send_header('Cache-Control','no-store')
                    self.end_headers();self.wfile.write(body)
                    return
                kind='application/json'
            elif self.path=='/api/state?debug=1':
                self.reply_json(200,connection(reader,debug,include_debug=True))
                return
            elif self.path=='/api/catalog': body=json.dumps(catalog()).encode();kind='application/json'
            elif self.path=='/api/sites': body=json.dumps(frontline21.catalogue(),allow_nan=False).encode();kind='application/json'
            elif self.path=='/api/enemy-settings':
                if not debug or not hasattr(debug,'campaign'):
                    self.reply_json(503,{'error':'Campaign manager unavailable'});return
                try: self.reply_json(200,debug.campaign.enemy_settings_view())
                except (ValueError,OSError,KeyError,TypeError): self.reply_json(409,{'error':'Invalid local enemy settings; inspect enemy-aircraft.json'})
                return
            elif self.path=='/api/reference': body=json.dumps(REFERENCE,allow_nan=False).encode();kind='application/json'
            elif self.path=='/api/debug': body=json.dumps(debug.status() if debug else {'enabled':False,'message':'Launch Commander with Start Stasi.cmd to enable host debug.'},allow_nan=False).encode();kind='application/json'
            else: self.send_error(404);return
            self.send_response(200);self.send_header('Content-Type',kind);self.send_header('Content-Length',str(len(body)));self.send_header('Cache-Control','private, max-age=300' if kind=='image/png' else 'no-store');self.send_header('X-Content-Type-Options','nosniff');self.end_headers();self.wfile.write(body)
        def reply_json(self,code,data):
            if self.command=='POST' and code<300:
                shared.invalidate()
            body=json.dumps(data,allow_nan=False).encode()
            self.send_response(code);self.send_header('Content-Type','application/json');self.send_header('Content-Length',str(len(body)));self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');self.end_headers();self.wfile.write(body)
        def do_POST(self):
            if not self.authorised():return
            if not debug or self.path not in ('/api/debug','/api/market','/api/debug-market','/api/campaign','/api/enemy-settings','/api/debug-money','/api/ground'):
                self.send_error(405,'Read only');return
            host=self.headers.get('Host','')
            port=self.server.server_port
            allowed=(f'{lan_address}:{port}',) if lan_address else (f'127.0.0.1:{port}',f'localhost:{port}')
            if port==80:allowed+=tuple(h.rsplit(':',1)[0] for h in allowed)
            if host not in allowed or self.headers.get('Origin')!='http://'+host or not hmac.compare_digest(self.headers.get('X-Stasi-Debug','').encode(),debug.token.encode()):
                self.send_error(403);return
            if self.headers.get('Content-Type','').split(';')[0]!='application/json' or self.headers.get('Transfer-Encoding'):
                self.send_error(415);return
            try:
                n=int(self.headers.get('Content-Length','0'))
                if not 1<=n<=(MAX+1024 if self.path=='/api/campaign' else 16384 if self.path=='/api/enemy-settings' else 8192 if self.path in ('/api/market','/api/debug-market','/api/ground') else 2048): raise ValueError('Invalid request length')
                self.connection.settimeout(5)
                q=json.loads(self.rfile.read(n))
                session=self.headers.get('X-Stasi-Session','')
                if self.path=='/api/campaign':
                    if not hasattr(debug,'campaign'):
                        raise RuntimeError('Campaign manager unavailable')
                    result=debug.campaign.describe() if q=={'action':'status'} else debug.campaign.command(q)
                    self.reply_json(200,result)
                elif self.path=='/api/debug-money':
                    if not hasattr(debug,'campaign'):
                        raise RuntimeError('Campaign manager unavailable')
                    self.reply_json(200,debug.campaign.adjust_money(q,session))
                elif self.path=='/api/enemy-settings':
                    if not hasattr(debug,'campaign'):
                        raise RuntimeError('Campaign manager unavailable')
                    self.reply_json(200,debug.campaign.set_enemy_settings(q,session))
                elif self.path=='/api/ground':
                    pulse=debug.root/'hook.pulse'
                    if not pulse.exists() or not 0<=time.time()-pulse.stat().st_mtime<=15:
                        raise RuntimeError('Wait for an active host hook.')
                    self.reply_json(202,debug.commander_ground(q,session))
                elif self.path in ('/api/market','/api/debug-market'):
                    pulse=debug.root/'hook.pulse'
                    if not pulse.exists() or not 0<=time.time()-pulse.stat().st_mtime<=15:
                        raise RuntimeError('Wait for an active host hook.')
                    self.reply_json(202,debug.purchase(q,session,CONFIG,free=self.path=='/api/debug-market'))
                else:
                    if isinstance(q,dict) and q.get('action') in ('recover','repair'):
                        pulse=debug.root/'hook.pulse'
                        if not pulse.exists() or not 0<=time.time()-pulse.stat().st_mtime<=15:
                            raise RuntimeError('Wait for an active host hook.')
                    self.reply_json(202,debug.submit(q,session))
            except (ValueError,TypeError,KeyError,AttributeError,RecursionError,UnicodeError):
                self.reply_json(400,{'error':'Invalid campaign file or request. No save was applied.' if self.path=='/api/campaign' else 'Invalid action, model, quantity or manifest'})
            except RuntimeError as exc:
                self.reply_json(409,{'error':str(exc)})
            except OSError:
                self.reply_json(503,{'error':'Local request spool unavailable; inspect launcher logs'})
        def log_message(self,*args): pass
    return Handler

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--log',type=Path,default=default_log());p.add_argument('--port',type=int,default=8765)
    p.add_argument('--preview',action='store_true',help='Read-only offline UI using opening configuration')
    p.add_argument('--save',type=Path,help='Read-only preview of a verified checkpoint')
    p.add_argument('--open',action='store_true',help='Open the local Commander in a browser')
    a=p.parse_args()
    native.prepare(logging.info,packaged_only=True)
    if a.preview or a.save:
        from campaign04 import read,inventory_view
        data=read(a.save) if a.save else dict(seconds=0,fleet='new',orders=[])
        view=inventory_view(data)
        class Preview:
            process_status='not started'
            def snapshot(self):
                fleet=view['fleet']
                orders=view['orders']
                received=view['received']
                return dict(status='preview',previewLabel='Verified saved checkpoint' if a.save else 'Opening configuration example',
                            hq='Rayak',stock=fleet,available=sum(fleet.values()),depot=view['ammo'],
                            elapsed=view['seconds'],territory=view['territory'],checkpointInventory=view,airbaseAmmo=view['airbaseAmmo'],
                            cash=data.get('economy',{}).get('cash',CONFIG['starting_cash']),
                            market=dict(session='preview',enabled=False,orders=orders,stock=received,revision=len(orders),supplies=view['supplies'],
                                        availableCash=data.get('economy',{}).get('cash',CONFIG['starting_cash'])),
                            autosave='Read only · no mission or save changes')
        reader=Preview()
    else:
        reader=Reader(a.log)
    server=ThreadingHTTPServer(('127.0.0.1',a.port),handler(reader))
    print('Commander read only: http://127.0.0.1:'+str(server.server_port),flush=True);print('Reading:',a.log,flush=True)
    if a.open:
        import webbrowser
        webbrowser.open('http://127.0.0.1:'+str(server.server_port))
    try:server.serve_forever()
    except KeyboardInterrupt:pass
    finally:server.server_close()

if __name__=='__main__':main()

