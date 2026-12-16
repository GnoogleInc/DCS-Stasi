import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "rebuild"))
import airbase_defence


class AirbaseDefence(unittest.TestCase):
    def test_owner_approved_templates(self):
        self.assertEqual(airbase_defence.template_for("small")["long"], 0)
        self.assertEqual(airbase_defence.template_for("medium")["long"], 1)
        self.assertEqual(airbase_defence.template_for("large")["long"], 1)
        self.assertEqual(airbase_defence.template_for("huge")["long"], 2)
        self.assertEqual(
            [airbase_defence.template_for(s)["medium"] for s in ("small", "medium", "large", "huge")],
            [1, 2, 3, 4],
        )
        for size in airbase_defence.TEMPLATES:
            self.assertEqual(airbase_defence.template_for(size)["short_range_and_aaa"], "integrated")

    def test_redfor_equipment_has_exactly_two_generations_per_role(self):
        catalogue = airbase_defence.RED_FOR_EQUIPMENT
        self.assertEqual(set(catalogue), {"long", "medium", "short", "aaa"})
        for role, generations in catalogue.items():
            self.assertEqual(set(generations), {"old", "new"})
            self.assertEqual(generations["old"]["role"], role)
            self.assertEqual(generations["new"]["role"], role)
        self.assertEqual(airbase_defence.equipment_for("long", "old")["name"], "SA-5 / S-200")
        self.assertEqual(airbase_defence.equipment_for("long", "new")["name"], "SA-10 / S-300PS")
        self.assertEqual(set(airbase_defence.airbase_equipment("new")), set(catalogue))
        with self.assertRaises(ValueError):
            airbase_defence.equipment_for("long", "modern")

    def test_classification_uses_parking_capacity(self):
        self.assertEqual(airbase_defence.classify_airbase(6, [1800]), "small")
        self.assertEqual(airbase_defence.classify_airbase(12, [2200, 1800]), "medium")
        self.assertEqual(airbase_defence.classify_airbase(22, [3000]), "large")
        self.assertEqual(airbase_defence.classify_airbase(36, [3500, 3000]), "huge")

    def test_invalid_geometry_fails_closed(self):
        for count, runways in ((-1, [2000]), (5, []), (5, [0]), (5, [float("nan")])):
            with self.assertRaises(ValueError):
                airbase_defence.classify_airbase(count, runways)

    def test_hard_constraints_reject_candidate(self):
        self.assertIsNone(airbase_defence.candidate_score(
            terrain_ok=False, footprint_clear=True, runway_clear=True,
            parking_clear=True, road_access=True, distance_from_other_sites=1000,
        ))
        self.assertIsNone(airbase_defence.candidate_score(
            terrain_ok=True, footprint_clear=True, runway_clear=False,
            parking_clear=True, road_access=True, distance_from_other_sites=1000,
        ))

    def test_candidate_selection_is_deterministic_and_spread(self):
        candidates = [
            {"x": 0, "z": 0, "score": 120},
            {"x": 10, "z": 0, "score": 119},
            {"x": 1000, "z": 0, "score": 110},
            {"x": 0, "z": 1000, "score": 108},
        ]
        first = airbase_defence.choose_candidates(candidates, 3, 100)
        second = airbase_defence.choose_candidates(candidates, 3, 100)
        self.assertEqual(first, second)
        self.assertEqual(len(first), 3)
        self.assertNotIn({"x": 10, "z": 0, "score": 119}, first)


if __name__ == "__main__":
    unittest.main()
