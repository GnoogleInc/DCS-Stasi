"""Host and dashboard regression checks. No DCS or live profile required."""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'rebuild'))
import commander03
import release
from debug_bridge import DebugBridge, LANDING_CASES, landing_status


class Commander(unittest.TestCase):
    def test_reports_share_current_session_and_ignore_incomplete_lines(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder)/'Logs/dcs.log'
            log.parent.mkdir()
            reader = commander03.Reader(log)
            bridge = DebugBridge(reader, [])
            session = 'a'*32
            other = 'b'*32
            prefix = release.prefix().decode()
            log.write_bytes(('\r\n'.join(prefix + line for line in [
                f'debug ready session={session}',
                f'garrison status {session} 3 2 1',
                f'civilian status {session} 0 0 0 0 0 0 waiting_players',
                f'civilian status {session} 1 2 3 10 4 4 running',
                f'civilian status {other} 9 9 9 9 9 9 blocked',
                f'garrison status {other} 9 9 9',
                f'civilian status {session} 0 0 0 0 0 0 busy',
            ])).encode())
            with patch.object(bridge, '_read', wraps=bridge._read) as read:
                with patch.object(reader, 'snapshot', wraps=reader.snapshot) as heartbeat:
                    state = commander03.connection(reader, bridge, include_debug=True)
                    heartbeat.assert_called_once_with()
                self.assertEqual(state['debug']['session'],session)
                read.assert_called_once_with()
            self.assertEqual(state['garrisons'], dict(active=3, cleared=2, review=1))
            self.assertEqual(state['civilianTraffic'], dict(cargo=1, jet=2, light=3,
                             spawned=10, rejected=4, removed=4, state='running'))
            log.write_bytes(b'')
            self.assertIsNone(commander03.connection(reader, bridge)['civilianTraffic'])

    def test_heartbeat_offset_and_freshness(self):
        report = release.prefix()+b'elapsed=10 heartbeat Rayak | stock=Su-25T:4 | occupied=0 | parked=2 | held=0 | lost=0'
        noise = b'unrelated simulator log\r\n'*300
        raw = noise + report + b'\r\n' + noise + report.replace(b'10 ',b'20 ')
        offset, data = commander03.parse_tail(raw)
        self.assertEqual((offset, data['elapsed']), (len(noise), 10))
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder)/'dcs.log'
            now = [1]
            reader = commander03.Reader(log, clock=lambda:now[0])
            log.write_bytes(raw)
            self.assertEqual(reader.snapshot()['status'], 'historical')
            log.write_bytes(raw+b'\n')
            self.assertEqual(reader.snapshot()['status'], 'recent')
            now[0] += commander03.STALE + 1
            log.write_bytes(raw+b'\n'+noise)
            self.assertEqual(reader.snapshot()['status'], 'stale')

    def test_landing_report_requires_exact_case_count(self):
        session='a'*32
        prefix=release.prefix()+b'landing suite '+session.encode()+b' - running '
        row=b'queued:0:0:0:-:0'
        valid=prefix+b'|'.join([row]*len(LANDING_CASES))
        self.assertEqual(len(landing_status([valid],session)['rows']),len(LANDING_CASES))
        for invalid in [prefix+row,valid+b'|'+row]:
            self.assertEqual(landing_status([invalid],session)['state'],'idle')

    @unittest.skipUnless(shutil.which('node'), 'Node required for browser script syntax')
    def test_dashboard_parses(self):
        html = (ROOT/'rebuild/Commander.html').read_text(encoding='utf8')
        scripts = re.findall(r'<script[^>]*>(.*?)</script>', html, re.S)
        self.assertTrue(scripts)
        subprocess.run(['node', '--check'], input='\n'.join(scripts).encode(), check=True)


if __name__ == '__main__':
    unittest.main()
