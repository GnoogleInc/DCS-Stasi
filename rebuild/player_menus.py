"""Remove obsolete player radio controls from the immutable mission template.

Commander retains its authenticated debug controls; markers remain unchanged.
"""
import hashlib
import re
from pathlib import Path

# Exact allowlist of historical Stasi registrations, not all DCS F10 items.
REMOVED = {
    'Stasi | Save campaign',
    'Stasi | Toggle straight-in landing',
    'Stasi | Toggle supplier approach',
    'Stasi | Toggle experimental direct speed',
    'Stasi | Toggle supplier round trip',
    'Stasi | Toggle visual arrival flares',
    'Stasi | Shared fleet',
}
SINGLE = re.compile(
    r'^missionCommands\.addCommandForCoalition\(BLUE,"([^"\n]+)",nil,function\(\)\n'
    r'.*?^end\)\n', re.M | re.S)
RUNWAYS = re.compile(
    r'^for _,choice in ipairs\(\{"automatic",(?:"04","22"|"31","13")\}\) do\n'
    r'    local value=choice\n'
    r'    missionCommands\.addCommandForCoalition\(BLUE,"Stasi \| Supplier runway "\.\.value,nil,function\(\)\n'
    r'.*?^end\n', re.M | re.S)


def patch_runtime(raw):
    source = raw.decode('utf8')
    found = []
    def remove(match):
        name = match.group(1)
        if name not in REMOVED:
            return match.group(0)
        found.append(name)
        return ''
    source = SINGLE.sub(remove, source)
    source, count = RUNWAYS.subn('', source)
    if set(found) != REMOVED or len(found) != len(REMOVED) or count != 1:
        raise ValueError('Player radio cleanup: immutable template anchors changed')
    return source.encode('utf8')


def fingerprint():
    return hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
