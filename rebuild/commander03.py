"""Foundation 03 read-only Commander. Reuses 02 heartbeat and legacy defaults.
No DCS hooks, sanitisation changes, mission writes or financial transactions.
"""
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
import argparse, json, re, time, threading, os

ROOT=Path(__file__).resolve().parents[1]
CONFIG=json.loads((ROOT/'src/Commander/CampaignDefaults.json').read_text(encoding='utf-8'))
# Adapted from the legacy Commander's profile selection and bounded frame reader.
FRAME=re.compile(rb'\[STASI-02\] elapsed=(\d+(?:\.\d+)?) (ready|heartbeat|checkout AS-004 unit=\d+|return AS-004 unit=\d+) HQ Rayak \| \$(\d+) \| fleet (\d+)/(\d+) available \| revision (\d+)\s*$')
NATIVE=re.compile(rb'\[STASI-03b\] elapsed=(\d+(?:\.\d+)?) (heartbeat|status) Rayak \| A-10A=(\d+) AH-64D_BLK_II=(\d+) C-130J-30=(\d+) Su-25T=(\d+) \| occupied=(\d+)\s*
STALE=35

def parse_tail(raw):
    # Never accept a partial line, unrelated legacy version, or private roster text.
    end=raw.rfind(b'\n')
    if end<0: return None
    for m in reversed(list(re.finditer(rb'[^\n]*\n',raw[:end+1]))):
        native=NATIVE.search(m.group())
        if native:
            elapsed,event,*values=native.groups()
            elapsed=float(elapsed)
            a,apache,c,su,occupied=map(int,values)
            if not 0<=elapsed<1e9 or any(n>10000 for n in (a,apache,c,su,occupied)): continue
            stock={'A-10A':a,'AH-64D_BLK_II':apache,'C-130J-30':c,'Su-25T':su}
            return m.start(),dict(elapsed=elapsed,event=event.decode(),hq='Rayak',native=True,stock=stock,available=sum(stock.values()),occupied=occupied)
        match=FRAME.search(m.group())
        if not match: continue
        elapsed,event,cash,free,total,revision=match.groups()
        cash,free,total,revision=map(int,(cash,free,total,revision))
        elapsed=float(elapsed)
        if total!=sum(CONFIG['starting_aircraft'].values()) or not 0<=free<=total or not 0<=cash<2**53 or not 0<=revision<2**53 or not 0<=elapsed<1e9: continue
        return m.start(),dict(elapsed=elapsed,event=event.split()[0].decode(),hq='Rayak',cash=cash,available=free,total=total,revision=revision)
    return None

class Reader:
    def __init__(self,path,clock=time.monotonic):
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

def catalog():
    # Use the old authoritative price and parking catalogue. No new prices.
    return [{'model':m,'price':v,'parking':CONFIG['aircraft_parking'].get(m),
             'opening':CONFIG['starting_aircraft'].get(m,0)}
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

HTML="""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Stasi Commander 03</title><style>
body{font:16px system-ui;background:#101720;color:#e1e8ef;max-width:1000px;margin:32px auto;padding:0 16px}
section{background:#1a2531;padding:20px;margin:16px 0;border-radius:0}
table{border-collapse:collapse;width:100%}td,th{padding:8px;text-align:left;border-bottom:1px solid #354454}
input{padding:8px;background:#101720;color:white;border:1px solid #657585}
small{color:#a9bbc9}h1,h2{margin:0 0 12px}</style>
<h1>STASI / COMMANDER 03</h1><small>Native slots / 02 companion · read only · no orders</small>
<section><h2>Campaign</h2><p id="status">Waiting</p><p id="summary"></p>
<small>03b shows observed native warehouse counts; no persistent campaign ownership or orders yet.</small></section>
<section><h2>Aircraft catalogue</h2><small>Historical campaign prices; not a live market or purchase facility.</small>
<p><input id="filter" placeholder="Filter aircraft" aria-label="Filter aircraft"></p>
<table><thead><tr><th>Aircraft</th><th>Price</th><th>Opening stock</th></tr></thead><tbody id="rows"></tbody></table></section>
<script>
const el=id=>document.getElementById(id),money=n=>'$'+n.toLocaleString('en-GB');let items=[];
function draw(){el('rows').replaceChildren();for(const x of items.filter(x=>x.model.toLowerCase().includes(el('filter').value.toLowerCase()))){let tr=document.createElement('tr');for(const v of [x.model,money(x.price),x.opening]){let td=document.createElement('td');td.textContent=v;tr.append(td)}el('rows').append(tr)}}
el('filter').addEventListener('input',draw);
async function poll(){try{const r=await fetch('/api/state',{cache:'no-store'});if(!r.ok)throw Error();const s=await r.json();el('status').textContent=s.status==='recent'?'Recent heartbeat (not order authority)':s.status+' — '+(s.message||'awaiting a new heartbeat');el('summary').textContent=s.native?s.hq+' | '+Object.entries(s.stock).map(([k,v])=>k+': '+v).join(' | ')+' | occupied: '+s.occupied:s.hq?s.hq+' | '+money(s.cash)+' | '+s.available+'/'+s.total+' available | revision '+s.revision:''}catch{el('status').textContent='Commander unavailable';el('summary').textContent=''}finally{setTimeout(poll,2000)}}
fetch('/api/catalog').then(r=>r.json()).then(x=>{items=x;draw()});poll();
</script>"""

def handler(reader):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.headers.get('Host','').split(':')[0] not in ('127.0.0.1','localhost'):
                self.send_error(403);return
            if self.path=='/': body=HTML.encode();kind='text/html; charset=utf-8'
            elif self.path=='/api/state': body=json.dumps(reader.snapshot(),allow_nan=False).encode();kind='application/json'
            elif self.path=='/api/catalog': body=json.dumps(catalog()).encode();kind='application/json'
            else: self.send_error(404);return
            self.send_response(200);self.send_header('Content-Type',kind);self.send_header('Content-Length',str(len(body)));self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');self.end_headers();self.wfile.write(body)
        def do_POST(self): self.send_error(405,'Read only')
        def log_message(self,*args): pass
    return Handler

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--log',type=Path,default=default_log());p.add_argument('--port',type=int,default=8765);a=p.parse_args()
    server=ThreadingHTTPServer(('127.0.0.1',a.port),handler(Reader(a.log)))
    print('Commander read only: http://127.0.0.1:'+str(server.server_port),flush=True);print('Reading:',a.log,flush=True)
    try:server.serve_forever()
    except KeyboardInterrupt:pass
    finally:server.server_close()

if __name__=='__main__':main()
)
LIMIT=256*1024
STALE=35

def parse_tail(raw):
    # Never accept a partial line, unrelated legacy version, or private roster text.
    end=raw.rfind(b'\n')
    if end<0: return None
    for m in reversed(list(re.finditer(rb'[^\n]*\n',raw[:end+1]))):
        match=FRAME.search(m.group())
        if not match: continue
        elapsed,event,cash,free,total,revision=match.groups()
        cash,free,total,revision=map(int,(cash,free,total,revision))
        elapsed=float(elapsed)
        if total!=sum(CONFIG['starting_aircraft'].values()) or not 0<=free<=total or not 0<=cash<2**53 or not 0<=revision<2**53 or not 0<=elapsed<1e9: continue
        return m.start(),dict(elapsed=elapsed,event=event.split()[0].decode(),hq='Rayak',cash=cash,available=free,total=total,revision=revision)
    return None

class Reader:
    def __init__(self,path,clock=time.monotonic):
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
                return {'status':'waiting','message':'No complete Foundation 02 heartbeat'}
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

def catalog():
    # Use the old authoritative price and parking catalogue. No new prices.
    return [{'model':m,'price':v,'parking':CONFIG['aircraft_parking'].get(m),
             'opening':CONFIG['starting_aircraft'].get(m,0)}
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

HTML="""<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Stasi Commander 03</title><style>
body{font:16px system-ui;background:#101720;color:#e1e8ef;max-width:1000px;margin:32px auto;padding:0 16px}
section{background:#1a2531;padding:20px;margin:16px 0;border-radius:8px}
table{border-collapse:collapse;width:100%}td,th{padding:8px;text-align:left;border-bottom:1px solid #354454}
input{padding:8px;background:#101720;color:white;border:1px solid #657585}
small{color:#a9bbc9}h1,h2{margin:0 0 12px}</style>
<h1>STASI / COMMANDER 03</h1><small>Foundation 02 companion · read only · no orders</small>
<section><h2>Campaign</h2><p id="status">Waiting</p><p id="summary"></p>
<small>Only AS-004 is physically represented in 02. Other fleet entries are in-memory stock.</small></section>
<section><h2>Aircraft catalogue</h2><small>Historical campaign prices; not a live market or purchase facility.</small>
<p><input id="filter" placeholder="Filter aircraft" aria-label="Filter aircraft"></p>
<table><thead><tr><th>Aircraft</th><th>Price</th><th>Opening stock</th></tr></thead><tbody id="rows"></tbody></table></section>
<script>
const el=id=>document.getElementById(id),money=n=>'$'+n.toLocaleString('en-GB');let items=[];
function draw(){el('rows').replaceChildren();for(const x of items.filter(x=>x.model.toLowerCase().includes(el('filter').value.toLowerCase()))){let tr=document.createElement('tr');for(const v of [x.model,money(x.price),x.opening]){let td=document.createElement('td');td.textContent=v;tr.append(td)}el('rows').append(tr)}}
el('filter').addEventListener('input',draw);
async function poll(){try{const r=await fetch('/api/state',{cache:'no-store'});if(!r.ok)throw Error();const s=await r.json();el('status').textContent=s.status==='recent'?'Recent heartbeat (not order authority)':s.status+' — '+(s.message||'awaiting a new heartbeat');el('summary').textContent=s.hq?s.hq+' | '+money(s.cash)+' | '+s.available+'/'+s.total+' available | revision '+s.revision:''}catch{el('status').textContent='Commander unavailable';el('summary').textContent=''}finally{setTimeout(poll,2000)}}
fetch('/api/catalog').then(r=>r.json()).then(x=>{items=x;draw()});poll();
</script>"""

def handler(reader):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.headers.get('Host','').split(':')[0] not in ('127.0.0.1','localhost'):
                self.send_error(403);return
            if self.path=='/': body=HTML.encode();kind='text/html; charset=utf-8'
            elif self.path=='/api/state': body=json.dumps(reader.snapshot(),allow_nan=False).encode();kind='application/json'
            elif self.path=='/api/catalog': body=json.dumps(catalog()).encode();kind='application/json'
            else: self.send_error(404);return
            self.send_response(200);self.send_header('Content-Type',kind);self.send_header('Content-Length',str(len(body)));self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');self.end_headers();self.wfile.write(body)
        def do_POST(self): self.send_error(405,'Read only')
        def log_message(self,*args): pass
    return Handler

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--log',type=Path,default=default_log());p.add_argument('--port',type=int,default=8765);a=p.parse_args()
    server=ThreadingHTTPServer(('127.0.0.1',a.port),handler(Reader(a.log)))
    print('Commander read only: http://127.0.0.1:'+str(server.server_port),flush=True);print('Reading:',a.log,flush=True)
    try:server.serve_forever()
    except KeyboardInterrupt:pass
    finally:server.server_close()

if __name__=='__main__':main()
