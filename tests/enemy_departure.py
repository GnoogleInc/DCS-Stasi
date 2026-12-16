"""Red departure uses the ramp/runway first and tracks whole formations."""
import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]


class Departure(unittest.TestCase):
    def test_ground_departure_is_required_for_red_ai(self):
        source=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
        manager=(ROOT/'rebuild/lua/aircraft_manager.lua').read_text()
        self.assertIn('enemyAir.departureDefault=1',source)
        self.assertIn('math.min(enemyAir.departureFloor[id] or enemyAir.departureDefault,2)',source)
        self.assertLess(manager.index('if floor<=1 then'),manager.index('if floor<=2 then'))
        for token in ('TakeOffParking','From Runway','"parking"','"runway"'):
            self.assertIn(token,manager)
        self.assertIn('now-r.departureStopped>=180',source)
        self.assertIn('Fleet.aircraft.retirement(',source)
        self.assertIn('enemyAir.groupOnField(r,b)',source)
        self.assertIn('for _,member in ipairs(g:getUnits()) do',manager)

    def test_airborne_fallback_is_not_used_by_red_sorties(self):
        source=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
        departure=source[source.index('function enemyAir.departure('):source.index('function enemyAir.retireGround(')]
        self.assertIn('math.min(',departure)
        self.assertNotIn('return Fleet.aircraft.departure(b,info,3',departure)

    def test_flight_builder_creates_multi_aircraft_dcs_groups(self):
        source=(ROOT/'rebuild/lua/enemy_flights.lua').read_text()
        launch=source[source.index('function enemyAir.launch('):source.index('-- Combine verified host memory')]
        self.assertIn('for i,entry in ipairs(selected) do',launch)
        self.assertIn('units=units',launch)
        self.assertIn('Parking.choose(rows(b),blocks',launch)
        self.assertIn('memberCount=#members',launch)
        self.assertIn('parking=stands[i].stand.id,',launch)
        self.assertNotIn('tostring(stands[i].stand.id)',launch)


if __name__=='__main__':
    unittest.main()
