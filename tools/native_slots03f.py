"""Build 03f from the pinned 03e archive. Output is staged in dist for release review."""
from pathlib import Path
import hashlib
from zipfile import ZipFile, ZIP_STORED
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'releases'/'DCS_Stasi_Foundation_03e.miz'
TARGET=ROOT/'dist'/'DCS_Stasi_Foundation_03f.miz'
HASH='581cee27334953135181dafc859537646fa846ab29d9479c2add46928ba05c9a'
LOC='l10n/DEFAULT/'
def build():
    if hashlib.sha256(BASE.read_bytes()).hexdigest()!=HASH: raise ValueError('03e base hash mismatch')
    native=(ROOT/'rebuild'/'native03f.lua').read_bytes()
    debug=(ROOT/'rebuild'/'debug03f.lua').read_bytes()
    marker=b'local function tick(_,now)'
    assert native.count(marker)==1
    native=native.replace(marker,debug+b'\n'+marker)
    script=b'\n'.join([(ROOT/'rebuild'/'fleet03f.lua').read_bytes(),(ROOT/'rebuild'/'parking03e.lua').read_bytes(),native])
    dictionary=b'dictionary={DictKey_sortie_5="DCS-Stasi Foundation 03f",DictKey_descriptionText_1="Native slots, fleet parking and local Commander debug controls.",DictKey_descriptionRedTask_2="",DictKey_descriptionBlueTask_3="",DictKey_descriptionNeutralsTask_4=""}'
    TARGET.parent.mkdir(exist_ok=True)
    tmp=TARGET.with_suffix('.tmp')
    try:
        with ZipFile(BASE) as src,ZipFile(tmp,'w') as dst:
            for item in src.infolist():
                data=src.read(item.filename)
                if item.filename==LOC+'foundation.lua':data=script;item.compress_type=ZIP_STORED
                elif item.filename==LOC+'dictionary':data=dictionary;item.compress_type=ZIP_STORED
                dst.writestr(item,data)
        with ZipFile(BASE) as src,ZipFile(tmp) as dst:
            assert dst.testzip() is None
            assert dst.namelist()==src.namelist()
            assert {k for k in src.namelist() if src.read(k)!=dst.read(k)}=={LOC+'foundation.lua',LOC+'dictionary'}
        tmp.replace(TARGET)
    finally:tmp.unlink(missing_ok=True)
    print(TARGET,hashlib.sha256(TARGET.read_bytes()).hexdigest())
if __name__=='__main__':build()
