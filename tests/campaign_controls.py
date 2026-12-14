"""Host campaign control integration tests on disposable profiles."""
import hashlib,json,threading,unittest
from http.client import HTTPConnection
from http.server import ThreadingHTTPServer
import checkpoints04
from campaign04 import Campaign,encode,atomic
from inventory05 import counts
from commander03 import handler

class Controls(unittest.TestCase):
    runlua=checkpoints04.Checkpoints.runlua
    def setUp(self):
        checkpoints04.Checkpoints.setUp(self)
        self.bridge.campaign=self.c
        server=ThreadingHTTPServer(('127.0.0.1',0),handler(self.bridge.reader,self.bridge))
        self.port=server.server_port
        threading.Thread(target=server.serve_forever,daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)

    def call(self,action='status',code=200,token=None,**kwargs):
        c=HTTPConnection('127.0.0.1',self.port,timeout=3)
        q=dict(action=action)
        if action!='status':
            q.update(revision=self.c.revision,session=self.c.session)
        q.update(kwargs)
        c.request('POST','/api/campaign',json.dumps(q),{'Origin':f'http://127.0.0.1:{self.port}',
                    'Content-Type':'application/json','X-Stasi-Debug':token or self.bridge.token})
        r=c.getresponse()
        raw=r.read()
        c.close()
        self.assertEqual(r.status,code,raw[:200])
        return json.loads(raw) if code!=403 else None

    def test_selection(self):
        self.call(code=403,token='bad')
        self.c.begin('a'*32)
        self.c.commit(60,'a:Su-25T;')
        old=self.call()
        key=old['history'][0]['id']
        exported=self.call('export',id=key)
        self.call('load',id=key)
        self.call('new',409,revision=old['revision'])
        self.c.commit(120,'l:Su-25T;')
        self.assertEqual(self.c.load()['seconds'],120)
        self.c=Campaign(self.bridge)
        self.bridge.campaign=self.c
        self.c.begin('b'*32)
        self.assertEqual(self.c.load()['seconds'],60)
        self.assertEqual(len(self.call()['history']),3)
        self.call('new')
        self.call('cancel')
        self.assertIsNone(self.call()['pending'])
        self.call('new')
        self.c.begin('c'*32)
        self.assertEqual(self.c.load()['fleet'],'new')
        self.call('import',file=exported)
        self.c.begin('d'*32)
        self.assertEqual(self.c.load(),exported['data'])
        self.call('export',409,id='../market.json')

    def test_integrity(self):
        self.c.begin('a'*32)
        self.c.commit(60,'a:Su-25T;')
        key=self.call()['history'][0]['id']
        file=self.call('export',id=key)
        file['data']['seconds']=61
        self.call('import',400,file=file)
        file['data']['orders']=[dict(id='a'*32,kind='C-130',action='supplier',status='complete',basket={'truck':1},cost=1,mass=1000)]
        file['sha256']=hashlib.sha256(encode(file['data'])).hexdigest()
        self.call('import',400,file=file)
        self.assertIsNone(self.call()['pending'])
        (self.c.root/'save-000000000001.json').write_bytes(b'bad')
        self.assertFalse(self.call()['history'][0]['valid'])

    def test_recovery_and_replay(self):
        self.c.begin('a'*32)
        self.c.commit(60,'a:Su-25T;')
        with self.assertRaises(ValueError):
            self.c.commit(59,'a:Su-25T;')
        with self.assertRaises(ValueError):
            self.c.commit(61,'a:Su-25T;'+'|'.join(['a'*32+':applied']*2))
        self.c.selector.write_bytes(b'partial')
        self.c=Campaign(self.bridge)
        self.bridge.campaign=self.c
        with self.assertRaises(RuntimeError):
            self.c.begin('b'*32)
        self.call('load',id=self.call()['history'][0]['id'])
        self.c.begin('b'*32)
        self.assertEqual(self.c.load()['seconds'],60)

    def test_manual(self):
        self.call('save',409)
        self.runlua('assert(not ready)')
        self.runlua('assert(ready)')
        request=self.call('save')['request']
        self.call('save',409)
        self.c.commit(1,'a:Su-25T;')
        self.assertEqual(self.call()['waiting'],request)
        self.log.write_bytes(b'')
        self.c.pos=0
        self.c.partial=b''
        packet=self.c.session
        # runlua starts a new Lua VM. Ignore its simulated startup banner here.
        src=self.src
        self.src=src.replace('log("resume "..boot.." "..worldStamp)','').replace('local ready=false','local ready=true')
        self.src+='\ndepot.desired=depot.parse("'+counts({'aim120':16,'aim9x':16,'gbu12':12,'mk82':24})+'")\ndebugSession="'+packet+'"\n'
        self.runlua('assert(checkpointRequested);checkpoint(6);assert(sequenceNo==1)')
        self.assertEqual(self.call()['confirmed'],request)
        self.assertIsNone(self.call()['waiting'])
        self.assertEqual(self.c.load()['seconds'],6)

if __name__=='__main__':unittest.main()
