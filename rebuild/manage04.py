"""Host campaign selection. Switch only during a fresh mission handshake."""
import hashlib
import json
import re
import secrets
import threading
import time
from pathlib import Path
from market03 import LIMITS
import economy05
import territory06
import release

CONFIG=json.loads((Path(__file__).resolve().parents[1]/'src/Commander/CampaignDefaults.json').read_text(encoding='utf8'))
MAX=8*1024*1024
SLOT=re.compile(r'original|[a-f0-9]{16}')
NAME=re.compile(r'save-[0-9]{12}\.json')


def verify_orders(data):
    if set(data)!=({'version','theatre','seconds','fleet','orders'} | ({'world'} if data['version']>=2 else set()) | ({'inventory'} if data['version']>=3 else set()) | ({'economy'} if data['version']>=4 else set()) | ({'territory'} if data['version']==5 else set())) or type(data['version']) is not int or not isinstance(data['orders'],list):
        raise ValueError('Invalid campaign structure')
    funds=CONFIG['starting_cash']-CONFIG['cash_reserve']
    for row in data['fleet'].split('|'):
        if row[2:] not in CONFIG['aircraft_prices']:
            raise ValueError('Unknown aircraft')
    for o in data['orders']:
        if set(o)!={'id','kind','action','basket','mass','cost','status'} or type(o['mass']) is not int:
            raise ValueError('Invalid order structure')
        if o['action']=='supplier':
            if not o['basket'] or o['kind'] not in LIMITS or o['status']=='collected':
                raise ValueError('Invalid freight')
            mass=cost=0
            for sku,n in o['basket'].items():
                entry=CONFIG['catalog'].get(sku)
                if not entry or type(n) is not int or n<=0:
                    raise ValueError('Invalid item')
                mass+=n*entry['mass']
                cost+=n*entry['price']
            if mass>LIMITS[o['kind']]:
                raise ValueError('Excess cargo')
        else:
            allowed=('restart','complete','lost','rejected','review') if o['action']=='aircraft' else ('collected','rejected','review')
            if o['basket'] or o['status'] not in allowed:
                raise ValueError('Invalid collection')
            if o['action']=='aircraft' and CONFIG['aircraft_parking'].get(o['kind']) not in ('plane','large'):
                raise ValueError('Unsupported delivery model')
            mass,cost=0,CONFIG['aircraft_prices'][o['kind']]
        if (cost,mass)!=(o['cost'],o['mass']):
            raise ValueError('Incorrect order total')
        if o['status']!='rejected':
            funds-=cost
    if data['version']==5:
        territory06.validate(data['territory'])
    if data['version']>=4:
        economy05.validate(data['economy'], data['orders'], CONFIG)
    elif funds<0:
        raise ValueError('Negative campaign balance')


class Management:
    def setup(self):
        self.guard=threading.RLock()
        self.base=self.root
        self.selector=self.base/'selection.json'
        self.request=self.b.root/'save-now.txt'
        self.request.unlink(missing_ok=True)
        self.waiting=None
        self.confirmed=None
        self.loaded=False
        self.history_cache={}
        self.blocked=False
        self.selection=dict(active='original',next=None)
        if self.selector.exists():
            try:
                selected=json.loads(self.selector.read_bytes())
                self.root=self.folder(selected['active'])
                pending=selected['next']
                if pending is not None:
                    self.folder(pending['slot'])
                    if not isinstance(pending['reason'],str):
                        raise ValueError('Invalid selection')
                self.selection=selected
            except (OSError,ValueError,TypeError,KeyError,RecursionError):
                self.blocked=True
                self.root=self.base
        self.revision=secrets.token_hex(12)

    def folder(self,key):
        if not isinstance(key,str) or not SLOT.fullmatch(key):
            raise ValueError('Invalid campaign')
        folder=self.base if key=='original' else self.base/key
        if not folder.is_dir() or folder.is_symlink():
            raise ValueError('Campaign folder missing or redirected')
        return folder

    def select(self,active,pending):
        from campaign04 import atomic,encode
        new=dict(active=active,next=pending)
        if self.blocked:
            if not pending:
                raise RuntimeError('Select a verified backup or a new campaign.')
            atomic(self.base/('selection-damaged-'+secrets.token_hex(6)+'.json'),self.selector.read_bytes())
        atomic(self.selector,encode(new))
        self.blocked=False
        self.selection=new
        self.world_dirty=True
        self.revision=secrets.token_hex(12)

    def activate(self):
        from campaign04 import read
        if self.blocked:
            raise RuntimeError('Damaged campaign selection. Choose Load, Import or New campaign.')
        pending=self.selection['next']
        if pending:
            folder=self.folder(pending['slot'])
            if pending['reason']!='New campaign':
                read(folder/'save-000000000001.json')
            self.select(pending['slot'],None)
            self.root=folder
        self.loaded=False
        self.waiting=self.confirmed=None
        self.request.unlink(missing_ok=True)
        self.revision=secrets.token_hex(12)

    def files(self,folder):
        return sorted((p for p in folder.glob('save-*.json') if NAME.fullmatch(p.name) and not p.is_symlink()),reverse=True)

    def history(self):
        from campaign04 import read
        active=self.selection['active']
        slots=[active]+[p.name for p in self.base.iterdir() if p.is_dir() and SLOT.fullmatch(p.name) and p.name!=active and not p.is_symlink()]
        if active!='original':
            slots.append('original')
        rows=[]
        for slot in slots:
            if self.selection['next'] and slot==self.selection['next']['slot']:
                continue
            for p in self.files(self.folder(slot)):
                st=p.stat()
                key=(p,st.st_mtime_ns,st.st_size)
                if key not in self.history_cache:
                    row=dict(id=slot+'/'+p.name,time=st.st_mtime,valid=False)
                    try:
                        d=read(p)
                        row.update(valid=True,stands=len(d.get('world',{}).get('stands',{})),airborne=bool(d.get('world',{}).get('flight')),seconds=d['seconds'],available=sum(r.startswith('a:') for r in d['fleet'].split('|')),orders=len(d['orders']))
                        e=economy05.initial(d,CONFIG)
                        row.update(cash=e['cash'],defeated=e['defeated'])
                    except (KeyError,ValueError,TypeError,AttributeError,RuntimeError,OSError,RecursionError):
                        pass
                    self.history_cache[key]=row
                rows.append(dict(self.history_cache[key],active=slot==active))
        if len(self.history_cache)>len(rows)+16:
            self.history_cache.clear()
        return sorted(rows,key=lambda r:(r['active'],r['time'],r['id']),reverse=True)

    def describe(self):
        with self.guard:
            return dict(revision=self.revision,session=self.session,active=self.selection['active'],
                        release=release.CURRENT,saveDirectory=str(self.root),
                        archiveDirectory=str(self.archive_root),
                        pending=self.selection['next'],waiting=self.waiting,confirmed=self.confirmed,
                        loaded=self.loaded,history=self.history(),message=self.message)

    def command(self,q):
        from campaign04 import atomic,encode,read,unpack
        with self.guard:
            if not isinstance(q,dict) or q.get('revision')!=self.revision or q.get('session')!=self.session:
                raise RuntimeError('Campaign changed. Refresh and try again.')
            action=q.get('action')
            if action=='time':
                if not hasattr(self,'host_folder'):
                    raise RuntimeError('Mission preparation is unavailable.')
                self.stage_clock(q.get('seconds'))
                return dict(message='Mission time set for next host. Save before leaving the current mission, then rehost the displayed file.')
            if action=='save':
                if getattr(self,'economy',{}).get('defeated'):
                    raise RuntimeError('Campaign defeated; final save is preserved.')
                if not self.loaded or self.waiting:
                    raise RuntimeError('Wait for the active mission and any outstanding save.')
                token=secrets.token_hex(16)
                atomic(self.request,(self.session+'|'+token).encode('ascii'))
                self.waiting=token
                self.issued=time.monotonic()
                return dict(request=token)
            if action=='cancel':
                self.select(self.selection['active'],None)
                return dict(message='Selection cancelled. Current campaign will continue.')
            data=None
            if action in ('load','export'):
                ident=q.get('id')
                if not any(r['id']==ident and r['valid'] for r in self.history()):
                    raise RuntimeError('Save unavailable or damaged.')
                slot,name=ident.split('/')
                data=read(self.folder(slot)/name)
                if action=='export':
                    return dict(data=data,sha256=hashlib.sha256(encode(data)).hexdigest())
                reason='Load '+ident
            elif action=='import':
                data=unpack(q['file'])
                reason='Imported save'
            elif action=='new':
                reason='New campaign'
            else:
                raise ValueError('Invalid campaign action')
            slot=secrets.token_hex(8)
            folder=self.base/slot
            folder.mkdir()
            if data is not None:
                dest=folder/'save-000000000001.json'
                atomic(dest,encode(dict(data=data,sha256=hashlib.sha256(encode(data)).hexdigest())))
                if read(dest)!=data:
                    raise RuntimeError('Could not verify staged save')
            self.select(self.selection['active'],dict(slot=slot,reason=reason))
            return dict(message='Selection saved. Host the prepared '+release.CURRENT+' file to apply it. Current saves remain available.')
