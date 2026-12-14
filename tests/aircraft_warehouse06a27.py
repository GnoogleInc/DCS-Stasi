"""Native template stock must not leak into a prepared multiplayer mission."""
import sys,unittest,zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import world04
class AircraftWarehouse(unittest.TestCase):
    def test_scrub(self):
        with zipfile.ZipFile(world04.TEMPLATE) as z:
            raw=z.read('warehouses')
        cleaned=world04.scrub_aircraft_warehouses(raw)
        self.assertNotEqual(raw,cleaned)
        records=list(world04._AIRCRAFT_RECORD.finditer(cleaned))
        self.assertGreater(len(records),100)
        self.assertTrue(any(b'F-14BU' in m.group() for m in records))
        for m in records:
            self.assertEqual(world04._AIRCRAFT_AMOUNT.search(m.group()).group(0).split(b'=')[-1].strip(),b'0')
        self.assertEqual(cleaned,world04.scrub_aircraft_warehouses(cleaned))
        with self.assertRaises(ValueError):world04.scrub_aircraft_warehouses(b'broken')
if __name__=='__main__':unittest.main()
