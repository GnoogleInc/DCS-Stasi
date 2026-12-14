"""Player radio cleanup: no changes to host diagnostics or marker processing."""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'rebuild'))
import player_menus
import world04
import release
import zipfile


class PlayerMenus(unittest.TestCase):
    def test_template_cleanup(self):
        raw = release.RUNTIME.read_bytes()
        clean = player_menus.patch_runtime(raw)
        for label in player_menus.REMOVED:
            self.assertNotIn(label.encode(), clean)
        self.assertNotIn(b'Stasi | Supplier runway ', clean)
        self.assertIn(b'function landingTests.control', clean)
        self.assertIn(b'function StasiDebug.reloadArrival', clean)
        self.assertIn(b'function landingTests.submit', clean)

    def test_prepared_runtime(self):
        with zipfile.ZipFile(world04.TEMPLATE) as z:
            clean = world04.patch_runtime(z.read(world04.SCRIPT))
        self.assertNotIn(b'missionCommands.addCommandForCoalition(BLUE,"Stasi |', clean)
        self.assertIn(b'"CTLD - Stasi supplies"', clean)
        for label in (b'Load ', b'Unload at FARP', b'Unload field supplies',
                      b'Cargo status', b'HQ supply stock'):
            self.assertIn(label, clean)
        self.assertIn(b'function transport.resolve', clean)
        self.assertIn(b'function landingTests.control', clean)

    def test_fail_closed(self):
        with self.assertRaises(ValueError):
            player_menus.patch_runtime(b'-- unexpected template')


if __name__ == '__main__':
    unittest.main()
