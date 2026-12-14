"""Checkpoint deletion and archive listing, without running DCS."""
import sys,tempfile,unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from campaign04 import Campaign,read
import release

class Saves(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root=Path(temp.name)
        bridge=SimpleNamespace(profile=root,root=root/'bridge')
        bridge.root.mkdir()
        self.c=Campaign(bridge)
        self.c.setup_world()
        self.data=dict(version=1,theatre='Syria',seconds=0,fleet='a:Su-25T',orders=[])
        self.c.store(self.data)
        self.c.store(dict(self.data,seconds=60))
        self.current=self.c.root
        self.old=self.c.archive_root/'06a1'
        self.old.mkdir()
        (self.old/'save-000000000001.json').write_bytes((self.current/'save-000000000001.json').read_bytes())

    def request(self,row,**extra):
        return self.c.command(dict(action='delete',id=row['id'],token=row['token'],
                                   revision=self.c.revision,session=self.c.session,**extra))

    def row(self,ident):
        return next(r for r in self.c.history() if r['id']==ident)

    def test_list_and_delete(self):
        latest=self.row('original/save-000000000002.json')
        previous=self.row('original/save-000000000001.json')
        older=self.row('archive/06a1/original/save-000000000001.json')
        self.assertTrue(latest['protected'])
        self.assertTrue(older['older'])
        with self.assertRaises(ValueError):
            self.request(latest)
        self.request(previous)
        self.assertEqual(self.c.load()['seconds'],60)
        self.request(older)
        self.assertFalse(list(self.old.glob('save-*.json')))
        self.assertTrue((self.current/'save-000000000002.json').exists())

    def test_stale_and_staged(self):
        row=self.row('original/save-000000000001.json')
        path=self.current/'save-000000000001.json'
        path.write_text('changed')
        with self.assertRaises(ValueError):
            self.request(row)
        self.assertTrue(path.exists())
        latest=self.row('original/save-000000000002.json')
        self.c.command(dict(action='load',id=latest['id'],revision=self.c.revision,session=self.c.session))
        staged=next(r for r in self.c.history() if r['pending'])
        self.assertTrue(staged['protected'])
        with self.assertRaises(ValueError):
            self.request(staged)
        with self.assertRaises(ValueError):
            self.c.command(dict(action='delete',id='../outside.json',token='x',
                                revision=self.c.revision,session=self.c.session))

if __name__=='__main__':unittest.main()
