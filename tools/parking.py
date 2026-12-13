"""Build the inert display diagnostic from pinned Foundation 02."""
from zipfile import ZipFile
import hashlib
from lifecycle import ROOT,BASE,HASH,LOC
TARGET=ROOT/'releases'/'DCS_Stasi_Foundation_03a.miz'

def build():
    if hashlib.sha256(BASE.read_bytes()).hexdigest()!=HASH:
        raise ValueError('Foundation 02 hash mismatch')
    suffix='\n'+'\n'.join((ROOT/'rebuild'/p).read_text(encoding='utf-8') for p in ('parking.lua','parking03a.lua'))
    TARGET.parent.mkdir(parents=True,exist_ok=True)
    tmp=TARGET.with_suffix('.tmp')
    try:
        with ZipFile(BASE) as src,ZipFile(tmp,'w') as dst:
            assert LOC+'foundation.lua' in src.namelist()
            for item in src.infolist():
                data=src.read(item.filename)
                if item.filename==LOC+'foundation.lua':
                    data+=suffix.encode('utf-8')
                elif item.filename==LOC+'dictionary':
                    data=data.replace(b'Foundation 02',b'Foundation 03a').replace(b'Host in multiplayer. Join Blue Su-25T at Rayak. Stay parked, return to spectators, then rejoin. No Commander.',b'Host in multiplayer. One parked Su-25T display is attempted automatically after startup.')
                dst.writestr(item,data)
        with ZipFile(BASE) as src,ZipFile(tmp) as dst:
            assert dst.testzip() is None and dst.namelist()==src.namelist()
            assert dst.read(LOC+'foundation.lua')==src.read(LOC+'foundation.lua')+suffix.encode('utf-8')
            assert {k for k in src.namelist() if src.read(k)!=dst.read(k)}<={LOC+'foundation.lua',LOC+'dictionary'}
        tmp.replace(TARGET)
    finally:
        tmp.unlink(missing_ok=True)
    print('Built',TARGET,hashlib.sha256(TARGET.read_bytes()).hexdigest())
    return TARGET

if __name__=='__main__':build()
