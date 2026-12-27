"""Single source of truth for the mission release the host tooling targets.

Bump CURRENT for every update. A different release always starts a fresh campaign.
Nothing else in rebuild/ should spell a release tag.  tools/check_release.py
fails if one does.
"""
import re
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CURRENT = '06a102'
# Only the current release is recognised. No old heartbeat or command wire.
COMPATIBLE = DISPLAY = MARKET = LIVE = (CURRENT,)

THEATRE = os.environ.get('STASI_THEATRE', 'Syria')
if THEATRE not in ('Syria', 'Caucasus'):
    raise ValueError('Unknown Stasi theatre')
CAUCASUS = THEATRE == 'Caucasus'
HQ = 'Batumi' if CAUCASUS else 'Rayak'
RUNWAYS = ('31','13') if CAUCASUS else ('04','22')
SUFFIX = '_Caucasus' if CAUCASUS else ''

def localise(text):
    if not CAUCASUS:
        return text
    return (text.replace('Rayak', HQ).replace('RAYAK', HQ.upper())
            .replace('Syria', THEATRE).replace('SYRIA', THEATRE.upper()))

MISSION_NAME = 'DCS_Stasi_Foundation_%s%s.miz' % (CURRENT, SUFFIX)
MISSION = ROOT / 'releases' / MISSION_NAME
RUNTIME = ROOT / 'rebuild' / 'lua' / 'foundation.lua'
SCRIPT = 'l10n/DEFAULT/foundation.lua'


def alt(tags):
    """Regex alternation for a tuple of tags."""
    return '|'.join(re.escape(t) for t in tags)


def prefix(tag=None):
    """Log marker for one release, as bytes."""
    return ('[STASI-%s] ' % (tag or CURRENT)).encode()


def host_name(slot):
    """File name of a prepared campaign copy (slot is 'A' or 'B')."""
    return 'Stasi_%s%s_%s.miz' % (CURRENT, SUFFIX, slot)

