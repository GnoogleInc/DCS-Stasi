"""Build a hostable Syria copy from the trusted release and validated numeric state."""
from datetime import datetime,timedelta
import hashlib,io,json,re,zipfile
import release

TEMPLATE=release.MISSION
EPOCH=datetime(2020,6,4,11,10)
SCRIPT=release.SCRIPT
# Temperature, QNH, visibility, turbulence, three wind layers, cloud base/thickness/density.
DEFAULT=[29,760,80000,0,2.0616,190,7.2156,221,9,265,2500,200,0]
BOUNDS=[(-80,80),(600,900),(0,200000),(0,200)]+[(0,150),(0,360)]*3+[(0,20000),(0,20000),(0,10)]


def clock(seconds):
    return EPOCH+timedelta(seconds=seconds)


def positions(f):
    if f is None:
        return []
    if not isinstance(f,list) or not f:
        raise ValueError('Invalid flight data')
    return f if isinstance(f[0],list) else [f]


def valid_world(data):
    world=data['world']
    if not isinstance(world,dict) or set(world)!={'weather','stands','flight'}:
        raise ValueError('Invalid world')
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
    stands,flight,weather=extra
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


def stamp(data, slot=''):
    # Bind the prepared MIZ to its exact validated checkpoint and campaign.
    # Time/weather alone collide for unrelated saves and fresh campaigns.
    from campaign04 import encode
    return hashlib.sha256(encode(dict(release=release.CURRENT,slot=slot,data=data))).hexdigest()[:16]


def replace(text,key,value):
    pattern=r'(\["'+key+r'"\]\s*=\s*)-?\d+(?:\.\d+)?(?=,)'
    text,n=re.subn(pattern,lambda m:m[1]+format(value,'.10f').rstrip('0').rstrip('.'),text)
    if n!=1:
        raise ValueError('Ambiguous mission field '+key)
    return text


def patch(text,data):
    when=clock(data['seconds'])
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


def prepare(dest,data,identity=None):
    from campaign04 import atomic
    dest.parent.mkdir(parents=True,exist_ok=True)
    buf=io.BytesIO()
    with zipfile.ZipFile(TEMPLATE) as source,zipfile.ZipFile(buf,'w') as target:
        for info in source.infolist():
            raw=source.read(info)
            if info.filename=='mission':
                raw=patch(raw.decode('utf8'),data).encode('utf8')
            if info.filename==SCRIPT:
                assert raw.count(b'local worldStamp="template"')==1
                raw=raw.replace(b'local worldStamp="template"',b'local worldStamp="'+((identity or stamp(data))+":"+dest.stem[-1]).encode()+b'"')
            target.writestr(info,raw)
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
            pending=self.selection['next']
            slot=pending['slot'] if pending else self.selection['active']
            key=stamp(data,slot)
            path=self.host_folder/(release.host_name('B') if self.running_path and self.running_path.name==release.host_name('A') else release.host_name('A'))
            if key!=self.ready_stamp or path!=self.ready_path or not path.is_file():
                prepare(path,data,key)
            self.ready_path=path
            self.ready_stamp=key
            self.world_seconds=data['seconds']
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
        self.running_path=self.host_folder/release.host_name(slot)
        self.world_dirty=True
        return True
