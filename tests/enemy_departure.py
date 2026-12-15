"""Game departure modes and safe retirement contract."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class Departure(unittest.TestCase):
    def test_shared_modes(self):
        source=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
        manager=(ROOT/'rebuild/lua/aircraft_manager.lua').read_text()
        self.assertLess(manager.index('if floor<=1 then'),manager.index('if floor<=2 then'))
        for token in ('"parking"','"runway"','"air"','TakeOffParking','From Runway','Turning Point','now-record.absentSince>=4'):
            self.assertIn(token,manager)
        self.assertIn('r.departureStopped>=180',source)
        self.assertIn('Fleet.aircraft.retirement(',source)
        self.assertIn('if r.airborne then',source)
        self.assertIn('home and slow',source)
        self.assertIn('enemyAir.departure(b,info,r.id,', (ROOT/'rebuild/lua/enemy_delivery.lua').read_text())
if __name__=='__main__':unittest.main()
