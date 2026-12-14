"""Session-bound startup gate readback; no DCS instance required."""
import sys
import tempfile
import time
import os
import unittest
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge

class Gate(unittest.TestCase):
    def test_session_and_pulse(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            obj=SimpleNamespace(root=root,campaign=SimpleNamespace(session='a'*32,boot='b'*32))
            def read():
                return DebugBridge.startup_gate(obj)
            pulse=root/'hook.pulse'
            state=root/'startup.state'
            self.assertEqual(read(),'loading')
            pulse.write_text('host')
            state.write_text('b'*32+'|restore')
            self.assertEqual(read(),'restore')
            state.write_text('b'*32+'|ready')
            self.assertEqual(read(),'loading')
            state.write_text('a'*32+'|ready')
            self.assertEqual(read(),'ready')
            state.write_text('a'*32+'|warehouse_error')
            self.assertEqual(read(),'warehouse_error')
            state.write_text('a'*32+'|ready')
            os.utime(pulse,(time.time()-60,time.time()-60))
            self.assertEqual(read(),'loading')
            pulse.touch()
            state.write_text('a'*32+'|')
            self.assertEqual(read(),'loading')

if __name__=='__main__':
    unittest.main()
