"""Pack rebuild/lua/foundation.lua into a new release MIZ.

    python tools/pack_release.py 05e 05f

Copies releases/DCS_Stasi_Foundation_<old>.miz, replaces only the runtime
script, verifies every other member is byte-identical and writes the new file
with its .sha256. Edit the plain-text runtime, never the MIZ.
"""
import hashlib
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = 'l10n/DEFAULT/foundation.lua'
RUNTIME = ROOT / 'rebuild' / 'lua' / 'foundation.lua'


def release(tag):
    return ROOT / 'releases' / ('DCS_Stasi_Foundation_%s.miz' % tag)


def pack(old, new):
    src, out = release(old), release(new)
    if not src.is_file():
        raise SystemExit('Missing base release ' + str(src))
    if out.exists():
        raise SystemExit('Refusing to overwrite ' + str(out))
    sha = Path(str(src) + '.sha256')
    if sha.is_file() and sha.read_text().split()[0] != hashlib.sha256(src.read_bytes()).hexdigest():
        raise SystemExit('Base release does not match its .sha256')
    script = RUNTIME.read_bytes()
    if ('[STASI-%s]' % new).encode() not in script:
        raise SystemExit('Runtime does not log as STASI-' + new)
    with zipfile.ZipFile(src) as z, zipfile.ZipFile(out, 'w') as w:
        for info in z.infolist():
            w.writestr(info, script if info.filename == SCRIPT else z.read(info))
    with zipfile.ZipFile(src) as z, zipfile.ZipFile(out) as w:
        assert not w.testzip() and z.namelist() == w.namelist()
        for name in z.namelist():
            assert w.read(name) == (script if name == SCRIPT else z.read(name)), name
    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    Path(str(out) + '.sha256').write_text(digest + '  ' + out.name + '\n')
    print(out.name, digest)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    pack(*sys.argv[1:])
