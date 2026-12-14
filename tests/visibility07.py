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
