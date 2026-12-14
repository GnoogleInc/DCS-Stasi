"""Opening stock parity and preservation of the pinned control."""
import sys
import unittest
import zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import opening_stock as opening
import release
from campaign04 import inventory_view
from commander03 import OPENING


class OpeningStock(unittest.TestCase):
    def test_opening(self):
        expected={'A-10A':2,'A-10C':2,'AH-64D_BLK_II':2,'C-130J-30':1,'F-15C':4,
                  'Ka-50':2,'Mi-24P':2,'MiG-21Bis':4,'Su-25T':4}
        self.assertEqual(opening.fleet(),expected)
        self.assertEqual(OPENING,expected)
        self.assertEqual(inventory_view(dict(seconds=0,fleet='new',orders=[]))['fleet'],expected)
        with zipfile.ZipFile(release.MISSION) as z:
            raw=z.read(release.SCRIPT)
        patched=opening.patch_runtime(raw)
        self.assertIn(b'["Ka-50"]=2',patched)
        self.assertIn(b'["Mi-24P"]=2',patched)
        self.assertIn(b'["A-10A"]=2',patched)
        self.assertIn(b'["A-10C"]=2',patched)
        self.assertIn(b'["F-15C"]=4',patched)
        self.assertEqual(sum(expected.values()),23)
        self.assertEqual(patched.replace(opening.lua_opening(),opening.TEMPLATE,1),raw)

    def test_saved_fleet(self):
        data=dict(seconds=60,fleet='a:Su-25T|l:Ka-50|o:A-10A',orders=[],
                  inventory={'aim120':5,'aim9x':4,'gbu12':3,'mk82':2})
        view=inventory_view(data)
        self.assertEqual(view['fleet'],{'Su-25T':1})
        self.assertEqual({k:view['ammo'][k] for k in data['inventory']},data['inventory'])
        self.assertEqual(sum(view['ammo'].values()),14)


if __name__=='__main__':
    unittest.main()
