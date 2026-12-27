"""Local host-only typed debug bridge. No arbitrary commands or mission file access."""
import native_campaign as native
import logging
import json
import market03
import release
import inventory05
import warehouse_catalog
import territory06
import ground06
import unitmap07
import os
import re
import secrets
import threading
import time

GROUND_ACTIONS = frozenset(('place', 'move', 'relocate', 'capture', 'capture_route', 'fire_order', 'zone_edit', 'resupply'))
GROUND_HISTORY_LIMIT = 32

_LIVE=release.alt(release.LIVE).encode()
DEPOT=re.compile(rb'\[STASI-(?:'+release.alt(release.COMPATIBLE).encode()+rb')\] depot ([a-f0-9]{32}) (.*)$')
READY=re.compile(rb'\[STASI-(?:'+_LIVE+rb')\] debug ready session=([a-f0-9]{32})\r?$')
ACK=re.compile(rb'\[STASI-(?:'+_LIVE+rb')\] debug ack session=([a-f0-9]{32}) id=([a-f0-9]{32}) result=(queued|applied|rejected|review) detail=([^\r\n]{0,180})\r?$')
FLIGHT=re.compile(rb'\[STASI-(?:'+_LIVE+rb')\] debug flight session=([a-f0-9]{32}) id=([a-f0-9]{32}) type=([A-Za-z0-9_ /.\-]+) state=([a-z_]+)\r?$')
TRANSPORT=re.compile(rb'\[STASI-(?:'+release.alt(release.COMPATIBLE).encode()+rb')\] transport ([a-f0-9]{32}) ([a-f0-9]{32}) ([A-Za-z0-9_ /.\-]+) ([a-z_]+)\r?$')
FERRY_GROUP=re.compile(re.escape(release.prefix())+rb'ferry group ([a-f0-9]{32}) ([a-f0-9]{32}) (\d+) ([1-4])\r?$')
KIND=re.compile(r'[A-Za-z0-9_ /.\-]{1,80}',re.ASCII)
SUPPLIERS=('C-130','C-130J-30','C-17A','IL-76MD')
ACTIONS=('add','remove','airfield','reload','recover','repair')
ARRIVAL_MODULE=re.compile(re.escape(release.prefix())+rb'arrival module ([a-f0-9]{32}) ([A-Za-z0-9_.-]{1,48}) (\d+) (yes|no)$')
MODULE_BEGIN='-- STASI_ARRIVAL_MODULE_BEGIN'
MODULE_END='-- STASI_ARRIVAL_MODULE_END'
MODULE_LIMIT=16384

def arrival_source():
    # Fixed, trusted local development file; browser never supplies source or path.
    source=release.RUNTIME.read_text(encoding='utf-8')
    if source.count(MODULE_BEGIN)!=1 or source.count(MODULE_END)!=1:
        raise RuntimeError('Missing or ambiguous arrival module markers; keep current module.')
    body=source.split(MODULE_BEGIN,1)[1].split(MODULE_END,1)[0].strip()+'\n'
    if release.CAUCASUS:
        body=body.replace('preference="22"','preference="13"')
    data=body.encode('ascii')
    if not data or len(data)>MODULE_LIMIT:
        raise RuntimeError('Arrival module too large')
    return data

def arrival_status(lines,session):
    for line in reversed(lines):
        m=ARRIVAL_MODULE.search(line)
        if m and m[1].decode()==session:
            return dict(revision=m[2].decode(),generation=int(m[3]),rollback=m[4]==b'yes')
    return dict(revision='unknown',generation=0,rollback=False)
RUNWAYS=release.RUNWAYS
RUNWAY_OPTIONS='|'.join(RUNWAYS).encode()
RUNWAY_COMMANDS=tuple('Runway'+value for value in RUNWAYS)
AIRFIELD=re.compile(re.escape(release.prefix())+rb'airfield ([a-f0-9]{32}) (normal|silent|unknown) (on|off) (none|spawning|occupied|not_on_runway|retiring|cleared|review) (\d+) (\d+) ('+RUNWAY_OPTIONS+rb'|automatic)$')

def airfield_status(lines,session):
    for line in reversed(lines):
        m=AIRFIELD.search(line)
        if m and m[1].decode()==session:
            return dict(atc=m[2].decode(),rapid=m[3]==b'on',blocker=m[4].decode(),inbound=int(m[5]),cleared=int(m[6]),runway=m[7].decode())
    return dict(atc='unknown',rapid=False,blocker='none',inbound=0,cleared=0,runway=RUNWAYS[1])
RUNWAY_MANIFEST=re.compile(re.escape(release.prefix())+rb'runway manifest ([a-f0-9]{32}) ('+RUNWAY_OPTIONS+rb'|-) (on|off) (\d+) (\d+) (\d+) ([^\r\n]{1,4096})$')

def runway_manifest(lines,session):
    for line in reversed(lines):
        m=RUNWAY_MANIFEST.search(line)
        if not m or m[1].decode()!=session:
            continue
        try:
            rows=[]
            for raw in ([] if m[7]==b'-' else m[7].decode('ascii').split('|')):
                at,name,kind,planned,actual,source=raw.split(':')
                if actual not in RUNWAYS or planned not in (*RUNWAYS,'-'):
                    raise ValueError('Invalid runway')
                rows.append(dict(at=int(at),name=name,kind=kind,planned=planned,actual=actual,source=source))
            return dict(active=m[2].decode(),realign=m[3]==b'on',counts={RUNWAYS[0]:int(m[4]),RUNWAYS[1]:int(m[5])},realigned=int(m[6]),rows=rows)
        except (ValueError,UnicodeError):
            continue
    return dict(active='-',realign=False,counts=dict.fromkeys(RUNWAYS,0),realigned=0,rows=[])

LANDING_CASES=('Single F-16 straight-in','Two F-16s','F-16 + F/A-18','F-16 + MiG-29','Four mixed fighters','Two C-130J-30s','Two C-130s','Two IL-76MDs','Two C-17As')
LANDING=re.compile(re.escape(release.prefix())+rb'landing suite ([a-f0-9]{32}) ([a-f0-9]{32}|-) (idle|running|review|complete|clearing|cancelled) ([^\r\n]{1,700})$')

def landing_status(lines,session):
    for line in reversed(lines):
        m=LANDING.search(line)
        if not m or m[1].decode()!=session:
            continue
        try:
            rows=[]
            cases=m[4].decode('ascii').split('|')
            if len(cases)!=len(LANDING_CASES):
                continue
            for label,raw in zip(LANDING_CASES,cases):
                phase,verified,touched,count,gaps,approx=raw.split(':')
                if phase not in ('idle','queued','inbound','retiring','review','complete','skipped','clearing','cancelled'):
                    raise ValueError('invalid phase')
                rows.append(dict(label=label,phase=phase,verified=int(verified),touched=int(touched),count=int(count),
                                 gaps=[] if gaps=='-' else [float(x) for x in gaps.split(',')],approximate=approx=='1'))
            return dict(run=m[2].decode(),state=m[3].decode(),rows=rows)
        except (ValueError,UnicodeError):
            continue
    return dict(run='-',state='idle',rows=[])

AUDIT_ROW = re.compile(re.escape(release.prefix()) + rb'warehouse audit ([a-f0-9]{32}) (\d+) (\d+) (market|renewable|unmanaged) (\d+|-) ([0-9,\-]+) (weapons\.[^\r\n]{1,240})$')
AUDIT_END = re.compile(re.escape(release.prefix()) + rb'warehouse audit complete ([a-f0-9]{32}) (\d+)$')


def collect_warehouse_audit(lines, session, rows):
    """Return a complete, session-bound read-only audit; never alter stock."""
    total = None
    for line in lines:
        m = AUDIT_ROW.search(line)
        if m and m[1].decode() == session:
            idx, size = int(m[2]), int(m[3])
            if not 1 <= idx <= size <= 20000:
                continue
            try:
                name = m[7].decode('utf8')
                ws = m[6].decode()
                codes = None if ws == '-' else [None if n == '-' else int(n) for n in ws.split(',')]
                if codes is not None and len(codes) != 4:
                    continue
            except (UnicodeError, ValueError):
                continue
            rows[idx] = dict(total=size, item=name, policy=m[4].decode(),
                             count=None if m[5] == b'-' else int(m[5]), wsType=codes)
        end = AUDIT_END.search(line)
        if end and end[1].decode() == session:
            total = int(end[2])
    if total is None or not 0 <= total <= 20000 or len(rows) != total:
        return None
    if any(i not in rows or rows[i]['total'] != total for i in range(1, total+1)):
        return None
    items = [{k:v for k,v in rows[i].items() if k != 'total'} for i in range(1,total+1)]
    if len({r['item'] for r in items}) != total:
        return None
    return dict(session=session, airbase=release.HQ, count=total, items=items)


class DebugBridge:
    def __init__(self, reader, models, clock=time.monotonic):
        self.reader=reader
        self.models=set(models)
        self.clock=clock
        self.token=secrets.token_hex(32)
        self.profile=reader.path.parent.parent
        self.root=self.profile/'StasiDebug'
        self.path=self.root/'request.txt'
        self.lock=threading.Lock()
        self.session=None
        self.pending=None
        self.last=None
        self.ground_results={}
        self.transports={}
        self.flights={}
        self.ferry_groups={}
        self.root.mkdir(parents=True,exist_ok=True)
        self.request_cleanup=False
        self.clear_request()

    def clear_request(self):
        """Retry Windows sharing violations without forgetting a receipt.

        The caller holds the bridge lock (or is constructing the bridge).
        A stale request is never replaced while its cleanup is pending.
        """
        try:
            self.path.unlink(missing_ok=True)
        except PermissionError as exc:
            if getattr(exc, 'winerror', None) not in (32, 33):
                raise
            if not self.request_cleanup:
                logging.warning('DCS is reading the request spool; deferring cleanup: %s', exc)
            self.request_cleanup=True
            return False
        self.request_cleanup=False
        return True

    def _read(self):
        try:
            with self.reader.path.open('rb') as f:
                f.seek(max(0,os.fstat(f.fileno()).st_size-2*1024*1024))
                raw=f.read(2*1024*1024)
        except OSError:
            return []
        end=raw.rfind(b'\n')
        if end<0:
            return []
        # Every report consumed by this bridge and the unit map is tagged.
        return native.read_log(raw[:end+1])

    def _progress(self):
        if self.last['result'] == 'queued':
            return 'Mission queued the request. Waiting for a safe mission tick.'
        try:
            with (self.root/'forward.txt').open('rb') as f:
                raw = f.read(128)
        except OSError:
            raw = b''
        prefix = (self.session+'|'+self.pending['id']+'|').encode()
        if raw.startswith(prefix):
            stage = raw[len(prefix):]
            if stage in (b'queued', b'duplicate', b'limit', b'applied', b'rejected'):
                return 'Hook received '+stage.decode()+'. Waiting for the mission log.'
            if stage in (b'invalid', b'wrong session', b'unavailable', b'no reply'):
                return 'Hook attempted delivery. Mission response was '+stage.decode()+'.'
        return 'No matching hook receipt. Check the hook indicator and DCS log.'

    def startup_gate(self):
        """Hook admission state, bound to the current campaign session."""
        campaign=getattr(self,'campaign',None)
        session=getattr(campaign,'session',None)
        try:
            pulse=self.root/'hook.pulse'
            if not 0<=time.time()-pulse.stat().st_mtime<=15:
                return 'loading'
            raw=(self.root/'startup.state').read_bytes()
            if len(raw)>80:
                return 'loading'
            identity,sep,stage=raw.decode('ascii').partition('|')
            if not sep or not session or stage not in (
                    'loading','restore','hq','warehouse','budget','warehouse_error','enemy','secondary','slots','ready'):
                return 'loading'
            if identity==getattr(campaign,'boot',None) and stage=='restore':
                return stage
            return stage if identity==session else 'loading'
        except (OSError,UnicodeError):
            return 'loading'

    def _status(self,lines=None,snapshot=None):
        if self.request_cleanup:
            self.clear_request()
        if snapshot is None:
            snapshot=self.reader.snapshot()
        if lines is None:
            lines=self._read()
        if isinstance(lines,native.Reports):
            lines=lines.control
        session=None
        for line in reversed(lines):
            m=READY.search(line)
            if m:
                session=m[1].decode()
                break
        if session is not None and session!=self.session:
            if self.pending:
                self.last={**self.pending,'result':'review','detail':'Mission session changed; previous command outcome is not known.'}
            self.pending=None
            self.transports={}
            self.flights={}
            self.ferry_groups={}
            self.ground_results.clear()
            self.session=session
            self.clear_request()
        for line in lines:
            a=ACK.search(line)
            if a and session and a[1].decode()==session and self.pending and a[2].decode()==self.pending['id']:
                result=a[3].decode()
                self.last={**self.pending,'result':result,'detail':a[4].decode('utf-8','replace')}
                if result != 'queued' and self.pending['action'] in GROUND_ACTIONS:
                    # Another tab can submit a new request before the originating
                    # browser polls. Keep a bounded, session-local result by ID.
                    self.ground_results[self.pending['id']] = {
                        'result': result, 'detail': self.last['detail']}
                    if len(self.ground_results) > GROUND_HISTORY_LIMIT:
                        del self.ground_results[next(iter(self.ground_results))]
                if result=='review':
                    # A mission exception may follow a partial mutation.
                    self.clear_request()
                elif result!='queued' or self.pending.get('batch'):
                    # Release only the positively acknowledged purchase.
                    self.pending=None
                    self.clear_request()
            t=TRANSPORT.search(line)
            if t and session and t[1].decode()==session:
                self.transports[t[2].decode()]=t[4].decode()
            group=FERRY_GROUP.search(line)
            if group and session and group[1].decode()==session:
                self.ferry_groups[group[2].decode()]={'flight':int(group[3]),'size':int(group[4])}
            f=FLIGHT.search(line)
            if f and session and f[1].decode()==session:
                self.flights[f[2].decode()]={'id':f[2].decode(),'type':f[3].decode(),'state':f[4].decode()}
        saved,receipts=getattr(self,'saved_receipts',(None,{}))
        if session and saved==session:
            for key,kind in receipts.items():
                self.flights[key]={'id':key,'type':kind,'state':'complete'}
                if self.pending and self.pending['id']==key:
                    self.last={**self.pending,'result':'applied','detail':'Delivery saved.'}
                    self.pending=None
                    self.clear_request()
        self.depot=None
        self.depot_unavailable=set()
        self.depot_sites={}
        if getattr(self,'candidate_session',None)!=session:
            self.candidate_session=session
            self.warehouse_candidates=None
        if session:
            for line in reversed(lines):
                report=DEPOT.search(line)
                if report and report[1].decode()==session:
                    raw=report[2]
                    try:
                        self.depot,self.depot_unavailable=inventory05.parse_report(raw.decode('ascii'))
                    except ValueError:
                        self.depot='blocked'
                    break
        if session and isinstance(self.depot,dict):
            site_prefix=release.prefix()+b'depot site '+session.encode()+b' '
            view=getattr(self,'territory_view',(None,{}))
            eligible={str(s['id']) for s in territory06.SITES if s['kind']=='airbase' and s['owner']!='blue' and view[0]==session and view[1].get(str(s['id']))=='blue'}
            for line in reversed(lines):
                if site_prefix not in line:
                    continue
                key,sep,raw=line.split(site_prefix,1)[1].partition(b' ')
                site=key.decode('ascii','replace')
                if not sep or site not in eligible or site in self.depot_sites:
                    continue
                try:
                    stock,missing=inventory05.parse_report(raw.decode('ascii'))
                    self.depot_sites[site]={k:None if k in missing else v for k,v in stock.items()}
                except ValueError:
                    self.depot_sites[site]=None
                if len(self.depot_sites)==len(eligible):
                    break
        if getattr(self,'audit_session',None)!=session:
            self.audit_session=session
            self.audit_rows={}
            self.audit_written=False
        if session and not self.audit_written:
            audit=collect_warehouse_audit(lines,session,self.audit_rows)
            if audit is not None:
                try:
                    target=self.root/'WarehouseAudit.json'
                    tmp=target.with_suffix('.tmp')
                    tmp.write_text(json.dumps(audit,indent=2,ensure_ascii=True)+'\n',encoding='utf8')
                    os.replace(tmp,target)
                    self.audit_written=True
                    self.audit_rows={}
                except OSError as exc:
                    logging.warning('Warehouse audit export failed: %s',exc)
        if session and getattr(self,'warehouse_candidates',None) is None:
            candidate_prefix=release.prefix()+b'warehouse candidates '+session.encode()+b' '
            for line in reversed(lines):
                if candidate_prefix in line:
                    try:
                        self.warehouse_candidates=warehouse_catalog.parse_audit(
                            line.split(candidate_prefix,1)[1].decode('ascii').strip())
                    except ValueError:
                        self.warehouse_candidates={'status':'invalid','items':[]}
                    break
        if snapshot.get("release") in release.MARKET:
            market03.refresh(self)
        landing=landing_status(lines,session)
        airfield=airfield_status(lines,session)
        arrival=arrival_status(lines,session)
        runway=runway_manifest(lines,session)
        testing=landing['state'] in ('running','review','clearing')
        live=bool(session and snapshot.get('release')==release.CURRENT and snapshot.get('status')=='recent')
        view=getattr(self,'economy_view',None)
        gate=self.startup_gate()
        ready=bool(view and view[0]==session and getattr(getattr(self,'campaign',None),'loaded',False) and gate=='ready')
        overdue=bool(self.pending and self.clock()-self.pending['sent']>90)
        last=self.last
        if self.pending and last['result']!='review':
            progress = self._progress()
            if overdue:
                last = {**self.pending, 'result':'review',
                        'detail':progress+' No final acknowledgement after 90s. Do not resend.'}
            else:
                last = {**last, 'detail':progress}
        observation = (last['id'],last['result'],last['detail']) if last else None
        if observation and observation != getattr(self, '_observed', None):
            logging.info('Debug id=%s result=%s detail=%s', *observation)
            self._observed = observation
        return {'session':session,'startup':gate,'admitted':live and ready,'enabled':live and ready and self.pending is None and not self.request_cleanup,'live':live,'pending':self.pending is not None,
                'control_enabled':live and ready and self.pending is None and not self.request_cleanup,'airfield':airfield,'arrival_module':arrival,'runway_manifest':runway,
                'last':last,'flights':list(self.flights.values())[-10:],
                'suppliers':list(SUPPLIERS),'landing_tests':landing,
                'message':('Loading campaign — slots and orders locked until Campaign READY.' if live and not ready else
                    'Outcome uncertain. Inspect logs before restarting the mission.' if self.pending and last['result']=='review' else
                    'Waiting for DCS to release the previous request file. Orders temporarily disabled.' if self.request_cleanup else
                    'Awaiting mission acknowledgement' if self.pending else
                    'Ordinary deliveries remain available.' if testing else
                    'Mission reporting. Hook delivery is confirmed by the queued acknowledgement. '+release.CURRENT+' fleet edits are saved.' if live else
                    'Host '+release.CURRENT+' and unpause; waiting for a recent mission heartbeat.')}

    def enemy_presence(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)):
            return None
        pattern=re.compile(re.escape(release.prefix())+rb'red presence ([a-f0-9]{32}) (\d+) (\d+) (\d+) (\d+) (\d+)(?: ([a-z]+) ([a-z]+) (\d{1,4}) (\d{1,4}) (\d{1,10}) (\d{1,10}))?\r?$')
        for line in reversed(lines):
            m=pattern.search(line)
            if m and m[1].decode()==session:
                seconds,pending,verified,airborne,missing=map(int,m.groups()[1:6])
                if not -15<=elapsed-seconds<=25 or airborne>verified or max(pending,verified,missing)>250:
                    return None
                result=dict(seconds=seconds,pending=pending,verified=verified,airborne=airborne,missing=missing)
                if m[7]:
                    result.update(cruise=m[7].decode(),ballistic=m[8].decode(),
                                  cruiseCount=int(m[9]),ballisticCount=int(m[10]),
                                  cruiseAt=int(m[11]),ballisticAt=int(m[12]))
                return result
        return None

    def airbase_bounds(self, session, lines):
        """Native simulator game-zone geometry; never reuse another session."""
        if not session:
            return {}
        pattern=re.compile(re.escape(release.prefix())+rb'airbase bounds ([a-f0-9]{32}) ([^\r\n]{1,16000})\r?$')
        sites={s['id']:s for s in territory06.SITES if s['kind']=='airbase'}
        for line in reversed(lines):
            m=pattern.search(line)
            if not m or m[1].decode()!=session:
                continue
            result={}
            for raw in ([] if m[2]==b'none' else m[2].split(b'|')):
                if not re.fullmatch(rb'-?\d+(?::-?\d+){11}',raw):
                    return {}
                ident,x,z,r,*coords=map(int,raw.split(b':'))
                site=sites.get(ident)
                if not site or ident in result or not 0<r<12000 or (x-site['x'])**2+(z-site['z'])**2>12000**2:
                    return {}
                vertices=[coords[i:i+2] for i in range(0,8,2)]
                if len(set(map(tuple,vertices)))!=4 or any((a-x)**2+(b-z)**2>(r+1)**2 for a,b in vertices):
                    return {}
                result[ident]=dict(x=x,z=z,radius=r,shape=2,vertices=vertices)
            return result
        return {}

    def deploy_zones(self,session,lines):
        """Latest complete live marker polygon report from this mission."""
        prefix=re.escape(release.prefix())
        index=re.compile(prefix+rb'deploy zones ([a-f0-9]{32}) (\d+) (none|[\d,]+)\r?$')
        row=re.compile(prefix+rb'deploy zone ([a-f0-9]{32}) (\d+) (\d+) (\d+) (\d+) ([\d,:-]+|none) ([\d,:-]+|none)\r?$')
        wanted=None
        result={}
        for line in reversed(lines):
            if wanted is None:
                m=index.search(line)
                if not m or m[1].decode()!=session: continue
                seq=m[2];ids=[] if m[3]==b'none' else list(map(int,m[3].split(b',')))
                if not ids: return []
                wanted=set(ids)
                if len(wanted)!=len(ids) or any(not 1<=i<=128 for i in ids): return []
                continue
            m=row.search(line)
            if not m or m[1].decode()!=session or m[2]!=seq: continue
            ident,site,revision=map(int,m.group(3,4,5))
            if ident not in wanted or ident in result or not 0<=site<=ground06.FARP_SITE_OFFSET+ground06.LIMIT or not 1<=revision<=1000000000: continue
            try:
                if native.lib:
                    points=native.zone_points(m[6],3)
                    hull=native.zone_points(m[7],2)
                else:
                    points=[] if m[6]==b'none' else [list(map(int,p.split(b':'))) for p in m[6].split(b',')]
                    hull=[] if m[7]==b'none' else [list(map(int,p.split(b':'))) for p in m[7].split(b',')]
                    if len(points)>256 or any(len(p)!=3 or not 1<=p[0]<=16 or max(abs(p[1]),abs(p[2]))>1000000 for p in points): return []
                    if len(hull)>16 or any(len(p)!=2 or max(map(abs,p))>1000000 for p in hull): return []
                result[ident]=dict(id=ident,site=site,revision=revision,points=[dict(corner=c,x=x,z=z) for c,x,z in points],vertices=hull)
            except ValueError: return []
            if set(result)==wanted: return [result[i] for i in sorted(result)]
        return []

    def airbase_layouts(self,session,lines):
        if not session: return {}
        pattern=re.compile(re.escape(release.prefix())+rb'airbase layout ([a-f0-9]{32}) (\d+) ([^\r\n]{1,16000})\r?$')
        sites={s['id']:s for s in territory06.SITES if s['kind']=='airbase'}
        result={}
        for line in reversed(lines):
            match=pattern.search(line)
            if not match or match[1].decode()!=session: continue
            ident=int(match[2]);site=sites.get(ident)
            if not site or ident in result: continue
            if native.lib:
                decoded=native.layout(match[3],site)
                if decoded is not NotImplemented:
                    if decoded is not None:
                        result[ident]=decoded
                    continue
            runways=[];parking=[]
            try:
                for row in match[3].decode('ascii').split('|'):
                    kind,*parts=row.split(':')
                    values=list(map(int,parts));x,z=values[:2]
                    if (x-site['x'])**2+(z-site['z'])**2>15000**2: continue
                    if kind=='r' and len(values)==5:
                        _,_,course,length,width=values
                        if abs(course)<=10000 and 0<length<=10000 and 0<width<=1000:
                            runways.append(dict(x=x,z=z,course=course/1000,length=length,width=width))
                    elif kind=='p' and len(values)==2: parking.append(dict(x=x,z=z))
                if len(runways)+len(parking)<=300: result[ident]=dict(runways=runways,parking=parking)
            except (ValueError,IndexError): continue
        return result

    def enemy_objectives(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)):
            return []
        pattern=re.compile(re.escape(release.prefix())+rb'red objectives ([a-f0-9]{32}) (\d{1,9}) ([^\r\n]{1,4000})\r?$')
        token=re.compile(rb'(combat|recon|logistics|queue|reuse):(cap|qrf|strike|sead|escort|recon|delivery|capacity):(\d{1,6}):(\d{1,3}):([a-z-]{1,40}):([a-z-]{1,50})')
        sites={s['id'] for s in territory06.SITES}
        for line in reversed(lines):
            m=pattern.search(line)
            if not m or m[1].decode()!=session:
                continue
            if not -15<=elapsed-int(m[2])<=30:
                return []
            result=[]
            for raw in ([] if m[3]==b'none' else m[3].split(b'|')):
                t=token.fullmatch(raw)
                if not t or len(result)>=32 or int(t[3]) not in sites|{0} or int(t[4])>100:
                    return []
                result.append(dict(domain=t[1].decode(),action=t[2].decode(),site=int(t[3]),score=int(t[4]),status=t[5].decode(),reason=t[6].decode()))
            return result
        return []

    def blue_intelligence(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)):
            return None
        pattern=re.compile(re.escape(release.prefix())+rb'blue intel ([a-f0-9]{32}) (\d+) (\d+) (\d+) (\d+) (\d+) (\d+) (\d+) (\d+)\r?$')
        for line in reversed(lines):
            m=pattern.search(line)
            if m and m[1].decode()==session:
                at,checked,available,total,located,identified,shots,hits=map(int,m.groups()[1:])
                if not -15<=elapsed-at<=30 or not 0<=available<=checked<=32 or not 0<=located<=total<=512 or not 0<=identified<=total or max(shots,hits)>1000000:
                    return None
                return dict(seconds=at,checked=checked,available=available,contacts=total,
                            located=located,identified=identified,shots=shots,hits=hits)
        return None

    def red_intelligence(self,session,elapsed,lines):
        """Bounded native snapshot; no object census or previous session leakage."""
        if not session or not isinstance(elapsed,(int,float)):
            return None
        pattern=re.compile(re.escape(release.prefix())+rb'red intel ([a-f0-9]{32}) ((?:[0-9]+ ){9})([^\r\n]{1,24000})\r?$')
        token=re.compile(rb'(\d+):(\d+):([01]):([01]):([A-Za-z0-9_.-]{1,64}):([A-Za-z0-9_.-]{1,64}):(-?\d+|-):(-?\d+|-)(?::([01]))?')
        for line in reversed(lines):
            m=pattern.search(line)
            if not m or m[1].decode()!=session:
                continue
            at,observers,checked,available,total,located,identified,shots,hits=map(int,m[2].split())
            if not -15<=elapsed-at<=30 or not 0<=available<=checked<=min(32,observers) or not 0<=located<=total<=512 or not 0<=identified<=total or max(shots,hits)>1000000:
                return None
            contacts=[]
            seen=set()
            for raw in ([] if m[3]==b'none' else m[3].split(b'|')):
                t=token.fullmatch(raw)
                if not t:
                    return None
                ident,age,visible,known=map(int,t.groups()[:4])
                if ident in seen or age>60 or (t[7]==b'-')!=(t[8]==b'-'):
                    return None
                seen.add(ident)
                x,z=(None,None) if t[7]==b'-' else (int(t[7]),int(t[8]))
                if x is not None and max(abs(x),abs(z))>=10000000:
                    return None
                contacts.append(dict(id=ident,age=age,visible=bool(visible),identified=bool(known),
                    type=t[5].decode() if known and t[5]!=b'-' else None,
                    source=t[6].decode() if t[6]!=b'-' else None,x=x,z=z,
                    ranged=None if t[9] is None else t[9]==b'1'))
            if len(contacts)!=min(total,100):
                return None
            return dict(seconds=at,observers=observers,checked=checked,available=available,
                        contacts=total,located=located,identified=identified,shots=shots,hits=hits,rows=contacts)
        return None

    def enemy_sector_alerts(self,session,elapsed,lines):
        """Own-site disturbance only; never a located hostile report."""
        if not session or not isinstance(elapsed,(int,float)):
            return []
        pattern=re.compile(re.escape(release.prefix())+rb'red sector alert ([a-f0-9]{32}) (\d{1,6}) (\d{1,9}) (unlocated-air|own-hit)\r?$')
        result={}
        for line in lines:
            m=pattern.search(line)
            if m and m[1].decode()==session:
                site,at=int(m[2]),int(m[3])
                if -15<=elapsed-at<900 and (site not in result or at>=result[site]['seconds']):
                    result[site]=dict(site=site,seconds=at,reason=m[4].decode())
        return sorted(result.values(),key=lambda row:(-row['seconds'],row['site']))

    def enemy_live_flights(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)):
            return {}
        pattern=re.compile(re.escape(release.prefix())+rb'red live flight ([a-f0-9]{32}) (\d{1,12}) (airborne|returning|departing|landed|retiring|planned|registering) (\d+) (\d+) (-?\d+)(?: (cap|qrf|strike|sead|escort|recon|delivery|awacs) (\d+)(?: (cap|qrf|strike|bomber|recon|delivery|returning|awacs) (routine|priority) (\d+) (\d+) (\d+))?)?(?: (response-unsafe|alert-expired|sam-avoidance|sam-detected|sam-diverted|sam-return-diverted))?(?: group=([\w-]+) loadout=([\w-]+))?(?: route=(\d{1,9}),(\d{1,4}),(direct|detour))?\r?$')
        result={}
        for line in lines:
            m=pattern.search(line)
            if m and m[1].decode()==session:
                at,age,fuel=map(int,m.groups()[3:6])
                if -15<=elapsed-at<=25 and 0<=age<=86400 and -1<=fuel<=200:
                    result[m[2].decode()]=dict(phase=m[3].decode(),seconds=at,airborneInterval=age,fuel=fuel)
                    if m[7] is not None:
                        result[m[2].decode()].update(job=m[7].decode(),site=int(m[8]))
                    if m[9] is not None:
                        altitude,speed,station=map(int,m.groups()[10:13])
                        if 0<=altitude<=50000 and 0<speed<=1500 and 0<station<=1500:
                            result[m[2].decode()]['routePlan']=dict(role=m[9].decode(),urgency=m[10].decode(),altitude=altitude,speed=speed,station=station)
                            if m[17] is not None:
                                result[m[2].decode()]['routePlan'].update(
                                    metres=int(m[17]),points=int(m[18]),path=m[19].decode())
                    if m[14] is not None:
                        result[m[2].decode()]['returnReason']=m[14].decode()
                    if m[15] is not None:
                        result[m[2].decode()].update(group=m[15].decode(),loadout=m[16].decode())
        return result

    def enemy_operation_plans(self,session,elapsed,lines):
        """Current native coordination phase; checkpoints own the outcome."""
        if not session or not isinstance(elapsed,(int,float)):
            return {}
        pattern=re.compile(re.escape(release.prefix())+rb'red operation ([a-f0-9]{32}) (\d{1,9}) (\d{1,6}) (\d+) (resolved|transport|held-threat|support-active|needs-support|support-cooldown|awaiting-recon|inconclusive|ready|ground-moving|ground-holding|ground-verifying|ground-contested|ground-stalled|ground-rerouting) ([0-2])\r?$')
        result={}
        for line in lines:
            m=pattern.search(line)
            if m and m[1].decode()==session:
                at=int(m[4])
                if -15<=elapsed-at<=25:
                    result[m[2].decode()]=dict(site=int(m[3]),seconds=at,phase=m[5].decode(),supportAttempts=int(m[6]))
        return result

    def enemy_hold_reasons(self,session,lines):
        """Current-session native launch failure detail, never a save outcome."""
        if not session:
            return {}
        pattern=re.compile(re.escape(release.prefix())+rb'red hold reason ([a-f0-9]{32}) (\d{1,12}) ([^\r\n]{1,240})\r?$')
        result={}
        for line in lines:
            m=pattern.search(line)
            if m and m[1].decode()==session:
                result[m[2].decode()]=m[3].decode('utf8','replace')
        return result

    def civilian_status(self,session,lines=None):
        pattern=re.compile(re.escape(release.prefix())+rb'civilian status ([a-f0-9]{32}) (\d+) (\d+) (\d+) (\d+) (\d+) (\d+) ([a-z_]+)\r?$')
        for line in reversed(self._read() if lines is None else lines):
            m=pattern.search(line)
            if m and m[1].decode()==session:
                return dict(zip(('cargo','jet','light','spawned','rejected','removed','state'),
                                [int(m[i]) for i in range(2,8)]+[m[8].decode()]))
        return None

    def garrison_details(self,session,lines=None):
        pattern=re.compile(re.escape(release.prefix())+rb'garrison detail ([a-f0-9]{32}) (\d+) ([a-z]+) (\d+) (\d+) ([a-z_]+)\r?$')
        result={}
        for line in reversed(self._read() if lines is None else lines):
            m=pattern.search(line)
            if m and m[1].decode()==session:
                result.setdefault(m[2].decode(),dict(phase=m[3].decode(),loaded=int(m[4]),desired=int(m[5]),reason=m[6].decode()))
        return result

    def garrison_status(self,session,lines=None):
        pattern=re.compile(re.escape(release.prefix())+rb'garrison status ([a-f0-9]{32}) (\d+) (\d+) (\d+)\r?$')
        for line in reversed(self._read() if lines is None else lines):
            m=pattern.search(line)
            if m and m[1].decode()==session:
                return dict(active=int(m[2]),cleared=int(m[3]),review=int(m[4]))
        return None

    def fire_orders(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)): return {}
        prefix=re.escape(release.prefix())+rb'fire '
        index=re.compile(prefix+rb'orders ([a-f0-9]{32}) (\d+) ([0-9,]+|none)\r?$')
        row=re.compile(prefix+rb'order ([a-f0-9]{32}) (\d+) (\d+) ([-0-9:,]+)\r?$')
        for i in native.reverse_indices(lines,b'fire'):
            m=index.search(lines[i])
            if not m or m[1].decode()!=session: continue
            if not -15<=elapsed-int(m[2])<=30 or m[3]==b'none': return {}
            ids=m[3].split(b',')
            if len(ids)>ground06.LIMIT or len(ids)!=len(set(ids)): return {}
            result={}
            for line in reversed(lines[max(0,i-ground06.LIMIT-10):i]):
                r=row.search(line)
                if not r or r[1]!=m[1] or r[2]!=m[2] or r[3] not in ids: continue
                try:
                    unit=int(r[3])
                    if not 1<=unit<=ground06.LIMIT: return {}
                    if unit in result: continue
                    pts=[]
                    for token in r[4].split(b','):
                        x,z=map(int,token.split(b':'))
                        if abs(x)>1000000 or abs(z)>1000000: return {}
                        pts.append(dict(x=x,z=z))
                    if not 1<=len(pts)<=8: return {}
                    result[unit]=pts
                except ValueError: return {}
            return result if len(result)==len(ids) else {}
        return {}

    def capture_routes(self,session,elapsed,lines):
        if not session or not isinstance(elapsed,(int,float)): return []
        prefix=re.escape(release.prefix())+rb'capture '
        index=re.compile(prefix+rb'routes ([a-f0-9]{32}) (\d+) ([a-f0-9,]+|none)\r?$')
        row=re.compile(prefix+rb'route ([a-f0-9]{32}) (\d+) (\d+) ([a-f0-9]{32}) (\d+) (pending|missing|landing|flying) (\d+) ([-0-9:]+) ([-0-9:,]+)\r?$')
        def point(raw):
            x,z,y=map(int,raw.split(b':'))
            if abs(x)>1000000 or abs(z)>1000000 or not -1000<=y<=30000: raise ValueError()
            return dict(x=x,z=z,y=y)
        for i in native.reverse_indices(lines,b'capture'):
            m=index.search(lines[i])
            if not m or m[1].decode()!=session: continue
            seconds=int(m[2])
            if not -15<=elapsed-seconds<=30 or m[3]==b'none': return []
            jobs=m[3].split(b',')
            if not 1<=len(jobs)<=4 or len(set(jobs))!=len(jobs): return []
            result={}
            for line in reversed(lines[max(0,i-100):i]):
                r=row.search(line)
                if not r or r[1]!=m[1] or r[2]!=m[2] or r[4] not in jobs or r[4] in result: continue
                try:
                    site=int(r[3]); revision=int(r[5]); nxt=int(r[7])
                    pts=[point(p) for p in r[9].split(b',')]
                    if str(site) not in territory06.opening() or revision<1 or not 2<=nxt<=len(pts)<=14: return []
                    result[r[4]]=dict(site=site,job=r[4].decode(),revision=revision,status=r[6].decode(),nextPoint=nxt,position=point(r[8]),waypoints=pts,seconds=seconds)
                except ValueError: return []
            return [result[j] for j in jobs] if len(result)==len(jobs) else []
        return []

    def capture_status(self,session,lines=None):
        source=self._read() if lines is None else lines
        status=re.compile(re.escape(release.prefix())+rb'capture status ([a-f0-9]{32}) (\d+) (\d+) (\d+)\r?$')
        blocked=re.compile(re.escape(release.prefix())+rb'capture blocked ([a-f0-9]{32}) (\d+) ([a-z_]+=\d+)\r?$')
        found=None
        seen={}
        # The mission emits a full bounded blocker snapshot after each status.
        for line in source:
            m=status.search(line)
            if m and m[1].decode()==session:
                found=dict(armed=int(m[2]),eligible=int(m[3]),hold=int(m[4]),blocked=[])
                seen={}
            b=blocked.search(line)
            if found is not None and b and b[1].decode()==session:
                seen[int(b[2])]=b[3].decode()
        if found is None:
            return None
        found['blocked']=[dict(id=site,reason=seen[site]) for site in sorted(seen)[:6]]
        return found

    def status(self):
        with self.lock:
            return self._status()

    def submit(self, q, expected_session=None):
        if not isinstance(q,dict) or set(q)!={'action','kind','quantity'}:
            raise ValueError('Invalid debug request')
        action,kind,qty=q['action'],q['kind'],q['quantity']
        if action not in ACTIONS or not isinstance(kind,str) or not KIND.fullmatch(kind) or type(qty) is not int or not 1<=qty<=10:
            raise ValueError('Invalid action, aircraft or quantity (1–10)')
        if action in ('recover','repair'):
            if not re.fullmatch(r'g?[1-9][0-9]{0,3}',kind) or int(kind.lstrip('g'))>ground06.LIMIT or qty!=1:
                raise ValueError('Invalid recovery identity')
        elif action=='reload':
            if kind not in ('Arrival','Rollback') or qty!=1:
                raise ValueError('Invalid module control')
        elif action=='airfield':
            if kind not in ('Normal','Silent','RapidOn','RapidOff',*RUNWAY_COMMANDS,'RunwayAuto','AlignOn','AlignOff') or qty!=1:
                raise ValueError('Invalid airfield control')
        elif action=='landing_tests':
            if kind not in ('All','AllNormal','AllSilent','OccupiedNormal','OccupiedSilent','PairC130J','PairC130','PairIL76','PairC17') or qty!=1:
                raise ValueError('Choose a landing test mode')
        elif action=='supplier':
            if kind not in SUPPLIERS or qty!=1:
                raise ValueError('Choose one supported supplier')
        elif action=='aircraft' and qty!=1:
            raise ValueError('One aircraft delivery per request')
        elif kind not in self.models:
            raise ValueError('Aircraft is not in the reference catalogue')
        return self._send(expected_session,action,kind,qty)

    def commander_ground(self,q,expected_session):
        from ground06 import commander_order
        action,cargo=commander_order(q)
        return self._send(expected_session,action,'Map',1,map_cargo=cargo,capture_order=q if action=='capture' else None)

    def purchase(self, q, expected_session, config, free=False):
        return self._send(expected_session,None,None,1,config,q,free=free)

    def claim_owned_dispatch(self,expected_session):
        """One-way in-process activation; launcher must ensure sole OS owner."""
        with self.lock:
            if (getattr(self,'_dispatch_owner',None) is not None or self.session!=expected_session
                    or not isinstance(expected_session,str) or not re.fullmatch(r'[0-9a-f]{32}',expected_session)
                    or self.pending is not None or self.path.exists() or self.path.with_suffix('.tmp').exists()):
                raise RuntimeError('Bridge ownership unavailable')
            self._dispatch_owner=object()
            self._dispatch_session=expected_session
            return self._dispatch_owner

    def submit_owned_airfield(self,kind,expected_session,request_id,permit,*,owner):
        """Trusted local authority only; not a browser or legacy submit route."""
        if (not isinstance(kind,str) or kind not in ('Normal','Silent','RapidOn','RapidOff',*RUNWAY_COMMANDS,'RunwayAuto','AlignOn','AlignOff')
                or not isinstance(expected_session,str) or not re.fullmatch(r'[0-9a-f]{32}',expected_session)
                or not isinstance(request_id,str) or not re.fullmatch(r'[0-9a-f]{32}',request_id)
                or not callable(permit)):
            raise ValueError('Invalid owned airfield request')
        return self._send(expected_session,'airfield',kind,1,_owned=(request_id,permit,owner))

    def _send(self,expected_session,action,kind,qty,config=None,order=None,free=False,_owned=None,map_cargo=None,capture_order=None):
        with self.lock:
            active=getattr(self,'_dispatch_owner',None)
            if ((active is not None and _owned is None) or
                    (_owned is not None and (active is None or _owned[2] is not active
                                             or expected_session!=self._dispatch_session))):
                raise RuntimeError('Bridge dispatcher ownership fenced')
            state=self._status()
            if expected_session is not None and expected_session!=state['session']:
                raise RuntimeError('Mission changed. Refresh the Debug tab before submitting.')
            if not (state['control_enabled'] if action=='airfield' else state['enabled']):
                raise RuntimeError(state['message'])
            if action in ('recover','repair'):
                campaign=getattr(self,'campaign',None)
                if not campaign or self.reader.snapshot().get('release')!=release.CURRENT:
                    raise RuntimeError('Current campaign is not ready')
                census=unitmap07.latest(self._read(),state['session'],self.reader.snapshot().get('elapsed'),True)
                units=census['units'] if census else []
                field='repair' if action=='repair' else 'refund'
                if kind.startswith('g'):
                    members=[u for u in units if u['side']==2 and u['category']=='ground' and u['group']=='Stasi Blue Ground '+kind[1:]]
                    if action=='repair': members=[u for u in members if u['health']<10000]
                    eligible=bool(census and not census['limited'] and members and all(u['id'] and u[field]>0 for u in members))
                else:
                    eligible=any(u['id']==int(kind) and u[field]>0 for u in units)
                if not eligible:
                    raise RuntimeError('Equipment is not currently eligible for this action. Refresh map.')
            if _owned is None:
                request_id=secrets.token_hex(16)
            else:
                request_id,permit,owner=_owned
                if (action!='airfield' or config is not None or qty!=1 or self.session!=expected_session
                        or (self.last and self.last.get('id')==request_id)
                        or self.path.exists() or self.path.with_suffix('.tmp').exists()
                        or permit() is not True):
                    raise RuntimeError('Owned publication fenced or bridge not clear')
            if config is not None:
                if self.reader.snapshot().get('release') != release.CURRENT:
                    raise RuntimeError('Host Foundation '+release.CURRENT+' for Market orders.')
                if isinstance(order,dict) and order.get('basket') and order.get('kind')!='Supplies':
                    warehouse_catalog.require_ready(self.depot,self.depot_unavailable,order['basket'])
                action,kind=market03.prepare(self,config,order,request_id,free=free)
            if capture_order is not None:
                from manage04 import CONFIG
                market03.prepare_capture(self,CONFIG,capture_order,request_id)
            if action=='reload' and kind=='Arrival':
                payload=arrival_source()
                # Bind source to the exact session and request; stale files
                # cannot authorize a different request. Publish before request.
                target=self.root/'arrival-reload.txt'
                stage=target.with_suffix('.tmp')
                stage.write_bytes(f'{self.session}|{request_id}\n'.encode('ascii')+payload)
                os.replace(stage,target)
            if config is not None or capture_order is not None:
                campaign=getattr(self,'campaign',None)
                if campaign and campaign.session==self.session: campaign.publish_player_budget()
            tail='|'+map_cargo if map_cargo is not None else ''
            if config is not None and action=='supplier':
                tail='|'+inventory05.counts(order['basket'])
            elif config is not None and action=='aircraft':
                tail='|batch'
            wire=f'{self.session}|{request_id}|{action}|{kind}|{qty}{tail}\n'
            tmp=self.path.with_suffix('.tmp')
            try:
                if _owned is None:
                    tmp.write_bytes(wire.encode('ascii'))
                    os.replace(tmp,self.path)
                else:
                    # Preserve exact identity. The authority owns this bridge
                    # exclusively; check the fresh guard immediately before publish.
                    with tmp.open('xb') as stage:
                        try:
                            stage.write(wire.encode('ascii'))
                        except BaseException:
                            stage.close()
                            tmp.unlink(missing_ok=True)
                            raise
                    try:
                        if permit() is not True or self.path.exists():
                            raise RuntimeError('Owned publication denied before send')
                        os.replace(tmp,self.path)
                    finally:
                        tmp.unlink(missing_ok=True)
            except OSError:
                if config is not None or capture_order is not None:
                    self.book['orders'][-1]['status']='rejected'
                    market03.save(self)
                    if campaign and campaign.session==self.session: campaign.publish_player_budget()
                raise
            logging.info('Debug submitted id=%s action=%s kind=%s qty=%s',request_id,action,kind,qty)
            self.pending={'id':request_id,'action':action,'kind':kind,'quantity':qty,'sent':self.clock()}
            if config is not None and action in ('aircraft','supplier'):
                self.pending['batch']=True
            self.last={**self.pending,'result':'submitted','detail':'Awaiting DCS mission acknowledgement'}
            return self.last

