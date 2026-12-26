"""Read-only DCS native object census, isolated from campaign accounting."""
import native_campaign as native
import re
import zlib
import release

LIMIT=420000
MAX_ROWS=5000


def parse(raw,fog=False):
    if raw==b'none':
        return []
    if len(raw)>LIMIT or (count:=raw.count(b'|')+1)>MAX_ROWS:
        raise ValueError('Oversize native census')
    if native.lib:
        result=native.units(raw,fog,count)
        if result is not None:
            return result
    rows=raw.split(b'|')
    result=[]
    seen=set()
    for row in rows:
        fields=row.split(b':')
        if len(fields)==10: fields.append(b'0')
        side,category,group,name,kind,x,z,health,ident,refund,repair=fields
        side=int(side)
        if side not in (0,1,2) or category not in (b'ground',b'plane',b'helicopter',b'ship'):
            raise ValueError('Invalid native object category')
        def decode(value):
            if not 0<len(value)<=320 or not re.fullmatch(rb'[0-9a-f]+',value):
                raise ValueError('Invalid native object name')
            return bytes.fromhex(value.decode('ascii')).decode('utf8','replace')
        group,name,kind=map(decode,(group,name,kind))
        x,z,health,ident,refund,repair=map(int,(x,z,health,ident,refund,repair))
        if not (-1000000<=x<=1000000 and -1000000<=z<=1000000 and 1<=health<=10000 and 0<=ident<=2400 and 0<=refund<=100000 and (not ident or side==2) and (ident or not refund and not repair) and 0<=repair<=100000):
            raise ValueError('Invalid native object state')
        key=(side,category,name)
        if key in seen:
            raise ValueError('Duplicate native object')
        seen.add(key)
        if fog and side==1:
            continue
        result.append(dict(side=side,category=category.decode(),group=group,name=name,type=kind,x=x,z=z,
                           health=health,id=ident,refund=refund,repair=repair))
    return result


def latest(lines,session,elapsed,fog=False):
    if not session or not re.fullmatch(r'[a-f0-9]{32}',session):
        return None
    prefix=release.prefix()+b'unitmap '+session.encode()+b' '
    end=re.compile(rb'(\d+) end (\d+) (\d+) ([0-9a-f]{8}) ([01])$')
    for index in range(len(lines)-1,-1,-1):
        line=lines[index]
        if prefix not in line:
            continue
        m=end.fullmatch(line.split(prefix,1)[1].rstrip(b'\r'))
        if not m:
            continue
        seq,count,seconds,digest,limited=m.groups()
        count,seconds=int(count),int(seconds)
        if not 1<=count<=600 or not isinstance(elapsed,(float,int)) or not -5<=elapsed-seconds<=20:
            return None
        part_prefix=prefix+seq+b' '
        parts={}
        for line in reversed(lines[:index]):
            if part_prefix not in line:
                continue
            part,sep,value=line.split(part_prefix,1)[1].rstrip(b'\r').partition(b' ')
            if not sep or not part.isdigit() or not value.endswith(b'!') or len(value)>701:
                return None
            key=int(part)
            if not 1<=key<=count or key in parts:
                return None
            parts[key]=value[:-1]
            if len(parts)==count:
                break
        if len(parts)!=count:
            return None
        raw=b''.join(parts[i] for i in range(1,count+1))
        if ('%08x'%zlib.adler32(raw)).encode()!=digest:
            return None
        try:
            return dict(seconds=seconds,limited=limited==b'1',units=parse(raw,fog))
        except (ValueError,UnicodeError,OverflowError):
            return None
    return None
