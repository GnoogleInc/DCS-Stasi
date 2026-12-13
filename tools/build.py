"""Deterministic portable build. Run from any directory with Python 3.9+."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
from io import BytesIO
from hashlib import sha256
from tempfile import TemporaryDirectory
import argparse,json,shutil,subprocess,sys,os

ROOT=Path(__file__).resolve().parents[1]
KEY='l10n/DEFAULT/crossfire_script.lua'
NAME='Antistasi_Syria_031x.miz'

def write(z,name,data):
    entry=ZipInfo(name,(2026,12,13,0,0,0))
    entry.create_system=3
    entry.external_attr=0o100644<<16
    z.writestr(entry,data,compress_type=ZIP_DEFLATED,compresslevel=6)

def assemble(strict):
    folder=ROOT/'src/mission'
    names=(folder/'order.txt').read_text().splitlines()
    actual={p.relative_to(folder).as_posix() for p in folder.rglob('*.lua')}
    if set(names)!=actual or len(names)!=len(actual):
        raise ValueError('Every Lua source must be in order.txt exactly once')
    code=b''.join((folder/name).read_bytes() for name in names)
    with ZipFile(ROOT/'archive/DCS_Antistasi_Syria_031x_Shared_Runtime.zip') as parent:
        template=parent.read('Antistasi_031x/'+NAME)
    expected=json.loads((ROOT/'tests/parity.json').read_text())
    out=BytesIO()
    with ZipFile(BytesIO(template)) as original,ZipFile(out,'w') as result:
        if sorted(original.namelist())!=sorted(expected):raise ValueError('Template members changed')
        for name in original.namelist():
            data=code if name==KEY else original.read(name)
            if (strict or name!=KEY) and sha256(data).hexdigest()!=expected[name]:
                raise ValueError('Baseline mismatch in '+name)
            write(result,name,data)
    with ZipFile(out) as check:
        if check.testzip():raise ValueError('Bad mission CRC')
    return out.getvalue()

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--parity',action='store_true',help='Require exact 031x bugfix mission contents')
    parser.add_argument('--test',action='store_true')
    args=parser.parse_args()
    data=assemble(args.parity)
    dist=ROOT/'dist';dist.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=dist) as tmp:
        stage=Path(tmp)/'Antistasi_031x'
        shutil.copytree(ROOT/'src',stage,ignore=shutil.ignore_patterns('mission','__pycache__','*.pyc','Runtime','Diagnostics'))
        (stage/NAME).write_bytes(data)
        for p in (ROOT/'docs').glob('legacy_*.txt'):
            shutil.copyfile(p,stage/p.name[7:])
        (stage/'BUILD.txt').write_text('031x Bugfix source build. Live stability unverified. See repository incident records.\n',encoding='utf8')
        if args.test:
            for t in sorted((stage/'Tools').glob('Test*.py')):
                subprocess.run([sys.executable,'-B',str(t)],check=True,cwd=stage)
            subprocess.run(['node','Tools/TestDashboard.js'],check=True,cwd=stage)
            subprocess.run([sys.executable,'-B','Tools/BuildSharedData.py','--check'],check=True,cwd=stage)
        output=Path(tmp)/'DCS_031x_Source_Build.zip'
        with ZipFile(output,'w') as z:
            for p in sorted(stage.rglob('*')):
                if p.is_file():write(z,p.relative_to(tmp).as_posix(),p.read_bytes())
        with ZipFile(output) as z:
            if z.testzip():raise ValueError('Package CRC mismatch')
        print(output.name,sha256(output.read_bytes()).hexdigest())
        os.replace(output,dist/output.name)
if __name__=='__main__':main()
