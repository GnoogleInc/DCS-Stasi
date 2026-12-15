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
import freight_prices
import warehouse_catalog
import territory06
import release
import save_receipt

CONFIG=json.loads((Path(__file__).resolve().parents[1]/'src/Commander/CampaignDefaults.json').read_text(encoding='utf8'))
freight_prices.check_catalog(CONFIG)
warehouse_catalog.validate_catalog(CONFIG)
MAX=8*1024*1024
SLOT=re.compile(r'original|[a-f0-9]{16}')
NAME=re.compile(r'save-[0-9]{12}\.json')
RELEASE_DIR=re.compile(r'[0-9]{2}[a-z]?[0-9]*')


def verify_orders(data):
    if (set(data)-({'enemy','airbase_inventory','supply_ledger','ground','opening_policy'} if data['version']==5 else set()))!=({'version','theatre','seconds','fleet','orders'} | ({'world'} if data['version']>=2 else set()) | ({'inventory'} if data['version']>=3 else set()) | ({'economy'} if data['version']>=4 else set()) | ({'territory'} if data['version']==5 else set())) or type(data['version']) is not int or not isinstance(data['orders'],list):
        raise ValueError('Invalid campaign structure')
    if 'opening_policy' in data and (type(data['opening_policy']) is not int or data['opening_policy']!=territory06.OPENING_POLICY):
        raise ValueError('Unknown opening territory policy')
    funds=CONFIG['starting_cash']-CONFIG['cash_reserve']
    for row in data['fleet'].split('|'):
        if row[2:] not in CONFIG['aircraft_prices']:
            raise ValueError('Unknown aircraft')
    for o in data['orders']:
        fields={'id','kind','action','basket','mass','cost','status'}
        if o['action']=='supplier' and 'price_version' in o:
            fields.add('price_version')
        discount=o.get('discount',0)
        if 'discount' in o:
            if data['version']!=5 or o['action'] not in ('supplier','aircraft') or type(discount) is not int or discount!=10:
                raise ValueError('Invalid order discount')
            fields.add('discount')
        if set(o)!=fields or type(o['mass']) is not int:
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
            prices=freight_prices.prices(o.get('price_version',1))
            cost=sum(economy05.discounted_price(prices[sku],discount)*n for sku,n in o['basket'].items())
            if mass>LIMITS[o['kind']]:
                raise ValueError('Excess cargo')
        else:
            allowed=('restart','complete','lost','rejected','review') if o['action']=='aircraft' else ('collected','rejected','review')
            if o['basket'] or o['status'] not in allowed:
                raise ValueError('Invalid collection')
            if o['action']=='aircraft' and CONFIG['aircraft_parking'].get(o['kind']) not in ('plane','large'):
                raise ValueError('Unsupported delivery model')
            mass,cost=0,economy05.discounted_price(CONFIG['aircraft_prices'][o['kind']],discount)
        # The authenticated debug market can issue valid catalogued deliveries
        # at zero cost. Keep all model, manifest, mass and state checks intact.
        if data['version']==5 and o['action'] in ('aircraft','supplier') and type(o['cost']) is int and o['cost']==0:
            cost=0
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
        self.save_ticket=self.save_receipt=None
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
        build=getattr(self,'development_build',None) or self.selection.get('build')
        if build:
            new['build']=build
        if self.blocked:
            if not pending:
                raise RuntimeError('Select a verified backup or a new campaign.')
            atomic(self.base/('selection-damaged-'+secrets.token_hex(6)+'.json'),self.selector.read_bytes())
        atomic(self.selector,encode(new))
        self.blocked=False
        self.selection=new
        self.world_dirty=True
        self.revision=secrets.token_hex(12)

    def stage_development_build(self,build):
        """Stage one fresh slot per changed playable build, without deleting saves."""
        if not isinstance(build,str) or not re.fullmatch('[a-f0-9]{64}',build):
            raise ValueError('Invalid development build fingerprint')
        self.development_build=build
        if self.blocked:
            # Damaged selection still requires an explicit recovery decision.
            return False
        if self.selection.get('build')==build:
            return False
        active=self.selection['active']
        pending=self.selection['next']
        if pending and pending['reason']=='New campaign' and not self.files(self.folder(pending['slot'])):
            # An already staged, unused fresh slot is sufficient.
            self.select(active,pending)
        elif not pending and not self.files(self.root) and not self.selector.exists():
            # First ever launch in this release directory: original is fresh.
            self.select(active,None)
        else:
            slot=secrets.token_hex(8)
            (self.base/slot).mkdir()
            self.select(active,dict(slot=slot,reason='New campaign'))
        self.message='New development build. Fresh campaign selected for next host.'
        return True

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
        self.save_ticket=self.save_receipt=None
        self.request.unlink(missing_ok=True)
        self.revision=secrets.token_hex(12)

    def files(self,folder):
        return sorted((p for p in folder.glob('save-*.json') if NAME.fullmatch(p.name) and not p.is_symlink()),reverse=True)

    def local_directory(self,path):
        # Never follow symbolic links or directory junctions to another location.
        return (path.is_dir() and not path.is_symlink() and
                not getattr(path,'is_junction',lambda:False)() and
                path.resolve()==path.parent.resolve()/path.name)

    def save_records(self):
        """Enumerate exact checkpoint filenames, not arbitrary user paths."""
        roots=[(release.CURRENT,self.base,False)]
        if self.local_directory(self.archive_root):
            roots.append(('legacy',self.archive_root,True))
            roots.extend((p.name,p,True) for p in self.archive_root.iterdir()
                         if p.name!=release.CURRENT and RELEASE_DIR.fullmatch(p.name)
                         and self.local_directory(p))
        active=self.selection['active']
        pending=self.selection['next']
        for label,root,older in roots:
            if not self.local_directory(root):
                continue
            folders=[('original',root)]
            folders.extend((p.name,p) for p in root.iterdir()
                           if p.name!='original' and SLOT.fullmatch(p.name)
                           and self.local_directory(p))
            for slot,folder in folders:
                for p in self.files(folder):
                    if not p.is_file() or p.resolve()!=folder.resolve()/p.name:
                        continue
                    ident=slot+'/'+p.name
                    if older:
                        ident='archive/'+label+'/'+ident
                    yield ident,p,label,slot,not older and slot==active,not older and bool(pending and slot==pending['slot']),older

    def history_entries(self):
        from campaign04 import read
        rows=[]
        for ident,p,label,slot,active,pending,older in self.save_records():
            try:
                st=p.stat()
            except FileNotFoundError:
                continue
            key=(p,st.st_mtime_ns,st.st_size,st.st_ino,st.st_ctime_ns)
            if key not in self.history_cache:
                row=dict(time=st.st_mtime,valid=False,token=hashlib.sha256(
                    repr(key).encode()).hexdigest())
                try:
                    d=read(p)
                    row.update(valid=True,stands=len(d.get('world',{}).get('stands',{})),airborne=bool(d.get('world',{}).get('flight')),seconds=d['seconds'],available=sum(r.startswith('a:') for r in d['fleet'].split('|')),orders=len(d['orders']))
                    e=economy05.initial(d,CONFIG)
                    row.update(cash=e['cash'],defeated=e['defeated'])
                except (KeyError,ValueError,TypeError,AttributeError,RuntimeError,OSError,RecursionError):
                    pass
                self.history_cache[key]=row
            rows.append((dict(self.history_cache[key],id=ident,release=label,slot=slot,
                              active=active,pending=pending,older=older,protected=''),p))
        # Protect the exact checkpoint used on next host (or the newest damaged
        # checkpoint if none can be recovered). Staged campaigns are read-only.
        current=sorted((r for r,p in rows if r['active']),key=lambda r:r['id'],reverse=True)
        latest=next((r for r in current if r['valid']),current[0] if current else None)
        for r,p in rows:
            if r['pending']:
                r['protected']='Selected for next host'
            elif r is latest:
                r['protected']='Latest active checkpoint'
            elif self.blocked and not r['older']:
                r['protected']='Recover campaign selection first'
        if len(self.history_cache)>len(rows)+16:
            self.history_cache.clear()
        return sorted(rows,key=lambda pair:(pair[0]['active'],pair[0]['pending'],not pair[0]['older'],pair[0]['time'],pair[0]['id']),reverse=True)

    def history(self):
        return [r for r,p in self.history_entries()]

    def delete_save(self,q):
        entry=next(((r,p) for r,p in self.history_entries() if r['id']==q.get('id')),None)
        if entry is None:
            raise ValueError('Save no longer exists. Refresh the list.')
        row,path=entry
        if row['protected']:
            raise ValueError('Cannot delete: '+row['protected'])
        if q.get('token')!=row['token']:
            raise ValueError('Save changed. Refresh and confirm the correct checkpoint.')
        # Recheck identity immediately before unlinking; a stale UI must never
        # delete a new autosave which reused a filename.
        st=path.stat()
        key=(path,st.st_mtime_ns,st.st_size,st.st_ino,st.st_ctime_ns)
        if (path.is_symlink() or not path.is_file() or
                hashlib.sha256(repr(key).encode()).hexdigest()!=row['token']):
            raise ValueError('Save changed. Refresh the list.')
        path.unlink()
        self.history_cache.clear()
        self.revision=secrets.token_hex(12)
        self.world_dirty=True
        return dict(message='Deleted '+row['id'])

    def describe(self):
        with self.guard:
            return dict(revision=self.revision,session=self.session,active=self.selection['active'],
                        release=release.CURRENT,saveDirectory=str(self.root),
                        archiveDirectory=str(self.archive_root),
                        pending=self.selection['next'],waiting=self.waiting,confirmed=self.confirmed,
                        loaded=self.loaded,history=self.history(),message=self.message,
                        confirmed_checkpoint=save_receipt.view(self.save_receipt))

    def request_save(self):
        from campaign04 import atomic
        with self.guard:
            if not self.loaded or self.waiting or self.b.startup_gate()!='ready':
                raise RuntimeError('Wait for Campaign READY and any outstanding save.')
            token=secrets.token_hex(16)
            t=save_receipt.ticket(self.session,self.revision,token,self.latest,self.saved_seconds,time.monotonic())
            atomic(self.request,(self.session+'|'+token).encode('ascii'))
            self.save_ticket=t
            self.save_receipt=None
            self.confirmed=None
            self.waiting=token
            self.issued=t.issued
            return t

    def command(self,q):
        from campaign04 import atomic,encode,read,unpack
        with self.guard:
            if not isinstance(q,dict) or q.get('revision')!=self.revision or q.get('session')!=self.session:
                raise RuntimeError('Campaign changed. Refresh and try again.')
            action=q.get('action')
            if action=='delete':
                return self.delete_save(q)
            if action=='time':
                if not hasattr(self,'host_folder'):
                    raise RuntimeError('Mission preparation is unavailable.')
                self.stage_clock(q.get('seconds'))
                return dict(message='Mission time set for next host. Save before leaving the current mission, then rehost the displayed file.')
            if action=='save':
                return dict(request=self.request_save().request)
            if action=='cancel':
                self.select(self.selection['active'],None)
                return dict(message='Selection cancelled. Current campaign will continue.')
            data=None
            if action in ('load','export'):
                ident=q.get('id')
                entry=next(((r,p) for r,p in self.history_entries() if r['id']==ident and r['valid'] and not r['pending']),None)
                if entry is None:
                    raise RuntimeError('Save unavailable or damaged.')
                row,path=entry
                if row['older'] and action=='load':
                    raise RuntimeError('Export and explicitly import an older release save.')
                data=read(path)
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
