"""Build 02c from the pinned 02 release; standard library only."""
import hashlib
from pathlib import Path
from zipfile import ZipFile
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'releases'/'DCS_Stasi_Foundation_02.miz'
TARGET=ROOT/'releases'/'DCS_Stasi_Foundation_02c.miz'
HASH='ba6f1f77e90807c790c610545608efcbdb110ebd7f80cc81359fdb5d1a2024ce'
LOC='l10n/DEFAULT/'

def build():
    if hashlib.sha256(BASE.read_bytes()).hexdigest()!=HASH:
        raise ValueError('Foundation 02 hash mismatch; refusing to build')
    script='\n'.join((ROOT/'rebuild'/p).read_text(encoding='utf-8') for p in ('lifecycle.lua','lifecycle02c.lua')).encode()
    TARGET.parent.mkdir(parents=True,exist_ok=True)
    tmp=TARGET.with_suffix('.tmp')
    try:
        with ZipFile(BASE) as src, ZipFile(tmp,'w') as dst:
            assert LOC+'foundation.lua' in src.namelist()
            for item in src.infolist():
                data=src.read(item.filename)
                if item.filename==LOC+'foundation.lua':
                    data=script
                elif item.filename==LOC+'dictionary':
                    data=data.replace(b'Foundation 02',b'Foundation 02c').replace(b'Host in multiplayer. Join Blue Su-25T at Rayak. Stay parked, return to spectators, then rejoin. No Commander.',b'Host in multiplayer. Single Su-25T lifecycle and aircraft recovery.')
                dst.writestr(item,data)
        with ZipFile(tmp) as z, ZipFile(BASE) as base:
            assert z.testzip() is None and z.namelist()==base.namelist()
            assert {k for k in z.namelist() if z.read(k)!=base.read(k)}<={LOC+'dictionary',LOC+'foundation.lua'}
            assert z.read(LOC+'foundation.lua')==script
        tmp.replace(TARGET)
    finally:
        tmp.unlink(missing_ok=True)
    print('Built',TARGET,hashlib.sha256(TARGET.read_bytes()).hexdigest())
    return TARGET

if __name__=='__main__':build()
