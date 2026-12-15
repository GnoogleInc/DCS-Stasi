"""Visibility patch unit tests; no DCS installation required."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import visibility07 as v


class Visibility(unittest.TestCase):
    def test_modes(self):
        raw=b'mission = { ["forcedOptions"] = { ["optionsView"] = "optview_onlymap", ["labels"] = 0, }, ["other"] = 1, }'
        for fog,value in ((False,b'optview_all'),(True,b'optview_allies')):
            expected=raw.replace(b'optview_onlymap',value)
            self.assertEqual(v.patch(raw,fog),expected)
            self.assertEqual(v.patch(expected,fog),expected)

    def test_insert(self):
        raw=b'mission = { ["forcedOptions"] = { ["labels"] = 0, }, }'
        self.assertIn(b'["optionsView"] = "optview_allies"',v.patch(raw,True))
        self.assertIn(b'["labels"] = 0',v.patch(raw,True))
        self.assertIn(b'["forcedOptions"]',v.patch(b'mission = {}',False))

    def test_category_mission_labels(self):
        for raw in (b'mission = {}', b'mission = { ["forcedOptions"] = {} }',
                    b'mission = { ["forcedOptions"] = { ["labels"] = 4, ["other"] = true, }, }'):
            result=v.patch(raw,True,names_only=True)
            self.assertIn(b'["labels"] = 1',result)
            self.assertIn(b'optview_allies',result)
            self.assertEqual(result.count(b'["labels"]'),1)
            self.assertEqual(v.patch(result,True,names_only=True),result)
        options=b'options = { ["difficulty"] = { ["labels"] = 0, }, }'
        self.assertEqual(v.patch(options,False,mission=False,names_only=True),options.replace(b' = 0',b' = 1'))
        source=v.LABELS_SOURCE.read_text()
        for line in ('AirFormat={[5000]=near("AIR"),[10000]=far("^")}',
                     'GroundFormat={[2500]=near("GND"),[5000]=far("-")}',
                     'NavyFormat={[5000]=near("NAV"),[10000]=far("~")}',
                     'WeaponOn=false','WeaponFormat={}'):
            self.assertIn(line,source)
        for token in ('%N','%D','%P','%C'):
            self.assertNotIn(token,source)

    def test_archive_and_invalid(self):
        raw=b'options = { ["difficulty"] = { ["optionsView"] = "optview_all", }, }'
        self.assertEqual(v.patch(raw,True,mission=False),raw.replace(b'optview_all',b'optview_allies'))
        self.assertEqual(v.patch(b'options = {}',True,mission=False),b'options = {}')
        with self.assertRaises(ValueError):
            v.patch(b'mission = { ["forcedOptions"] = {',True)
        with self.assertRaises(ValueError):
            v.patch(b'mission = {}',1)


if __name__=='__main__':
    unittest.main()
