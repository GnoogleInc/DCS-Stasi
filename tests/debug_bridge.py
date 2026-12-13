"""Offline bridge validation with simulated DCS log acknowledgements."""
import sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import DebugBridge
from commander03 import Reader,parse_tail
SESSION='a'*32
def ready(session=SESSION):
    return f'[STASI-03f] debug ready session={session}\n'.encode()
def heartbeat(t):
    return f'[STASI-03f] elapsed={t} heartbeat Rayak | stock=Su-25T:4 | occupied=0 | parked=2 | held=0 | lost=0\n'.encode()
class Tests(unittest.TestCase):
    def test_commands(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'Logs'/'dcs.log';p.parent.mkdir()
            reader=Reader(p)
            bridge=DebugBridge(reader,['Su-25T','F-16C_50'])
            self.assertFalse(bridge.status()['enabled'])
            p.write_bytes(ready()+heartbeat(1))
            self.assertFalse(bridge.status()['enabled'])
            with p.open('ab') as f:f.write(ready()+heartbeat(16))
            self.assertTrue(bridge.status()['enabled'])
            for q in [{'action':'add','kind':'x','quantity':1},{'action':'add','kind':'Su-25T','quantity':True},{'action':'supplier','kind':'C-17A','quantity':2},{'action':'add','kind':'Su-25T','quantity':11}]:
                with self.assertRaises(ValueError):bridge.submit(q)
            result=bridge.submit({'action':'add','kind':'F-16C_50','quantity':2})
            self.assertEqual(bridge.path.read_text(),f"{SESSION}|{result['id']}|add|F-16C_50|2\n")
            self.assertFalse(bridge.status()['enabled'])
            with self.assertRaises(RuntimeError):bridge.submit({'action':'remove','kind':'Su-25T','quantity':1})
            with p.open('ab') as f:f.write(f"[STASI-03f] debug ack session={SESSION} id={result['id']} result=applied detail=added\n".encode())
            self.assertEqual(bridge.status()['last']['result'],'applied')
            self.assertFalse(bridge.path.exists())
            self.assertTrue(bridge.status()['enabled'])
    def test_frame(self):
        self.assertEqual(parse_tail(heartbeat(10))[1]['release'],'03f')
if __name__=='__main__':unittest.main()
