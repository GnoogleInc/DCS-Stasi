"""Exercise real loopback sockets, with a simulated peer for LAN admission."""
import http.client
import re
import socket
import sys
import threading
from contextlib import contextmanager
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch, Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rebuild'))
import commander03
import desktop
import host_http
from manage04 import checkpoint_fleet
import native_campaign as native

@contextmanager
def running(handler):
    with host_http.ThreadingHTTPServer(('127.0.0.1', 0), handler) as server:
        thread = threading.Thread(target=server.serve_forever, args=(0.02,))
        thread.start()
        try:
            yield server.server_port
        finally:
            server.shutdown()
            thread.join()


def request(port, path, fields=(), body=None):
    conn = http.client.HTTPConnection('127.0.0.1', port, timeout=3)
    try:
        conn.putrequest('GET' if body is None else 'POST', path, skip_host=True)
        for name, value in fields:
            conn.putheader(name, value)
        conn.endheaders(body)
        if body is not None and ("Content-Length",str(len(body)+1)) in fields:
            conn.sock.shutdown(socket.SHUT_WR)
        response = conn.getresponse()
        return response.status, response.read()
    finally:
        conn.close()


def exercise():
    assert checkpoint_fleet('a:Su-25T|o:Su-25T|h:A-10A|l:A-10A|r:A-10A|a:Su-25T') == {'Su-25T':2}
    assert checkpoint_fleet('|'.join(['a:Su-25T']*250)) == {'Su-25T':250}
    for invalid in ('', 'o:Unknown', 'x:Su-25T', 'a:Su-25T|', 'a:Su-25T|o:Unknown',
                    'a:Su-25T\x00', 'a:Su-25T|h:é', '|'.join(['a:Su-25T']*251)):
        try:
            checkpoint_fleet(invalid)
        except ValueError:
            continue
        raise AssertionError(invalid)
    try:
        with host_http.ThreadingHTTPServer(('0.0.0.0',0), None):
            raise AssertionError('Wildcard listener')
    except ValueError:
        pass
    control = Mock()
    with running(desktop.handler(control)) as port:
        host = f'127.0.0.1:{port}'
        fields = [('Host',host)]
        status, page = request(port,'/',fields)
        assert status == 200
        token = re.search(rb"'X-Stasi-Desktop':'([0-9a-f]+)'",page)[1].decode()
        assert request(port,'/',fields*2)[0] == 400
        assert request(port,'/',[('Host',f'localhost:{port}')])[0] == 403
        fields += [('Origin','http://'+host), ('X-Stasi-Desktop',token)]
        body = b'{"action":"shutdown"}'
        assert request(port,'/control',fields+[('Content-Length',str(len(body)+1))],body)[0] == 400
        fields += [('Content-Length',str(len(body)))]
        assert request(port,'/control',fields+[('Transfer-Encoding','chunked')],body)[0] == 403
        assert request(port,'/control',fields+[fields[-1]],body)[0] == 400
        control.control.assert_not_called()
        assert request(port,'/control',fields,body)[0] == 202
        control.control.assert_called_once_with('shutdown')
    debug = SimpleNamespace(token='fixture',submit=Mock(return_value={'ok':True}))
    with running(commander03.handler(SimpleNamespace(),debug)) as port:
        host = f'localhost:{port}'
        fields = [('Host',host),('Origin','http://'+host),('X-Stasi-Debug','fixture'),
                  ('Content-Type','application/json'),('Content-Length','2')]
        for i, value, code in [(0,'localhost',403),(1,'http://localhost',403),(2,'invalid',403),
                               (3,'text/plain',415),(4,'+2',400),(4,'2049',400)]:
            bad = list(fields)
            bad[i] = (fields[i][0],value)
            assert request(port,'/api/debug',bad,b'{}')[0] == code
        assert request(port,'/control',fields,b'{}')[0] == 405
        debug.submit.assert_not_called()
        assert request(port,'/api/debug',fields,b'{}')[0] == 202
        debug.submit.assert_called_once_with({},'')
    for peer in ('10.0.0.1','172.16.0.1','172.31.255.255','192.168.0.1','172.32.0.1','127.0.0.1'):
        headers = http.client.HTTPMessage()
        headers['Host']='192.168.1.1:8765'
        req = SimpleNamespace(headers=headers,server=SimpleNamespace(server_port=8765),
                              path='/',command='GET',client_address=(peer,9999))
        permitted = host_http.private_ipv4(peer)
        assert host_http.admission(req,lan='192.168.1.1',auth=b'test') == (-401 if permitted else -403)
        headers['Authorization']='test'
        assert host_http.admission(req,lan='192.168.1.1',auth=b'test') == (0 if permitted else -403)


native.prepare(print)
assert native.lib
exercise()
with patch.object(native,'lib',None):
    exercise()
print('Native and fallback listeners, desktop controls, LAN access and Commander orders passed.')
