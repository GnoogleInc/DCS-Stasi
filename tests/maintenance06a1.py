"""Regression gates for campaign isolation and the prepared mission identity."""
import tempfile
import unittest
import sys
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import release
import world04
from campaign04 import Campaign

class Maintenance(unittest.TestCase):
    def test_release_isolation(self):
        with tempfile.TemporaryDirectory() as temp:
            profile=Path(temp)
            bridge=SimpleNamespace(profile=profile, root=profile/'bridge')
            bridge.root.mkdir()
            legacy=profile/'StasiCampaign'/'Syria'
            legacy.mkdir(parents=True)
            old=legacy/'save-000000000001.json'
            old.write_bytes(b'previous release sentinel')
            selection=legacy/'selection.json'
            selection.write_bytes(b'previous release selector')
            c=Campaign(bridge)
            self.assertFalse(c.blocked)
            self.assertEqual(c.root, legacy/release.CURRENT)
            self.assertEqual(c.load(), dict(seconds=0,fleet='new',orders=[]))
            self.assertEqual(c.describe()['saveDirectory'], str(c.root))
            self.assertEqual(old.read_bytes(), b'previous release sentinel')
            self.assertEqual(selection.read_bytes(), b'previous release selector')

    def test_full_identity(self):
        a=dict(seconds=0,fleet='new',orders=[])
        b=dict(a,fleet='a:Su-25T')
        self.assertNotEqual(world04.stamp(a,'original'),world04.stamp(b,'original'))
        self.assertNotEqual(world04.stamp(a,'original'),world04.stamp(a,'newslot'))
        self.assertEqual(world04.stamp(a,'original'),world04.stamp(dict(reversed(list(a.items()))),'original'))

if __name__=='__main__':
    unittest.main()
