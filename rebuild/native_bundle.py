"""Match packaged Windows x64 host binaries to their checked-out sources."""
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
DIRECTORY = ROOT / 'rebuild/native'


def source_digest(source):
    return hashlib.sha256(source.read_bytes().replace(b'\r\n',b'\n')).hexdigest()


def packaged(source, filename):
    if sys.platform != 'win32' or sys.maxsize <= 2**32:
        return None
    try:
        item = json.loads((DIRECTORY / 'campaign.json').read_text(encoding='ascii'))[filename]
        path = DIRECTORY / filename
        if (item['source'] == source_digest(source) and
                item['binary'] == hashlib.sha256(path.read_bytes()).hexdigest()):
            return path
    except (OSError, KeyError, TypeError, ValueError):
        pass
    return None
