"""Fresh campaign on source changes; previous save files are retained."""
import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from campaign04 import Campaign
from development_build import fingerprint

class BuildCampaign(unittest.TestCase):
    def test_source_hash(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            for folder in ('rebuild','src/Commander','docs'):
                (root/folder).mkdir(parents=True)
            source=root/'rebuild'/'example.lua'
            source.write_bytes(b'a\n')
            old=fingerprint(root)
            (root/'docs'/'note.md').write_text('new note')
            source.write_bytes(b'a\r\n')
            self.assertEqual(old,fingerprint(root))
            source.write_bytes(b'b\n')
            self.assertNotEqual(old,fingerprint(root))

    def test_build_slots(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            bridge=SimpleNamespace(profile=root,root=root/'bridge')
            bridge.root.mkdir()
            def open_campaign():
                c=Campaign(bridge)
                c.setup_world()
                return c
            c=open_campaign()
            self.assertTrue(c.stage_development_build('a'*64))
            self.assertIsNone(c.selection['next'])
            original=c.root/'save-000000000001.json'
            original.write_bytes(b'old checkpoint')
            c=open_campaign()
            self.assertFalse(c.stage_development_build('a'*64))
            self.assertTrue(c.stage_development_build('b'*64))
            pending=c.selection['next']
            self.assertEqual(pending['reason'],'New campaign')
            self.assertEqual(c.next_state()['seconds'],0)
            c=open_campaign()
            self.assertFalse(c.stage_development_build('b'*64))
            self.assertEqual(c.selection['next'],pending)
            c.activate()
            self.assertNotEqual(c.root,original.parent)
            self.assertEqual(original.read_bytes(),b'old checkpoint')
            self.assertEqual(c.load()['fleet'],'new')
            c=open_campaign()
            self.assertFalse(c.stage_development_build('b'*64))
            self.assertIsNone(c.selection['next'])
            c.selector.write_bytes(b'damaged')
            c=open_campaign()
            self.assertTrue(c.blocked)
            self.assertFalse(c.stage_development_build('c'*64))
            self.assertEqual(c.selector.read_bytes(),b'damaged')

if __name__=='__main__':
    unittest.main()
