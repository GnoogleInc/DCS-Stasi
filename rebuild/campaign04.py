"""Syria campaign checkpoints. No browser or mission filesystem access required."""
import hashlib
import world04
import inventory05
from manage04 import Management,verify_orders,MAX
import json
import logging
import os
import re
import secrets
import threading
import time
import zlib
from contextlib import contextmanager

ID = re.compile(r'[0-9a-f]{32}')
ROW = re.compile(r'[aohlr]:[A-Za-z0-9_ /.-]{1,80}')
FINAL = {'collected','complete','lost','rejected','review'}


def checksum(text):
    return '%08x' % zlib.adler32(text.encode('ascii'))


def atomic(path, data):
    tmp = path.with_suffix('.tmp')
    with tmp.open('wb') as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    if tmp.read_bytes()!=data:
        raise OSError('Checkpoint verification failed')
    os.replace(tmp,path)


def validate(data):
    if data['version'] not in (1,2,3):
        raise RuntimeError('Unsupported campaign version. Existing saves preserved.')
    if data['theatre']!='Syria' or type(data['seconds']) is not int or not 0<=data['seconds']<10**9:
        raise ValueError('Invalid campaign header')
    rows=data['fleet'].split('|')
    if not 1<=len(rows)<=250 or not all(ROW.fullmatch(row) for row in rows):
        raise ValueError('Invalid fleet')
    seen=set()
    pending=0
    for o in data['orders']:
        if not ID.fullmatch(o['id']) or o['id'] in seen or o['action'] not in ('supplier','receipt'):
            raise ValueError('Invalid order')
        seen.add(o['id'])
        if o['status']=='restart':
            pending+=1
            if o['action']!='supplier' or o['kind'] not in ('C-130','IL-76MD') or pending>1:
                raise ValueError('Invalid interrupted delivery')
        elif o['status'] not in FINAL:
            raise ValueError('Invalid order state')
        if type(o['cost']) is not int or o['cost']<=0 or not isinstance(o['basket'],dict):
            raise ValueError('Invalid manifest')
    verify_orders(data)
    if data["version"]==3:
        inventory05.validate_stock(data["inventory"])
    if data["version"]>=2:
        world04.valid_world(data)
    return data


def encode(data):
    return json.dumps(data,sort_keys=True,separators=(',',':'),allow_nan=False).encode()


def read(path):
    if path.stat().st_size>MAX:
        raise ValueError('File too large')
    return unpack(json.loads(path.read_bytes()))


def unpack(envelope):
    if not isinstance(envelope,dict) or set(envelope)!={'data','sha256'}:
        raise ValueError('Invalid save')
    data=envelope['data']
    if hashlib.sha256(encode(data)).hexdigest()!=envelope['sha256']:
        raise ValueError('Digest mismatch')
    return validate(data)


# DCS may append invalid UTF-8 after the quoted model. Never decode that suffix.
REFUSAL=re.compile(rb"^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+\s+WARNING\s+APP \(Main\): Rayak: No parking place for '(C-130|IL-76MD)'")
ARRIVAL=re.compile(r'parking ([0-9a-f]{32}) ([0-9a-f]{32}) ([1-9][0-9]{0,5}) (C-130|IL-76MD) (land|missing)')


class Campaign(Management,world04.HostWorld):
    def __init__(self,bridge):
        self.b=bridge
        self.root=bridge.profile/'StasiCampaign'/'Syria'
        self.root.mkdir(exist_ok=True,parents=True)
        self.setup()
        self.packet=bridge.root/'restore.txt'
        self.packet.unlink(missing_ok=True)
        self.parking=bridge.root/'parking.txt'
        self.parking.unlink(missing_ok=True)
        self.arrival=None
        self.boot=self.session=None
        self.message='Damaged selection. Choose a backup or start fresh.' if self.blocked else 'Waiting for Foundation 05c'
        self.pos=0
        self.identity=None
        self.partial=b''
        self.parts={}
        self.latest=0
        self.saved_seconds=None
        self.fallback=False

    def load(self):
        self.fallback=False
        files=self.files(self.root)
        for path in files:
            try:
                return read(path)
            except (ValueError,KeyError,TypeError,AttributeError,RecursionError):
                self.fallback=True
                logging.warning('Damaged save %s',path)
        if files:
            raise RuntimeError('No valid campaign snapshot. Restore a backup before hosting.')
        return dict(seconds=0,fleet='new',orders=[])

    def begin(self,boot,legacy=False):
        self.activate()
        data=self.load()
        session=secrets.token_hex(16)
        flight=next((o['id']+':'+o['kind'] for o in data['orders'] if o['status']=='restart'),'none')
        wire=';'.join([boot,session,str(data['seconds']),data['fleet'],flight])
        if not legacy:
            wire+=';'+ ';'.join(world04.wire(data)+inventory05.restore(data))
        with self.b.lock:
            atomic(self.b.root/('market-'+session+'.json'),encode(dict(session=session,orders=data['orders'])))
            atomic(self.packet,(wire+';'+checksum(wire)).encode('ascii'))
        self.arrival=None
        self.session,self.boot=session,boot
        self.baseline={o["id"]:o["status"] for o in data["orders"]}
        self.parts={}
        self.latest=0
        self.saved_seconds=data['seconds']
        self.message='Loading campaign at %ds'%data['seconds']
        logging.info(self.message)

    def commit(self,seconds,raw):
        rows,results,*extra=raw.split(';')
        outcomes={}
        for pair in results.split('|') if results else []:
            key,state=pair.split(':')
            if not ID.fullmatch(key) or key in outcomes or state not in ('restart','applied','complete','lost','review','rejected'):
                raise ValueError('Invalid or repeated receipt')
            outcomes[key]=state
        if self.saved_seconds is not None and seconds<self.saved_seconds:
            raise ValueError('Campaign clock went backwards')
        with self.b.lock:
            book=json.loads((self.b.root/('market-'+self.session+'.json')).read_bytes())
        if book['session']!=self.session or not set(self.baseline).issubset({o['id'] for o in book['orders']}):
            raise ValueError('Incomplete or mismatched Market journal')
        orders=[]
        for o in book['orders']:
            # The mission snapshot, not a later browser poll, defines this cut.
            if o['id'] in self.baseline and self.baseline[o['id']]!='restart':
                state=self.baseline[o['id']]
            else:
                result=outcomes.get(o['id'])
                if result is None:
                    if o['status']=='rejected':
                        result='rejected'
                    else:
                        continue
                state=('collected' if o['action']=='receipt' else 'restart') if result=='applied' else result
            orders.append(dict(o,status=state))
        stock=inventory05.parse(extra.pop()) if len(extra)==4 else inventory05.stock_for(dict(orders=orders))
        data=validate(dict(version=3,inventory=stock,theatre='Syria',seconds=seconds,fleet=rows,orders=orders,
                           world=world04.snapshot(extra,orders)))
        files=self.files(self.root)
        index=int(files[0].stem[5:])+1 if files else 1
        dest=self.root/('save-%012d.json'%index)
        encoded=encode(dict(data=data,sha256=hashlib.sha256(encode(data)).hexdigest()))
        if len(encoded)>MAX:
            raise ValueError('Campaign exceeds supported size')
        atomic(dest,encoded)
        if read(dest)!=data:
            raise OSError('Checkpoint read-back failed')
        for old in files[4:]:
            old.unlink(missing_ok=True)
        self.saved_seconds=seconds
        self.world_dirty=True
        self.message='Saved at %ds · %s'%(seconds,time.strftime('%H:%M:%S'))
        logging.info('%s %s',self.message,dest)

    def line(self,line):
        marker=b'[STASI-05c] '
        if marker not in line:
            if self.arrival and b"No parking place" in line:
                m=REFUSAL.match(line)
                if m and m[1].decode()==self.arrival[0][3]:
                    self.arrival=(self.arrival[0],True)
            return
        prefix=line.split(marker,1)[0]
        if prefix and b'SCRIPTING' not in prefix:
            return
        text=line.split(marker,1)[1].rstrip(b'\r').decode('ascii','replace')
        if text.startswith('resume '):
            boot,_,tag=text[7:].partition(' ')
            legacy=marker!=b'[STASI-05c] '
            if ID.fullmatch(boot) and (boot!=self.boot or not self.packet.exists()):
                if self.accept_world(tag):
                    self.begin(boot,legacy)
            return
        if not self.session:
            return
        event=ARRIVAL.fullmatch(text)
        if event and event[1]==self.session:
            key=event.groups()[:4]
            if event[5]=='land':
                self.arrival=(key,False)
            elif self.arrival and self.arrival[0]==key:
                _,refused=self.arrival
                self.arrival=None
                if refused:
                    atomic(self.parking,'|'.join(key[:3]).encode('ascii'))
                    logging.info('Rayak parking refusal matched order %s',key[1])
            return
        if text.startswith('restored '+self.session+' '):
            self.packet.unlink(missing_ok=True)
            self.loaded=True
            self.message='Campaign ready · '+text.split('seconds=')[-1]+'s · autosave every 60s'
            logging.info(self.message)
        if not text.startswith('save '+self.session+' '):
            return
        _,_,seq,part,rest=text.split(' ',4)
        seq=int(seq)
        if seq<=self.latest:
            return
        if part!='end':
            if not rest.endswith('!') or len(rest)>701 or not 1<=int(part)<=100:
                raise ValueError('Bad checkpoint chunk')
            self.parts[(seq,int(part))]=rest[:-1]
            return
        fields=rest.split()
        count,seconds,digest=fields[:3]
        request=fields[3] if len(fields)==4 else None
        if not 1<=int(count)<=100:
            raise ValueError('Bad checkpoint size')
        pieces=self.parts
        self.parts={}
        raw=''.join(pieces[seq,i] for i in range(1,int(count)+1))
        if checksum(raw)!=digest:
            raise ValueError('Incomplete mission checkpoint')
        if raw.count(';')!=5:
            raise ValueError('Missing 05c warehouse snapshot')
        self.commit(int(seconds),raw)
        self.latest=seq
        if self.waiting and request==self.waiting:
            self.confirmed=self.waiting
            self.waiting=None
            self.request.unlink(missing_ok=True)

    def poll(self):
        try:
            with self.b.reader.path.open('rb') as f:
                stat=os.fstat(f.fileno())
                identity=(stat.st_dev,stat.st_ino)
                if identity!=self.identity or stat.st_size<self.pos:
                    self.arrival=None
                    self.identity=identity
                    self.pos=0
                    self.partial=b''
                f.seek(self.pos)
                chunk=f.read(1024*1024)
                self.pos=f.tell()
        except FileNotFoundError:
            return
        lines=(self.partial+chunk).split(b'\n')
        self.partial=lines.pop()[-4096:]
        for line in lines:
            try:
                with self.guard:
                    self.line(line)
            except Exception as exc:
                self.message='Save error · '+str(exc)
                logging.exception('Campaign persistence failure')

    def watch(self,stop):
        while True:
            try:
                self.poll()
                with self.guard:
                    self.refresh_world()
                    if self.waiting and time.monotonic()-self.issued>45:
                        self.waiting=None
                        self.request.unlink(missing_ok=True)
                        self.message='Save unconfirmed. Unpause and check the hook before retrying.'
            except OSError as exc:
                self.message='Cannot read DCS log · '+str(exc)
            if stop.wait(1):
                self.poll()
                return


@contextmanager
def autosave(bridge):
    campaign=bridge.campaign=Campaign(bridge)
    campaign.setup_world()
    campaign.refresh_world()
    # Ignore the previous run's log. DCS rotates or truncates at startup.
    try:
        st=bridge.reader.path.stat()
        campaign.pos=st.st_size
        campaign.identity=(st.st_dev,st.st_ino)
    except FileNotFoundError:
        pass
    stop=threading.Event()
    thread=threading.Thread(target=campaign.watch,args=(stop,),daemon=True)
    thread.start()
    try:
        yield
    finally:
        stop.set()
        thread.join()
        campaign.parking.unlink(missing_ok=True)
        campaign.packet.unlink(missing_ok=True)
        campaign.request.unlink(missing_ok=True)
