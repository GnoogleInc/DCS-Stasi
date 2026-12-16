"""Single source of truth for the mission release the host tooling targets.

Bumping a release means editing CURRENT (and adding the old tag to COMPATIBLE).
Nothing else in rebuild/ should spell a release tag.  tools/check_release.py
fails if one does.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CURRENT = '06a46'
# Releases with compatible display and log formats. Only CURRENT accepts
# campaign handshakes and mutations; older releases remain display-only.
COMPATIBLE = ('05e', '05f', '05g', '05h', '06a', '06a1', '06a2', '06a3', '06a4', '06a5', '06a6', '06a7', '06a8', '06a9', '06a10', '06a11', '06a12', '06a13', '06a14', '06a15', '06a16', '06a17', '06a18', '06a19', '06a20', '06a21', '06a22', '06a23', '06a24', '06a25', '06a26', '06a27', '06a28', '06a29', '06a30', '06a31', '06a33', '06a34', '06a35', '06a36', '06a37', '06a38', '06a39', '06a40', '06a41', '06a42', '06a43', '06a44', '06a45', CURRENT)
# Earlier releases the read-only Commander display still understands.
LEGACY_DISPLAY = ('03d', '03e', '03f', '03g', '03h', '04a', '04b', '04c')
DISPLAY = LEGACY_DISPLAY + COMPATIBLE
# Oldest native heartbeats (03b has no MiG-21Bis, 03c adds it); display only.
NATIVE = ('03b', '03c')
# Releases with the Market and the typed debug bridge, and the wider set that
# at least reports a heartbeat and debug acknowledgements.
MARKET = ('03h', '04a', '04b', '04c') + COMPATIBLE
LIVE = ('03f', '03g') + MARKET

MISSION_NAME = 'DCS_Stasi_Foundation_%s.miz' % CURRENT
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
    return 'Stasi_%s_%s.miz' % (CURRENT, slot)

