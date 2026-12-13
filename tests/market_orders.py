"""Exercise the Market with a real HTTP handler and simulated DCS reports."""
import json, sys, threading, unittest
from pathlib import Path
from http.server import ThreadingHTTPServer
from http.client import HTTPConnection
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import host_bridge
from commander03 import handler,CONFIG

class Market(unittest.TestCase):
    setUp=host_bridge.Host.setUp
    frame=host_bridge.Host.frame

    def test_delivery(self):
        b=self.bridge
        server=ThreadingHTTPServer(('127.0.0.1',0),handler(self.reader,b))
        threading.Thread(target=server.serve_forever,daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        port=server.server_port
        def api(body=None,expected=200):
            c=HTTPConnection('127.0.0.1',port,timeout=3)
            if body is None:
                c.request('GET','/api/state')
            else:
                c.request('POST','/api/market',json.dumps(body),{'Origin':f'http://127.0.0.1:{port}',
                    'Content-Type':'application/json','X-Stasi-Debug':b.token,'X-Stasi-Session':self.session})
            r=c.getresponse()
            data=json.loads(r.read())
            c.close()
            self.assertEqual(r.status,expected,data)
            return data
        q=dict(kind='C-130',basket={'truck':18},revision=0)
        api(q,409)
        (b.root/'hook.pulse').touch()
        for n in [19,0,-1,True]:
            api(dict(q,basket={'truck':n}),400)
        item=api(q,202)
        self.assertIn('|supplier|C-130|1|0:0:0:0',b.path.read_text())
        with self.log.open('a') as log:
            print(f'[STASI-05e] depot {self.session} 16:16:12:23',file=log)
        self.assertEqual(api()['depot']['mk82'],23)
        api(q,409)
        def event(kind,msg,ident=item['id']):
            with self.log.open('a') as f:
                print(f'[STASI-05e] debug {kind} session={self.session} id={ident} {msg}',file=f)
        event('ack','result=applied detail=dispatched')
        event('flight','type=C-130 state=parked')
        self.assertEqual(api()['market']['stock'],{})
        api(q,409)
        event('flight','type=C-130 state=complete')
        with self.log.open('a') as log:
            print(f"[STASI-05e] transport {self.session} {item['id']} C-130 outbound",file=log)
        self.assertEqual(api()['market']['transports'][item['id']],'outbound')
        for _ in range(2):
            m=api()['market']
            self.assertEqual(m['availableCash'],142000)
            self.assertEqual(m['stock'],{'truck':18})
        plane=api(dict(kind='C-130J-30',basket={},revision=1),202)
        self.assertIn('|receipt|C-130J-30|1',b.path.read_text())
        event('ack','result=rejected detail=unavailable',plane['id'])
        self.assertEqual(api()['market']['availableCash'],142000)
        self.session='b'*32
        self.frame(30)
        self.assertEqual(api()['market']['orders'],[])

if __name__=='__main__':
    unittest.main()
