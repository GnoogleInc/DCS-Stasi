"""Build native dynamic-slot 03c from pinned 02; never overwrite an older release."""
import hashlib,re
from zipfile import ZipFile
from lifecycle import ROOT,BASE,HASH,LOC
TARGET=ROOT/'releases'/'DCS_Stasi_Foundation_03c.miz'
OPENING={'Su-25T':4,'A-10A':4,'AH-64D_BLK_II':2,'C-130J-30':1,'MiG-21Bis':4}

def rayak_span(text):
    start=text.index('["airports"]={')+len('["airports"]={')
    depth=0;quote=None;escape=False;rows=[];begin=start
    for i in range(start,len(text)):
        ch=text[i]
        if quote:
            if escape: escape=False
            elif ch=='\\': escape=True
            elif ch==quote: quote=None
            continue
        if ch in ('"',"'"): quote=ch
        elif ch=='{': depth+=1
        elif ch=='}':
            if depth==0: break
            depth-=1
            if depth==0: rows.append((begin,i+1));begin=i+2
    assert len(rows)==224 and [i+1 for i,(a,b) in enumerate(rows) if '["coalition"]="BLUE"' in text[a:b]]==[32]
    return rows[31]

def warehouse(raw):
    text=raw.decode('utf-8')
    a,b=rayak_span(text); row=text[a:b]
    assert row.count('["dynamicSpawn"]=false')==row.count('["allowHotStart"]=false')==1
    row=row.replace('["dynamicSpawn"]=false','["dynamicSpawn"]=true').replace('["allowHotStart"]=false','["allowHotStart"]=true')
    seen=set()
    pattern=r'(\["([^"]+)"\]=\{\["wsType"\]=\{[^{}]*\},\["unlimited"\]=false,\["initialAmount"\]=)\d+(\})'
    def replace(m):
        kind=m[2];seen.add(kind)
        return m[1]+str(OPENING.get(kind,0))+m[3]
    row,n=re.subn(pattern,replace,row)
    assert n>100 and set(OPENING)<=seen
    assert '["unlimitedFuel"]=true' in row and '["unlimitedMunitions"]=false' in row
    return (text[:a]+row+text[b:]).encode('utf-8')

def mission(raw):
    slot=(ROOT/'rebuild/rayak.lua').read_bytes()
    marker=b'["name"] = "CJTF Blue",\n'+slot
    assert raw.count(marker)==1
    return raw.replace(marker,b'["name"] = "CJTF Blue",')

def build():
    assert hashlib.sha256(BASE.read_bytes()).hexdigest()==HASH
    script=(ROOT/'rebuild/native03c.lua').read_bytes()
    dictionary=b'dictionary={DictKey_sortie_5="DCS-Stasi Foundation 03c",DictKey_descriptionText_1="Select a native dynamic slot at Rayak, hot or cold.",DictKey_descriptionRedTask_2="",DictKey_descriptionBlueTask_3="",DictKey_descriptionNeutralsTask_4=""}'
    tmp=TARGET.with_suffix('.tmp')
    try:
        with ZipFile(BASE) as src,ZipFile(tmp,'w') as dst:
            for item in src.infolist():
                data=src.read(item.filename)
                if item.filename=='mission':data=mission(data)
                elif item.filename=='warehouses':data=warehouse(data)
                elif item.filename==LOC+'foundation.lua':data=script
                elif item.filename==LOC+'dictionary':data=dictionary
                dst.writestr(item,data)
        with ZipFile(tmp) as z,ZipFile(BASE) as base:
            assert z.testzip() is None
            assert z.namelist()==base.namelist()
            assert {k for k in z.namelist() if z.read(k)!=base.read(k)}=={'mission','warehouses',LOC+'foundation.lua',LOC+'dictionary'}
        tmp.replace(TARGET)
    finally:tmp.unlink(missing_ok=True)
    print(TARGET,hashlib.sha256(TARGET.read_bytes()).hexdigest())
if __name__=='__main__':build()
