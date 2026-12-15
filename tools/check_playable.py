"""Prepare the ordinary fresh campaign and compile its actual Lua 5.1 sources.

Run from a complete checkout: python -m pip install lupa
then python tools/check_playable.py. No DCS or campaign saves are needed.
"""
from pathlib import Path
import sys
import tempfile
import zipfile

from lupa import lua51

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
import world04
import release


def main():
    runtime=lua51.LuaRuntime(encoding=None)
    compile_lua=runtime.eval(b'function(s) local f,e=loadstring(s) return f~=nil,e end')

    def check(name,source):
        ok,error=compile_lua(source)
        if not ok:
            raise RuntimeError(f'{name}: {error!r}')
        print(f'Lua 5.1 compiled: {name} ({len(source)} bytes)')

    data=dict(seconds=0,fleet='new',orders=[])
    with tempfile.TemporaryDirectory(prefix='stasi-playable-') as d:
        dest=Path(d)/'Stasi_A.miz'
        identity=world04.stamp(data)
        world04.prepare(dest,data,identity)
        with zipfile.ZipFile(dest) as archive:
            if archive.testzip():
                raise RuntimeError('Prepared mission has a corrupt member')
            source=archive.read(release.SCRIPT)
            expected=f'local worldStamp="{identity}:A"'.encode('ascii')
            if source.count(expected)!=1:
                raise RuntimeError('Incorrect prepared mission identity')
            for member in (release.SCRIPT,'mission','options','warehouses',world04.visibility07.LABELS_PATH):
                if archive.namelist().count(member)!=1:
                    raise RuntimeError(f'Missing or repeated prepared member: {member}')
                check(member,archive.read(member))
    check('StasiDebugHook.lua',(ROOT/'rebuild'/'StasiDebugHook.lua').read_bytes())
    print('Ordinary fresh campaign prepared and compiled; DCS native gameplay not tested.')


if __name__=='__main__':
    main()
