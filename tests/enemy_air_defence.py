import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "rebuild"))
import enemy_air_defence as defence


class EnemyAirDefence(unittest.TestCase):
    def test_only_catalogued_redfor_pairs_are_used(self):
        expected = {
            "long": ("s200", "s300ps"),
            "medium": ("kub", "buk_m1"),
            "short": ("osa", "tor_m1"),
            "aaa": ("shilka", "tunguska"),
        }
        self.assertEqual(defence.PAIRINGS, expected)
        for role in expected:
            for generation in ("old", "new"):
                item = defence.equipment(role, generation)
                self.assertEqual(item["faction"], "red")
                self.assertEqual(item["category"], "Air defence")

    def test_stock_native_s200_components_are_recorded(self):
        components = defence.native_unit_types("s200")
        self.assertEqual(components["search_radar"], ["P14_SR"])
        self.assertEqual(components["search_radar_alternate"], ["RLS_19J6"])
        self.assertEqual(components["tracking_radar"], ["RPC_5N62V"])
        self.assertEqual(components["launchers"], ["S-200_Launcher"])
        self.assertEqual(defence.PAIRINGS["long"][0], "s200")

    def test_templates_and_local_defence(self):
        expected = {"small": (0, 1), "medium": (1, 2), "large": (1, 3), "huge": (2, 4)}
        for size, (long_count, medium_count) in expected.items():
            slots = defence.plan_airbase("base-1", size, 0)
            self.assertEqual(sum(s["role"] == "long" for s in slots), long_count)
            self.assertEqual(sum(s["role"] == "medium" for s in slots), medium_count)
            self.assertEqual(sum(s["role"] == "local" for s in slots), 1)

    def test_upgrade_progress_is_deterministic_and_keeps_slot_ids(self):
        old = defence.plan_airbase("base-1", "huge", 0)
        repeated = defence.plan_airbase("base-1", "huge", 0)
        new = defence.plan_airbase("base-1", "huge", 1)
        self.assertEqual(old, repeated)
        self.assertEqual([s["id"] for s in old], [s["id"] for s in new])
        self.assertTrue(all(s["generation"] == "old" for s in old))
        self.assertTrue(all(s["generation"] == "new" for s in new))

    def test_partial_progress_upgrades_a_deterministic_subset(self):
        first = defence.plan_airbase("base-1", "huge", 0.5)
        second = defence.plan_airbase("base-1", "huge", 0.5)
        self.assertEqual(first, second)
        self.assertTrue(any(s["generation"] == "old" for s in first))
        self.assertTrue(any(s["generation"] == "new" for s in first))

    def test_runtime_readiness_fails_closed_without_native_unit_types(self):
        readiness = defence.runtime_readiness()
        self.assertFalse(readiness["ready"])
        self.assertEqual(len(readiness["missing"]), 8)
        self.assertTrue(all(row["reason"] for row in readiness["missing"]))

    def test_airbase_classification_and_runway_validation(self):
        self.assertEqual(defence.classify_airbase(6, [1800]), "small")
        self.assertEqual(defence.classify_airbase(12, [2200, 1800]), "medium")
        self.assertEqual(defence.classify_airbase(22, [3000]), "large")
        self.assertEqual(defence.classify_airbase(36, [3500, 3000]), "huge")
        with self.assertRaises(ValueError):
            defence.classify_airbase(12, [])

    def test_complete_formation_footprint_is_a_hard_gate(self):
        args = dict(terrain_ok=True, runway_clear=True, parking_clear=True,
                    footprint_clear=True, slope_ok=True)
        self.assertTrue(defence.candidate_is_clear(**args))
        for key in args:
            blocked = dict(args)
            blocked[key] = False
            self.assertFalse(defence.candidate_is_clear(**blocked))

    def test_invalid_inputs_fail_closed(self):
        for args in (("", "small", 0), ("base", "tiny", 0), ("base", "small", -0.1),
                     ("base", "small", 1.1)):
            with self.assertRaises(ValueError):
                defence.plan_airbase(*args)


if __name__ == "__main__":
    unittest.main()
