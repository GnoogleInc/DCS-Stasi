"""Reconnaissance merge, save compatibility and stale contact checks."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_intel13 as intel


class Recon(unittest.TestCase):
    def setUp(self):
        self.site=next(iter(intel.SITES))
        self.airframes=[dict(at=300,role='fighter')]
        self.raw=self.site+':300:350:1:3:1'

    def test_wire_and_age(self):
        self.assertEqual(intel.split('none~none'),('none~none',None))
        self.assertEqual(intel.split('none~none~'+self.raw),('none~none',self.raw))
        saved=intel.merge({},self.raw,self.airframes,360)
        self.assertEqual(saved[self.site]['airDefence'],1)
        self.assertEqual(intel.merge(saved,'none',self.airframes,600),saved)
        self.assertEqual(intel.merge(saved,self.raw,self.airframes,600),saved)
        self.assertTrue(intel.summary(saved,2149)[0]['fresh'])
        self.assertFalse(intel.summary(saved,2150)[0]['fresh'])
        self.assertEqual(intel.fresh(saved,2150),{})
        newer=self.site+':300:700:0:1:0'
        result=intel.merge(saved,newer,self.airframes,700)
        self.assertEqual(result[self.site]['ground'],1)
        self.assertEqual(intel.merge(result,self.raw,self.airframes,800),result)

    def test_surface_report(self):
        raw=self.site+':'+intel.SURFACE_SOURCE+':350:1:3:1'
        result=intel.merge({},raw,[],360)
        self.assertEqual(result[self.site]['airframe'],intel.SURFACE_SOURCE)
        self.assertEqual(intel.fresh(result,400)[self.site]['airDefence'],1)

    def test_invalid_contacts(self):
        for raw in (self.raw+'|'+self.raw,self.site+':999:350:1:3:1',
                    self.site+':300:999:1:3:1',self.site+':300:350:0:0:0',
                    self.site+':300:350:0:1:2'):
            with self.assertRaises(ValueError):
                intel.merge({},raw,self.airframes,360)


if __name__=='__main__':
    unittest.main()

