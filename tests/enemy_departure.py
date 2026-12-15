"""Game departure modes and safe retirement contract."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class Departure(unittest.TestCase):
    def test_shared_modes(self):
        source=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
        self.assertLess(source.index('if floor<=1 then'),source.index('if floor<=2 then'))
        for token in ('"parking"','"runway"','"air"','TakeOffParking','From Runway','Turning Point','r.departureStopped>=180','now-r.absentSince>=4'):
            self.assertIn(token,source)
        self.assertIn('if r.airborne then',source)
        self.assertIn('home and slow',source)
        self.assertIn('enemyAir.departure(b,info,r.id,', (ROOT/'rebuild/lua/enemy_delivery.lua').read_text())
if __name__=='__main__':unittest.main()
