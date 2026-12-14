"""Regression for transient Windows locks during request receipt cleanup."""
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import release
from debug_bridge import DebugBridge

class Sharing(unittest.TestCase):
    def test_acknowledged_request_locked(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'Logs'/'dcs.log'
            path.parent.mkdir()
            reader=SimpleNamespace(path=path,snapshot=lambda:dict(release=release.CURRENT,status='recent'))
            b=DebugBridge(reader,['Su-25T'])
            session='a'*32
            b.economy_view=(session,{'defeated':False},[],0)
            b.campaign=SimpleNamespace(loaded=True)
            prefix=release.prefix()
            lines=[prefix+b'debug ready session='+session.encode()]
            b._read=lambda:lines
            self.assertTrue(b.status()['enabled'])
            first=b.submit(dict(action='add',kind='Su-25T',quantity=1))
            original=b.path.read_bytes()
            lines.append(prefix+f"debug ack session={session} id={first['id']} result=applied detail=added".encode())
            real=Path.unlink
            def locked(p,*a,**kw):
                if p==b.path:
                    error=PermissionError('simulated sharing violation')
                    error.winerror=32
                    raise error
                return real(p,*a,**kw)
            with patch.object(Path,'unlink',locked):
                status=b.status()
                self.assertEqual(status['last']['result'],'applied')
                self.assertFalse(status['pending'])
                self.assertFalse(status['enabled'])
                self.assertTrue(b.request_cleanup)
                with self.assertRaises(RuntimeError):
                    b.submit(dict(action='add',kind='Su-25T',quantity=1))
                self.assertEqual(b.path.read_bytes(),original)
            self.assertTrue(b.status()['enabled'])
            self.assertFalse(b.path.exists())
            second=b.submit(dict(action='add',kind='Su-25T',quantity=1))
            self.assertNotEqual(first['id'],second['id'])
            self.assertTrue(b.path.exists())

    def test_session_change_locked(self):
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'Logs'/'dcs.log'
            path.parent.mkdir()
            reader=SimpleNamespace(path=path,snapshot=lambda:{})
            b=DebugBridge(reader,[])
            b.path.write_text('stale request')
            b._read=lambda:[release.prefix()+b'debug ready session='+b'b'*32]
            real=Path.unlink
            def locked(p,*a,**kw):
                if p==b.path:
                    error=PermissionError('simulated sharing violation')
                    error.winerror=32
                    raise error
                return real(p,*a,**kw)
            with patch.object(Path,'unlink',locked):
                state=b.status()
                self.assertEqual(state['session'],'b'*32)
                self.assertTrue(b.request_cleanup)
                self.assertFalse(state['enabled'])
            b.status()
            self.assertFalse(b.request_cleanup)
            self.assertFalse(b.path.exists())

if __name__=='__main__':
    unittest.main()
