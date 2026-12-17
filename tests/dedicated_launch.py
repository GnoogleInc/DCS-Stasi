"""Offline dedicated launch: separate profile, mission, native command and credentials."""
import sys
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import dedicated_host as host


class DedicatedLaunch(unittest.TestCase):
    def test_profile_validation(self):
        self.assertEqual(host.profile_name('DCS.Stasi'),'DCS.Stasi')
        for name in ('DCS','../DCS','DCS.Stasi/other','DCS..',''):
            with self.assertRaises(ValueError):host.profile_name(name)

    def test_server_executable_and_config(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            profile=root/'Saved Games'/'DCS.Stasi'
            install=root/'DCS World Server'
            exe=install/'bin'/'DCS.exe'
            exe.parent.mkdir(parents=True);exe.touch()
            with self.assertRaises(FileNotFoundError):host.server_executable(profile,install)
            (install/'Mods'/'terrains'/'Syria').mkdir(parents=True)
            self.assertEqual(host.server_executable(profile,install),exe)
            self.assertEqual(host.server_executable(profile,prompt=lambda _:self.fail('should reuse saved path')),exe)
            self.assertEqual(host.command(exe,'DCS.Stasi'),[str(exe),'--server','--norender','-w','DCS.Stasi'])
            mission=profile/'Missions'/'Stasi'/'Fresh campaign.miz'
            mission.parent.mkdir(parents=True);mission.touch()
            password=host.prepare(profile,mission,'192.168.1.7',players=6)
            cfg=profile/'Config'/'serverSettings.lua'
            first=cfg.read_text()
            for token in ('["isPublic"] = false','["pause_without_clients"] = true','["maxPlayers"] = 6','192.168.1.7',password,str(mission)):
                self.assertIn(token,first)
            second=host.prepare(profile,mission,'192.168.1.7')
            self.assertNotEqual(password,second)
            self.assertIn(second,cfg.read_text())
            self.assertEqual((cfg.parent/'serverSettings.stasi.previous.lua').read_text(),first)
            self.assertFalse((root/'Saved Games'/'DCS').exists())
            with self.assertRaises(FileNotFoundError):host.prepare(profile,mission.with_suffix('.bad'),'192.168.1.7')
            with self.assertRaises(ValueError):host.prepare(profile,mission,'192.168.1.7',name='invalid\nname')
            self.assertIn(second,cfg.read_text())

    def test_launcher_prepares_before_start(self):
        import launch03
        with tempfile.TemporaryDirectory() as d:
            profile=Path(d)/'DCS.Stasi'
            log=profile/'Logs'/'dcs.log'
            mission=profile/'Missions'/'Stasi.miz'
            mission.parent.mkdir(parents=True);mission.touch()
            exe=Path(d)/'bin'/'DCS.exe'
            exe.parent.mkdir();exe.touch()
            args=SimpleNamespace(dedicated=True,dcs=exe,profile='DCS.Stasi',log=log,
                server_name='Stasi Syria',game_port=10308,max_players=8)
            server=SimpleNamespace(server_address=('192.168.1.7',8765),server_port=8765,
                serve_forever=lambda:None,shutdown=lambda:None)
            def spawn(command,**kwargs):
                text=(profile/'Config'/'serverSettings.lua').read_text()
                self.assertIn(str(mission),text)
                self.assertEqual(command,host.command(exe,'DCS.Stasi'))
                return SimpleNamespace(pid=100)
            with patch.object(launch03.subprocess,'Popen',side_effect=spawn) as proc, patch.object(launch03,'monitor',return_value=0), patch.object(launch03,'report'), patch('builtins.print'):
                self.assertEqual(launch03.run_server(server,args,mission,object(),'temporary'),0)
                proc.assert_called_once()

if __name__=='__main__':unittest.main()
