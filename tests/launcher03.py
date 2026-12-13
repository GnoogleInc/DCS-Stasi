"""Offline Windows lifecycle simulation with a real loopback HTTP server."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch
from urllib.request import urlopen

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import launch03 as app
from commander03 import connection


class Launcher(unittest.TestCase):
    def test_tasklist(self):
        listing = '"DCS.exe","22","Console"\r\n"DCS_updater.exe","33"\r\n"other.exe","42"'
        with patch.object(subprocess, 'check_output', return_value=listing):
            self.assertEqual(app.processes(), [('dcs.exe','22'),('dcs_updater.exe','33')])
        with patch.object(subprocess, 'check_output', return_value=''):
            with self.assertRaises(ValueError):
                app.processes()

    def simulate(self, manual):
        with tempfile.TemporaryDirectory() as tmp:
            args = Mock(dcs=Path(tmp)/'DCS.exe', log=Path(tmp)/'Logs/dcs.log')
            reader = app.Reader(args.log)
            bridge = app.DebugBridge(reader, [])
            t = [0]
            def advance(seconds):
                t[0] += seconds
                self.assertLess(t[0], 130)
            def processes():
                if t[0] == 10:
                    raise subprocess.TimeoutExpired('tasklist', 8)
                if t[0] == 34:
                    return [('dcs_updater.exe','8')]
                if t[0] == 42:
                    (bridge.root/'hook.pulse').write_text('host')
                    return [('dcs.exe','77')]
                if t[0] == 44:
                    with urlopen(f'http://127.0.0.1:{server.server_port}/api/state',timeout=2) as r:
                        data = json.load(r)
                    self.assertEqual(data['process'],'running')
                    self.assertEqual(data['hook'],'active')
                    self.assertEqual(data['status'],'waiting')
                return []
            child = Mock(pid=7)
            child.poll.return_value = 0
            with app.ThreadingHTTPServer(('127.0.0.1',0),app.handler(reader,bridge)) as server, \
                 app.installed_debug_hook(bridge), patch.object(app,'processes',processes), \
                 patch.object(app,'time',Mock(monotonic=lambda:t[0],sleep=advance)), \
                 patch.object(app.webbrowser,'open'), patch.object(app,'report'), \
                 patch.object(subprocess,'Popen',side_effect=OSError() if manual else None,return_value=child):
                self.assertEqual(connection(reader,bridge)['hook'],'waiting')
                self.assertEqual(app.run_server(server,args,app.MISSION,reader),0)
                self.assertEqual(t[0],74)
            self.assertFalse((bridge.profile/'Scripts/Hooks/StasiDebugHook.lua').exists())

    def test_handover(self):
        self.simulate(False)

    def test_manual_start(self):
        self.simulate(True)


if __name__ == '__main__':
    unittest.main()
