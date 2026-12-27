"""Build a hostable campaign copy from the trusted release and validated numeric state."""
from datetime import datetime,timedelta
import hashlib,io,json,re,zipfile
import release
import territory06
import liveries07
import warehouse_catalog
import opening_stock
import ground06
import visibility07
import enemy07
import sandbox_economy11
import civilian12
import frontline21
import recovery26
import player_menus
import player_economy
import site_scenery
import neutral07
import enemy_air_defence
import aircraft_manager
import ground_manager
from lua_syntax07 import check_numeric_concat

TEMPLATE=release.MISSION
EPOCH=datetime(2020,6,4,11,10)
SCRIPT=release.SCRIPT
# Temperature, QNH, visibility, turbulence, three wind layers, cloud base/thickness/density.
DEFAULT=[29,760,80000,0,2.0616,190,7.2156,221,9,265,2500,200,0]
BOUNDS=[(-80,80),(600,900),(0,200000),(0,200)]+[(0,150),(0,360)]*3+[(0,20000),(0,20000),(0,10)]


def clock(seconds, offset=0):
    return EPOCH+timedelta(seconds=seconds+offset)


def time_offset(seconds, offset, target):
    """Change only the wall clock, retaining the current simulated date."""
    if type(target) is not int or not 0<=target<86400:
        raise ValueError('Time must be between 00:00 and 23:59')
    now=clock(seconds,offset)
    return offset+target-(now.hour*3600+now.minute*60+now.second)


def positions(f):
    if f is None:
        return []
    if not isinstance(f,list) or not f:
        raise ValueError('Invalid flight data')
    return f if isinstance(f[0],list) else [f]


def valid_world(data):
    world=data['world']
    if not isinstance(world,dict) or set(world) not in ({'weather','stands','flight'},{'weather','stands','flight','garrisonLosses'}):
        raise ValueError('Invalid world')
    territory06.validate_losses(world.get('garrisonLosses',[]))
    weather=world['weather']
    if not isinstance(weather,list) or len(weather)!=len(BOUNDS) or any(
            type(x) not in (int,float) or not low<=x<=high for x,(low,high) in zip(weather,BOUNDS)):
        raise ValueError('Invalid weather')
    rows=data['fleet'].split('|')
    stands=world['stands']
    if not isinstance(stands,dict) or len(set(stands.values()))!=len(stands):
        raise ValueError('Duplicate stand')
    for serial,stand in stands.items():
        if not re.fullmatch('[1-9][0-9]{0,2}',serial) or int(serial)>len(rows) or rows[int(serial)-1][0] not in ('a','o') or type(stand)!=int or not 0<=stand<=65535:
            raise ValueError('Invalid stand')
    seen=set()
    for f in positions(world['flight']):
        if not isinstance(f,list) or len(f)!=5 or not any(o['id']==f[0] and o['status']=='restart' for o in data['orders']):
            raise ValueError('Flight does not match a pending shipment')
        if f[0] in seen:
            raise ValueError('Duplicate flight')
        seen.add(f[0])
        if any(type(n)!=int or not lo<=n<=hi for n,(lo,hi) in zip(f[1:],[(-1000000,1000000),(0,16000),(-1000000,1000000),(0,400)])):
            raise ValueError('Invalid flight position')


def snapshot(extra,orders):
    result=dict(stands={},flight=None,weather=DEFAULT.copy())
    if not extra:
        return result
    stands,flight,weather=extra[:3]
    if len(extra)==4:
        result['garrisonLosses']=territory06.validate_losses(extra[3].split('|') if extra[3]!='none' else [])
    elif len(extra)!=3:
        raise ValueError('Invalid world snapshot')
    for pair in stands.split('|') if stands else []:
        serial,number=pair.split(':')
        if serial in result['stands']:
            raise ValueError('Duplicate aircraft')
        result['stands'][serial]=int(number)
    incoming=[]
    for record in flight.split('|') if flight else []:
        key,*coords=record.split(':')
        if any(o['id']==key and o['status']=='restart' for o in orders):
            incoming.append([key,*map(int,coords)])
    if incoming:
        result['flight']=incoming[0] if len(incoming)==1 else incoming
    if weather:
        result['weather']=list(map(float,weather.split(':')))
    return result


def wire(data):
    world=data.get('world',{})
    stands='|'.join(k+':'+str(v) for k,v in world.get('stands',{}).items())
    flights='|'.join(':'.join(map(str,f)) for f in positions(world.get('flight')))
    return [stands or 'none',flights or 'none']


def stamp(data, slot='', offset=0, liveries=None, fog_of_war=False):
    # Bind the prepared MIZ to its exact validated checkpoint and campaign.
    # Time/weather alone collide for unrelated saves and fresh campaigns.
    from campaign04 import encode
    payload=dict(
        release=release.CURRENT, theatre=release.THEATRE, slot=slot, data=data, fog_of_war=fog_of_war,
        warehouse=warehouse_catalog.fingerprint(), player_economy=player_economy.fingerprint(), opening=opening_stock.fleet(),
        ground=ground06.fingerprint(), enemy_flights=enemy07.fingerprint(),
        sandbox_economy=sandbox_economy11.fingerprint(),
        civilian_traffic=civilian12.fingerprint(), frontline=frontline21.fingerprint(),
        ground_manager=ground_manager.fingerprint(), aircraft_manager=aircraft_manager.fingerprint(), player_recovery=recovery26.fingerprint(), player_menus=player_menus.fingerprint(), site_scenery=site_scenery.fingerprint(), opening_policy=territory06.OPENING_POLICY, unit_labels=visibility07.labels_fingerprint(), opening_sites=sorted(territory06.PROMOTED), neutral=neutral07.fingerprint(), enemy_air_defence=enemy_air_defence.fingerprint())
    if offset:
        payload['clock_offset']=offset
    if liveries:
        payload['arrival_liveries']=liveries
    return hashlib.sha256(encode(payload)).hexdigest()[:16]


def replace(text,key,value):
    pattern=r'(\["'+key+r'"\]\s*=\s*)-?\d+(?:\.\d+)?(?=,)'
    text,n=re.subn(pattern,lambda m:m[1]+format(value,'.10f').rstrip('0').rstrip('.'),text)
    if n!=1:
        raise ValueError('Ambiguous mission field '+key)
    return text


def patch(text,data,offset=0):
    when=clock(data['seconds'],offset)
    for key,num in zip(('Year','Month','Day','start_time'),(when.year,when.month,when.day,when.hour*3600+when.minute*60+when.second)):
        text=replace(text,key,num)
    start=text.index('["weather"] =')
    end=text.index('-- end of ["weather"]',start)
    w=text[start:end]
    values=data.get('world',{}).get('weather',DEFAULT)
    for key,n in zip(('temperature','qnh','distance','groundTurbulence','base','thickness','density'),values[:4]+values[10:]):
        if key in ('base','thickness','density'):
            a=w.index('["clouds"] =')
            b=w.index('-- end of ["clouds"]',a)
            w=w[:a]+replace(w[a:b],key,n)+w[b:]
        else:
            w=replace(w,key,n)
    for i,layer in enumerate(('atGround','at2000','at8000')):
        a=w.index('["'+layer+'"] =')
        b=w.index('-- end of ["'+layer+'"]',a)
        w=w[:a]+replace(replace(w[a:b],'speed',values[4+2*i]),'dir',values[5+2*i])+w[b:]
    return text[:start]+w+text[end:]


# DCS serialises each aircraft record as a named table with linkDynTempl
# and a nested wsType array. Preserve all other warehouse entries (weapons,
# fuel, ownership, and dynamic-spawn flags), zero the aircraft before host.
_AIRCRAFT_RECORD=re.compile(rb'\["[^"\r\n]+"\]\s*=\s*\{[^{}]*\["linkDynTempl"\]\s*=\s*[^,{}]+,[^{}]*\["wsType"\]\s*=\s*\{[^{}]*\}[^{}]*\}')
_AIRCRAFT_AMOUNT=re.compile(rb'(\["initialAmount"\]\s*=\s*)\d+(?:\.\d+)?')
_AIRCRAFT_UNLIMITED=re.compile(rb'(\["unlimited"\]\s*=\s*)(?:true|false)')

def scrub_aircraft_warehouses(raw):
    def zero(m):
        record=m.group(0)
        record,n=_AIRCRAFT_AMOUNT.subn(rb'\g<1>0',record)
        if n!=1:
            raise ValueError('Unrecognised aircraft stock record')
        return _AIRCRAFT_UNLIMITED.sub(rb'\g<1>false',record)
    cleaned,n=_AIRCRAFT_RECORD.subn(zero,raw)
    # Fail closed if the trusted template format changes. Every dynamic
    # aircraft entry must be accounted for, including previously unknown IDs.
    if not n or n!=len(re.findall(rb'\["linkDynTempl"\]\s*=',raw)):
        raise ValueError('Aircraft warehouse scrub incomplete')
    cleaned=re.sub(rb'(\["unlimitedAircrafts"\]\s*=\s*)(?:true|false)',rb'\g<1>false',cleaned)
    return cleaned

def unlimited_munition_warehouses(raw):
    # Explicit native flags, not a global runtime approximation.
    raw,n=re.subn(rb'(\["unlimitedMunitions"\]\s*=\s*)(?:true|false)',rb'\g<1>true',raw)
    raw,f=re.subn(rb'(\["unlimitedFuel"\]\s*=\s*)(?:true|false)',rb'\g<1>true',raw)
    if not n or not f:
        raise ValueError('Native warehouse munitions/fuel flags missing')
    return raw


def patch_runtime(raw):
    """Apply the host patches in dependency order to the immutable template."""
    for module in (territory06, warehouse_catalog, opening_stock, ground06,
                   enemy07, sandbox_economy11, frontline21, civilian12, recovery26):
        raw=module.patch_runtime(raw)
    raw=player_menus.patch_runtime(raw)
    raw=player_economy.patch_runtime(raw)
    raw=site_scenery.patch_runtime(raw)
    raw=aircraft_manager.patch_runtime(raw)
    raw=ground_manager.patch_runtime(raw)
    if release.CAUCASUS:
        raw=release.localise(raw.decode('utf8')).encode('utf8')
    check_numeric_concat(raw)
    return raw


def prepare(dest,data,identity=None,offset=0,liveries=None,fog_of_war=False):
    from campaign04 import atomic
    dest.parent.mkdir(parents=True,exist_ok=True)
    buf=io.BytesIO()
    with zipfile.ZipFile(TEMPLATE) as source,zipfile.ZipFile(buf,'w') as target:
        for info in source.infolist():
            if info.filename.replace('\\','/').lower()==visibility07.LABELS_PATH.lower():
                continue
            raw=source.read(info)
            if info.filename=='mission':
                raw=neutral07.patch(patch(raw.decode('utf8'),data,offset)).encode('utf8')
                raw=visibility07.patch(raw,fog_of_war,names_only=True)
            if info.filename=='options':
                raw=visibility07.patch(raw,fog_of_war,mission=False,names_only=True)
            if info.filename=='warehouses':
                raw=scrub_aircraft_warehouses(raw)
                raw=unlimited_munition_warehouses(raw)
            if info.filename==SCRIPT:
                raw=patch_runtime(raw)
                if raw.count(b'local worldStamp="template"')!=1:
                    raise ValueError('Expected one mission identity marker')
                raw=raw.replace(b'local worldStamp="template"',b'local worldStamp="'+((identity or stamp(data,offset=offset,liveries=liveries,fog_of_war=fog_of_war))+":"+dest.stem[-1]).encode()+b'"')
                marker=b'supplierOptions.liveries={}'
                if raw.count(marker)!=1:
                    raise ValueError('Expected one supplier livery marker')
                raw=raw.replace(marker,b'supplierOptions.liveries='+liveries07.lua_table(liveries or {}).encode('ascii'))
            target.writestr(info,raw)
        target.writestr(visibility07.LABELS_PATH,visibility07.LABELS_SOURCE.read_bytes())
    with zipfile.ZipFile(buf) as z:
        if z.testzip():
            raise ValueError('Bad generated mission')
    atomic(dest,buf.getvalue())


class HostWorld:
    """Keep one prepared file separate from the copy currently hosted."""
    def setup_world(self):
        self.host_folder=self.b.profile/'Missions'/'Stasi'
        self.ready_path=None
        self.running_path=None
        self.ready_stamp=None
        self.world_error=''
        self.world_dirty=True
        self.world_seconds=0
        self.world_weather=DEFAULT.copy()
        self.world_offset=0
        self.running_offset=0
        self.ready_clock_slot=None
        self.fog_of_war=getattr(self.b,'fog_of_war',False)

    def next_slot(self):
        pending=self.selection['next']
        return pending['slot'] if pending else self.selection['active']

    def clock_settings(self,slot):
        path=self.folder(slot)/'clock.json'
        if not path.exists():
            return dict(offset=0,next=None)
        if path.is_symlink() or path.stat().st_size>1024:
            raise ValueError('Invalid mission clock settings')
        value=json.loads(path.read_bytes())
        if (not isinstance(value,dict) or set(value)!={'offset','next'} or
                type(value['offset']) is not int or
                not -3155760000<=value['offset']<=3155760000 or
                (value['next'] is not None and
                 (type(value['next']) is not int or not 0<=value['next']<86400))):
            raise ValueError('Invalid mission clock settings')
        return value

    def save_clock(self,slot,value):
        from campaign04 import atomic,encode
        atomic(self.folder(slot)/'clock.json',encode(value))

    def stage_clock(self,target):
        if self.blocked:
            raise ValueError('Select a campaign first')
        time_offset(0,0,target)  # Validate before persisting.
        slot=self.next_slot()
        value=self.clock_settings(slot)
        value['next']=target
        self.save_clock(slot,value)
        self.world_dirty=True
        self.refresh_world()
        if self.world_error:
            raise RuntimeError(self.world_error)

    def next_state(self):
        if self.blocked:
            raise ValueError('Select a campaign to recover')
        pending=self.selection['next']
        if pending:
            if pending['reason']=='New campaign':
                return dict(seconds=0,fleet='new',orders=[])
            from campaign04 import read
            return read(self.folder(pending['slot'])/'save-000000000001.json')
        return self.load()

    def refresh_world(self):
        if not self.world_dirty:
            return
        try:
            data=self.next_state()
            slot=self.next_slot()
            settings=self.clock_settings(slot)
            offset=settings['offset']
            if settings['next'] is not None:
                offset=time_offset(data['seconds'],offset,settings['next'])
            liveries=getattr(self.b,'arrival_liveries',{})
            key=stamp(data,slot,offset,liveries,self.fog_of_war)
            path=self.host_folder/(release.host_name('B') if self.running_path and self.running_path.name==release.host_name('A') else release.host_name('A'))
            if key!=self.ready_stamp or path!=self.ready_path or not path.is_file():
                prepare(path,data,key,offset,liveries,self.fog_of_war)
            self.ready_path=path
            self.ready_stamp=key
            self.world_seconds=data['seconds']
            self.world_offset=offset
            self.ready_clock_slot=slot
            self.world_weather=data.get('world',{}).get('weather',DEFAULT)
            self.world_dirty=False
            self.world_error=''
        except (ValueError,KeyError,RuntimeError,OSError,zipfile.BadZipFile) as exc:
            self.world_error='Could not prepare next mission. '+str(exc)

    def accept_world(self,tag):
        if not getattr(self,'host_folder',None):
            return True
        self.refresh_world()
        key,_,slot=tag.partition(':')
        if self.world_error or key!=self.ready_stamp or slot not in ('A','B'):
            self.message=self.world_error or 'Wrong mission copy. Rehost '+str(self.ready_path)
            return False
        # Commit a staged clock only after the correct mission copy starts.
        settings=self.clock_settings(self.ready_clock_slot)
        if settings['next'] is not None:
            self.save_clock(self.ready_clock_slot,dict(offset=self.world_offset,next=None))
        self.running_offset=self.world_offset
        self.running_path=self.host_folder/release.host_name(slot)
        self.world_dirty=True
        return True

