"""Offline check that every prepared mission carries one neutral country.

DCS only exposes a country to ``coalition.side.NEUTRAL`` when the mission file
assigns it, so the ambient civilian flights and neutral site scenery depend on
this patch.  The template itself stays untouched.
"""
import sys
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'rebuild'))
import neutral07
import release
import world04


def template_mission():
    with zipfile.ZipFile(world04.TEMPLATE) as z:
        return z.read('mission').decode('utf8')


def lua_mission(text):
    from lupa import LuaRuntime
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(text)
    return lua.globals().mission


class NeutralCountry(unittest.TestCase):
    def test_patch_assigns_exactly_one_neutral_country(self):
        raw = template_mission()
        self.assertEqual(raw.count(neutral07.ANCHOR), 1)
        patched = neutral07.patch(raw)
        self.assertEqual(patched.count(neutral07.ANCHOR), 0)
        self.assertEqual(patched.count(neutral07.BLOCK), 1)
        self.assertEqual(len(patched), len(raw) + len(neutral07.BLOCK) - len(neutral07.ANCHOR))

    def test_patched_mission_parses_with_neutral_country(self):
        mission = lua_mission(neutral07.patch(template_mission()))
        countries = mission['coalition']['neutrals']['country']
        rows = [(c['name'], c['id']) for _, c in countries.items()]
        self.assertEqual(rows, [(neutral07.COUNTRY, neutral07.COUNTRY_ID)])
        # Belligerents are unchanged.
        blue = sorted(c['id'] for _, c in mission['coalition']['blue']['country'].items())
        red = sorted(c['id'] for _, c in mission['coalition']['red']['country'].items())
        self.assertEqual(blue, [2, 80])
        self.assertEqual(red, [81])

    def test_patch_is_idempotent_safe(self):
        patched = neutral07.patch(template_mission())
        with self.assertRaises(ValueError):
            neutral07.patch(patched)

    def test_fingerprint_is_stable(self):
        self.assertEqual(neutral07.fingerprint(), neutral07.fingerprint())
        self.assertEqual(len(neutral07.fingerprint()), 64)


if __name__ == '__main__':
    unittest.main(verbosity=2)
