"""Package the 03d runtime over the pinned native-slot 03c release."""
from pathlib import Path
import hashlib
from zipfile import ZipFile, ZIP_STORED
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'releases'/'DCS_Stasi_Foundation_03c.miz'
TARGET=ROOT/'dist'/'DCS_Stasi_Foundation_03d.miz'
HASH='026df20161f82d8cf16ce7521e8501c79e0c47a5d7285cdc1c5b0249def10e3d'
LOC='l10n/DEFAULT/'
def build():
    if hashlib.sha256(BASE.read_bytes()).hexdigest()!=HASH: raise ValueError('03c base hash mismatch')
    script=b'\n'.join((ROOT/'rebuild'/p).read_bytes() for p in ('fleet03d.lua','parking.lua','native03d.lua'))
    dictionary=b'dictionary={DictKey_sortie_5="DCS-Stasi Foundation 03d",DictKey_descriptionText_1="Native dynamic slots and live fleet parking at Rayak.",DictKey_descriptionRedTask_2="",DictKey_descriptionBlueTask_3="",DictKey_descriptionNeutralsTask_4=""}'
    TARGET.parent.mkdir(exist_ok=True)
    tmp=TARGET.with_suffix('.tmp')
    try:
        with ZipFile(BASE) as src,ZipFile(tmp,'w') as dst:
            for item in src.infolist():
                data=src.read(item.filename)
                if item.filename==LOC+'foundation.lua': data=script;item.compress_type=ZIP_STORED
                elif item.filename==LOC+'dictionary': data=dictionary;item.compress_type=ZIP_STORED
                dst.writestr(item,data)
        with ZipFile(BASE) as src,ZipFile(tmp) as dst:
            assert dst.testzip() is None
            assert dst.namelist()==src.namelist()
            assert {k for k in src.namelist() if src.read(k)!=dst.read(k)}=={LOC+'foundation.lua',LOC+'dictionary'}
        tmp.replace(TARGET)
    finally: tmp.unlink(missing_ok=True)
    print(TARGET,hashlib.sha256(TARGET.read_bytes()).hexdigest())
if __name__=='__main__':build()
