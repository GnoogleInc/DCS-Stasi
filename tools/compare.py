"""Read-only inventory and source comparison for archived mission packages."""
from pathlib import Path
from hashlib import sha256
from zipfile import ZipFile
from io import BytesIO
import re,json
ROOT=Path(__file__).resolve().parents[1]
def digest(data):return sha256(data).hexdigest()
def inventory():
    for path in sorted((ROOT/'archive').glob('*.zip')):
        with ZipFile(path) as pkg:
            if pkg.testzip():raise ValueError(path)
            for k in pkg.namelist():
                if not k.endswith('.miz'):continue
                raw=pkg.read(k)
                with ZipFile(BytesIO(raw)) as z:
                    if z.testzip():raise ValueError(k)
                    lua=z.read('l10n/DEFAULT/crossfire_script.lua')
                    minute=lua.split(b'function TheatreCommander:tick_1m()',1)[1].split(b'function TheatreCommander:tick_5m()',1)[0]
                    fleet=lua.split(b'-- Fleet 0.2.',1)[1].split(b'function A.startFleet',1)[0]
                    yield dict(package=path.name,package_sha256=digest(path.read_bytes()),mission=k,miz_sha256=digest(raw),
                        terrain_mission=digest(z.read('mission')),warehouses=digest(z.read('warehouses')),
                        mist=digest(z.read(next(n for n in z.namelist() if '/mist_' in n))),
                        campaign=digest(lua),minute_body=digest(minute),trace_references=lua.count(b'AS_TRACE.'),
                        parking='uncontrolled' if b'uncontrolled=true' in fleet else 'static' if b'addStaticObject' in fleet else 'inspect',
                        checkpoint_s=int(re.search(rb'start\+(\d+)\)',lua.split(b'function A.startJournal()',1)[1])[1]) if b'A.startJournal()\n    A.ready' in lua else None)
if __name__=='__main__':print(json.dumps(list(inventory()),indent=2))
