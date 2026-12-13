"""Regression tests for read-only Commander 03; no DCS installation required."""
import json, tempfile, threading, unittest
from pathlib import Path
from urllib.request import urlopen, Request
from urllib.error import HTTPError
from http.server import ThreadingHTTPServer
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from commander03 import Reader, parse_tail, catalog, handler, CONFIG, REFERENCE, HTML

def line(t=0,event='heartbeat',free=11,revision=0):
    return (f'2026-12-13 00:00:00 INFO SCRIPTING: [STASI-02] elapsed={t:.1f} {event} HQ Rayak | $250000 | fleet {free}/11 available | revision {revision}\n').encode()

class CommanderTests(unittest.TestCase):
    def test_frames(self):
        a=line();b=line(2,'checkout AS-004 unit=42',10,1)
        self.assertEqual(parse_tail(a+b)[1]['available'],10)
        self.assertEqual(parse_tail(a+b[:-1])[1]['available'],11)
        self.assertIsNone(parse_tail(b[:-1]))
        self.assertIsNone(parse_tail(a.replace(b'STASI-02',b'STASI-01a')))
        self.assertIsNone(parse_tail(line(free=12)))
        self.assertNotIn('unit',json.dumps(parse_tail(b)[1]))
    def test_native_frames(self):
        b=b'[STASI-03b] elapsed=2.0 heartbeat Rayak | A-10A=4 AH-64D_BLK_II=2 C-130J-30=1 Su-25T=4 | occupied=0\n'
        c=b'[STASI-03c] elapsed=2.0 heartbeat Rayak | A-10A=4 AH-64D_BLK_II=2 C-130J-30=1 MiG-21Bis=4 Su-25T=4 | occupied=0\n'
        self.assertEqual(parse_tail(b)[1]['available'],11)
        self.assertEqual(parse_tail(c)[1]['available'],15)
        self.assertEqual(parse_tail(c)[1]['stock']['MiG-21Bis'],4)
        self.assertIsNone(parse_tail(c[:-1]))
        self.assertIsNone(parse_tail(b.replace(b'03b',b'03c')))
        self.assertIsNone(parse_tail(c.replace(b'03c',b'03b')))
        self.assertIsNone(parse_tail(c.replace(b'MiG-21Bis=4',b'MiG-21Bis=10001')))
    def test_liveness(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'dcs.log';clock=[0];r=Reader(p,lambda:clock[0])
            self.assertEqual(r.snapshot()['status'],'waiting')
            p.write_bytes(line())
            self.assertEqual(r.snapshot()['status'],'historical')
            with p.open('ab') as f:f.write(line(15))
            clock[0]=15;self.assertEqual(r.snapshot()['status'],'recent')
            with p.open('ab') as f:f.write(b'unrelated logs\n')
            clock[0]=51;self.assertEqual(r.snapshot()['status'],'stale')
            p.write_bytes(b'new log\n')
            self.assertEqual(r.snapshot()['status'],'waiting')
            p.write_bytes(line(0,'ready'))
            self.assertEqual(r.snapshot()['status'],'historical')
    def test_catalogue(self):
        items={x['model']:x for x in catalog()}
        self.assertEqual(len(items),len(CONFIG['aircraft_prices']))
        self.assertEqual(items['Su-25T']['price'],35000)
        self.assertEqual(sum(x['opening'] for x in items.values()),15)
        self.assertEqual(items['MiG-21Bis']['opening'],4)
    def test_legacy_reference(self):
        self.assertIn('Su-25T',REFERENCE['compatibility'])
        mapped={w['item']:w for w in REFERENCE['weapons']}
        self.assertTrue(set(REFERENCE['compatibility']['Su-25T'])<=set(mapped))
        self.assertEqual(mapped['weapons.bombs.GBU_12']['price'],CONFIG['catalog']['gbu12']['price'])
        self.assertNotIn('price',mapped['weapons.bombs.BetAB_500'])
        self.assertTrue(any(w['item']=='M 818' for w in REFERENCE['equipment']))
        self.assertIn("border-radius:0",HTML)
        self.assertIn("Campaign Command",HTML)
    def test_http(self):
        with tempfile.TemporaryDirectory() as d:
            r=Reader(Path(d)/'dcs.log')
            with ThreadingHTTPServer(('127.0.0.1',0),handler(r)) as s:
                t=threading.Thread(target=s.serve_forever,daemon=True);t.start()
                base='http://127.0.0.1:'+str(s.server_port)
                try:
                    with urlopen(base+'/') as response:
                        self.assertIn('Campaign Command',response.read().decode())
                    with urlopen(base+'/api/reference') as response:
                        self.assertEqual(json.load(response),REFERENCE)
                    with urlopen(base+'/api/state') as response:
                        self.assertEqual(json.load(response)['status'],'waiting')
                    with urlopen(base+'/api/catalog') as response:
                        self.assertEqual(len(json.load(response)),len(CONFIG['aircraft_prices']))
                    with self.assertRaises(HTTPError) as e:urlopen(Request(base+'/api/state',data=b'{}'))
                    self.assertEqual(e.exception.code,405)
                    with self.assertRaises(HTTPError) as e:urlopen(Request(base+'/',headers={'Host':'evil.example'}))
                    self.assertEqual(e.exception.code,403)
                finally:s.shutdown();t.join()

if __name__=='__main__':unittest.main()
