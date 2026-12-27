"""Build the Caucasus release from the same stock template as Syria."""
import hashlib
import json
import math
import os
from pathlib import Path
import sys
import zipfile

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
os.environ['STASI_THEATRE']='Caucasus'
import release
from territory06 import SITES


def frontiers():
    # Clip each perpendicular bisector to the side of every other site
    # containing the first site. Cap open edges at the campaign boundary.
    bounds=[]
    for axis in ('x','z'):
        values=[s[axis] for s in SITES]
        bounds.append((min(values)-15000,max(values)+15000))
    for i,a in enumerate(SITES):
        for b in SITES[i+1:]:
            x,z=(a['x']+b['x'])/2,(a['z']+b['z'])/2
            dx,dz=b['z']-a['z'],a['x']-b['x']
            lo,hi=-math.inf,math.inf
            for v,d,(left,right) in zip((x,z),(dx,dz),bounds):
                if d:
                    l,h=sorted(((left-v)/d,(right-v)/d))
                    lo,hi=max(lo,l),min(hi,h)
            for c in SITES:
                if c is a or c is b:
                    continue
                u,v=c['x']-a['x'],c['z']-a['z']
                k=dx*u+dz*v
                gap=(u*u+v*v)/2-(x-a['x'])*u-(z-a['z'])*v
                if k>0:
                    hi=min(hi,gap/k)
                elif k<0:
                    lo=max(lo,gap/k)
                elif gap<0:
                    break
                if hi<=lo:
                    break
            else:
                yield [a['id'],b['id'],round(x+lo*dx),round(z+lo*dz),round(x+hi*dx),round(z+hi*dz)]


def script(text):
    start=text.index('\n{id=',text.index('local territoryMap={sites={'))
    end=text.index('\n},index=1}',start)
    rows=[]
    fields=[]
    for s in SITES:
        rows.append('\n{id=%(id)d,name="%(name)s",kind="%(kind)s",owner="%(owner)s",x=%(x)d,z=%(z)d,radius=%(radius)d,vertices={}},'%s)
        if s['airbase'] and s['owner']=='red':
            fields.append('[%d]="%s"'%(s['id'],s['airbase']))
    text=text[:start]+''.join(rows)+text[end:]
    start=text.index('},airbases={')+len('},airbases={')
    end=text.index('},sites={},lost={}',start)
    text=text[:start]+','.join(fields)+text[end:]
    # Bind the startup check to the same DCS airport key as the Blue warehouse.
    hq, = [site for site in SITES if site['owner']=='blue' and site['airbase']==release.HQ]
    marker='local name,expected="Rayak",32'
    if text.count(marker)!=1:
        raise ValueError('HQ airfield binding missing or ambiguous')
    text=text.replace(marker,'local name,expected="%s",%d'%(hq['airbase'],hq['id']))
    # Exercise both configured runway choices in the arrival reload check.
    text=text.replace('ipairs({"04","22"})','ipairs({"31","13"})').replace('pref=="04"','pref=="31"')
    text=text.replace('local supplierOptions={roundtrip=false,','local supplierOptions={arrivalArea={x=-4000,z=-30000},roundtrip=false,')
    text=text.replace('math.rad(40)', 'math.rad(310)')
    for old,new in zip(('04','22'),release.RUNWAYS):
        for pattern in ('Runway{}','["{}"]','runway="{}"','preference="{}"'):
            text=text.replace(pattern.format(old),pattern.format(new))
    text=text.replace('and "04" or "22"', 'and "31" or "13"').replace('"automatic","04","22"','"automatic","31","13"')
    text=text.replace('runway 22.', 'runway 13.').replace('select 04 or','select 31 or')
    return (release.localise(text).replace('sites06.json','caucasus.json')
            .replace('446000-index*4000,y=-446000+col*4000','246000-index*4000,y=134000+col*4000')
            .replace('Mediterranean','Black Sea').replace('33.90,35.30','41.68,41.33'))


def warehouses(raw):
    # Preserve the DCS editor's full resource tables and dynamic player slot settings.
    prefix=b'warehouses = {["airports"]={'
    suffix=b'},["warehouses"]={}}'
    if not raw.startswith(prefix) or not raw.rstrip().endswith(suffix):
        raise ValueError('Unexpected airport warehouse layout')
    records=raw.strip()[len(prefix):-len(suffix)].split(b'},{["methanol_mixture"]')
    red=records[0]+b'}'
    blue,=[b'{["methanol_mixture"]'+r+b'}' for r in records[1:] if b'["dynamicSpawn"]=true' in r]
    if b'["coalition"]="BLUE"' not in blue or b'["coalition"]="RED"' not in red:
        raise ValueError('Warehouse coalition mismatch')
    return prefix+b','.join(b'[%d]='%s['id']+(blue if s['owner']=='blue' else red)
                            for s in SITES if s['airbase'])+suffix


def build():
    edges=list(frontiers())
    (ROOT/'rebuild/caucasus_edges.json').write_text(json.dumps(dict(version=1,edges=edges),separators=(',',':'))+'\n')
    dest=release.MISSION
    base=dest.with_name(dest.name.replace('_Caucasus',''))
    with zipfile.ZipFile(base) as source,zipfile.ZipFile(dest,'w') as target:
        for info in source.infolist():
            raw=source.read(info)
            if info.filename=='theatre':
                raw=b'Caucasus'
            elif info.filename=='mission':
                raw=raw.replace(b'"Syria"',b'"Caucasus"').replace(b'["centerY"] = 50000,',b'["centerY"] = 580000,').replace(b'["centerX"] = 136711.22994652,',b'["centerX"] = -180000,')
            elif info.filename==release.SCRIPT:
                raw=script(raw.decode()).encode()
            elif info.filename=='warehouses':
                raw=warehouses(raw)
            target.writestr(info,raw)
    Path(str(dest)+'.sha256').write_text(hashlib.sha256(dest.read_bytes()).hexdigest()+'  '+dest.name+'\n')


if __name__=='__main__':
    build()
