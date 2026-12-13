"""Extract reviewable facts from local logs without publishing raw data."""
import argparse,hashlib,json,re,zipfile
from pathlib import Path
from urllib.parse import unquote_to_bytes

def checkpoint(lines):
    chunks={}
    for line in lines:
        m=re.search(rb'AS25\|(\d+-\d+-\d+)\|(\d+|DONE)\|(\d+)\|(.*)END$',line)
        if not m:continue
        token,i,total,payload=m.groups()
        total=int(total)
        if not 1<=total<=12000:continue
        parts=chunks.setdefault((token,total),{})
        if i!=b'DONE':
            if payload.endswith(b'|'):parts[int(i)]=payload[:-1]
            continue
        if sorted(parts)!=list(range(1,total+1)):continue
        data=b''.join(parts[i] for i in range(1,total+1))
        a,b=1,0
        for byte in data:
            a=(a+byte)%65521
            b=(b+a)%65521
        elapsed,first,second=map(int,token.split(b'-'))
        if (first,second)!=(a,b):continue
        d=json.loads(unquote_to_bytes(data))
        state=d['antistasi']
        yield dict(elapsed=elapsed,parts=total,encoded_bytes=len(data),checksum=[a,b],
                   sites=len(d['zones']),warehouses=len(d['warehouses']),aircraft=len(state['fleet']),
                   orders=len(state['orders']),balance=state['cash'])

def sessions(raw):
    runs=[]
    for line in raw.splitlines():
        if b'WORLDGENERAL' in line and b'loading mission from:' in line:
            mission=line.split(b'loading mission from:')[-1].strip().strip(b'"').replace(b'\\',b'/').split(b'/')[-1]
            if not re.fullmatch(rb'[A-Za-z0-9_.-]+\.miz',mission):mission=b'unlisted'
            if runs and runs[-1]['mission']==mission.decode() and not runs[-1]['started']:continue
            runs.append(dict(mission=mission.decode(),started=False,ended=None,idle=False,exception=None,lines=[]))
        if not runs:continue
        row=runs[-1]
        if b'event:type=mission start' in line:row['started']=True
        if b'event:type=mission end' in line:
            m=re.search(rb',t=([\d.]+)',line)
            if m:row['ended']=float(m[1])
        if b'simulation stopped, state=ssIdle' in line:row['idle']=True
        if b'AS25|' in line:row['lines'].append(line)
        m=re.search(rb'# ([0-9A-F]{8}) ACCESS_VIOLATION',line)
        if m:row['exception']=m[1].decode()
    for row in runs:
        row['verified_checkpoints']=list(checkpoint(row.pop('lines')))
        row['normal_end_observed']=bool(row['ended'] is not None and row['idle'] and not row['exception'])
    return dict(log_sha256=hashlib.sha256(raw).hexdigest(),sessions=runs)

def main():
    p=argparse.ArgumentParser()
    p.add_argument('file',type=Path)
    path=p.parse_args().file
    if path.suffix.lower()=='.zip':
        with zipfile.ZipFile(path) as z:
            entries=[k for k in z.namelist() if re.fullmatch(r'dcs(?:\.\d+-\d+)?\.log',Path(k).name)]
            if len(entries)!=1:raise ValueError('Expected exactly one DCS log')
            raw=z.read(entries[0])
    else:raw=path.read_bytes()
    print(json.dumps(sessions(raw),indent=2))

if __name__=='__main__':main()
