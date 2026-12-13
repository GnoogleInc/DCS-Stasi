"""Layer a single client slot on the reproducible observer baseline."""
import hashlib
from zipfile import ZipFile
import foundation
from foundation import ROOT, LOC, write

TARGET='DCS_Stasi_Foundation_02.miz'

def main():
    foundation.main()
    base=ROOT/'dist'/foundation.TARGET
    target=base.with_name(TARGET)
    marker=b'["name"] = "CJTF Blue",'
    slot=(ROOT/'rebuild/rayak.lua').read_bytes()
    with ZipFile(base) as src, ZipFile(target,'w') as out:
        for key in src.namelist():
            data=src.read(key)
            if key=='mission':
                assert data.count(marker)==1
                data=data.replace(marker,marker+b'\n'+slot)
            elif key==LOC+'foundation.lua':
                data=foundation.runtime('session.lua').encode()
            elif key==LOC+'dictionary':
                data=data.replace(b'Foundation 01a',b'Foundation 02').replace(
                    b'Syria observer test. Stay in spectators and unpause. No player aircraft or Commander required.',
                    b'Host in multiplayer. Join Blue Su-25T at Rayak. Stay parked, return to spectators, then rejoin. No Commander.')
                assert b'Foundation 02' in data and b'Join Blue' in data
            write(out,key,data)
    with ZipFile(target) as z:
        assert z.testzip() is None
    print(target.name,hashlib.sha256(target.read_bytes()).hexdigest())

if __name__=='__main__':main()
