"""Guard rails for the release chain. No DCS and no gameplay needed.

    python tools/check_release.py

1. The current MIZ matches its .sha256.
2. rebuild/lua/foundation.lua is byte-identical to the script inside it.
3. The runtime logs as the current release and compiles under Lua 5.1 (what DCS
   embeds) when the optional lupa package is installed.
4. Every compatible release still has its MIZ.
5. No host module outside release.py spells a release tag.
"""
import hashlib
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'rebuild'))
import release

problems = []
text = release.RUNTIME.read_text(encoding='utf8')
if release.CAUCASUS:
    from package_caucasus import script
    text = script(text)
miz = release.MISSION
sha = Path(str(miz) + '.sha256')
if not miz.is_file():
    problems.append('missing ' + str(miz))
else:
    digest = hashlib.sha256(miz.read_bytes()).hexdigest()
    if not sha.is_file() or sha.read_text().split()[0] != digest:
        problems.append(miz.name + ' does not match its .sha256')
    with zipfile.ZipFile(miz) as z:
        if z.testzip() or z.read(release.SCRIPT).decode().replace('\r\n','\n') != text or z.read('theatre').decode()!=release.THEATRE:
            problems.append('rebuild/lua/foundation.lua differs from the script in ' + miz.name)
if '[STASI-%s]' % release.CURRENT not in text:
    problems.append('runtime does not log as STASI-' + release.CURRENT)
try:
    from lupa import lua51
    ok, err = lua51.LuaRuntime().eval('function(s) local f,e=loadstring(s) return f~=nil,e end')(text)
    if not ok:
        problems.append('runtime does not compile under Lua 5.1: %s' % err)
    note = 'compiled under Lua 5.1'
except ImportError:
    note = 'Lua 5.1 compile skipped (pip install lupa)'
for tag in release.COMPATIBLE:
    if not (ROOT / 'releases' / ('DCS_Stasi_Foundation_%s.miz' % tag)).is_file():
        problems.append('compatible release %s has no MIZ' % tag)
TAG = re.compile(r'(?<![\w:])(0[2-9][a-h]\d*)(?![\w}])')
for path in sorted((ROOT / 'rebuild').glob('*.py')):
    if path.name == 'release.py' or path.name.startswith('build0'):
        continue
    for n, line in enumerate(path.read_text(encoding='utf8').splitlines(), 1):
        if TAG.search(line):
            problems.append('%s:%d spells a release tag: %s' % (path.name, n, line.strip()[:70]))
if problems:
    sys.exit('\n'.join(problems))
print('Release chain OK: %s, %s.' % (release.CURRENT, note))
