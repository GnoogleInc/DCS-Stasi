"""Shared desktop and Commander listener and request checks."""
import hmac
import ipaddress
import socket
from http.server import ThreadingHTTPServer as HTTPServer

import native_campaign as native
from manage04 import MAX

LAN_NETWORKS = tuple(ipaddress.IPv4Network(n) for n in ('10.0.0.0/8','172.16.0.0/12','192.168.0.0/16'))


def private_ipv4(value):
    try:
        address = ipaddress.IPv4Address(value)
    except (ValueError, TypeError):
        return False
    return any(address in network for network in LAN_NETWORKS)


class ThreadingHTTPServer(HTTPServer):
    request_queue_size = 32

    def server_bind(self):
        address, port = self.server_address
        if address != '127.0.0.1' and not private_ipv4(address):
            raise ValueError('Choose loopback or a private IPv4 address.')
        if not 0 <= port <= 65535:
            raise ValueError('Invalid port.')
        if native.lib:
            error = native.lib.host_listen(self.socket.fileno(), socket.inet_aton(address),
                                           port, self.request_queue_size)
            if error:
                raise OSError(error, f'Cannot listen on {address}:{port}')
        else:
            if hasattr(socket, 'SO_EXCLUSIVEADDRUSE'):
                self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
            else:
                self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.socket.bind(self.server_address)
            self.socket.listen(self.request_queue_size)
        self.server_address = self.socket.getsockname()
        self.server_name, self.server_port = self.server_address

    def server_activate(self):
        # Binding and listening are a single native call.
        pass

    def get_request(self):
        client, address = super().get_request()
        client.settimeout(10)
        return client, address


def _fallback(desktop, peer, lan, port, host, origin, path, post, authenticated,
              writable, token_ok, media, transfer, length):
    if lan:
        if desktop or not private_ipv4(peer):
            return -403
        names = (lan,)
    else:
        if peer != '127.0.0.1':
            return -403
        names = ('127.0.0.1',) if desktop else ('127.0.0.1', 'localhost')
    allowed = tuple(f'{name}:{port}' for name in names)
    if not desktop and (not post or port == 80):
        allowed += names
    if host not in allowed:
        return -403
    if lan and not authenticated:
        return -401
    if not post:
        return 0
    if desktop:
        if path not in ('/host', '/control') or transfer:
            return -403
        limit = MAX + 16384
    else:
        limits = {'/api/campaign': MAX+1024, '/api/enemy-settings': 16384,
                  '/api/market': 8192, '/api/debug-market': 8192, '/api/ground': 8192,
                  '/api/debug': 2048, '/api/debug-money': 2048}
        if not writable or path not in limits:
            return -405
        limit = limits[path]
    if not token_ok or origin != 'http://' + host:
        return -403
    if not desktop and (transfer or media != 'application/json'):
        return -415
    if not length.isascii() or not length.isdecimal():
        return -400
    n = int(length)
    return n if 0 < n <= limit else -400


def admission(request, *, desktop=False, token=None, lan=None, auth=None):
    """Return body length (zero for GET) or a negative HTTP status."""
    headers = request.headers
    key = 'X-Stasi-Desktop' if desktop else 'X-Stasi-Debug'
    for name in ('Host','Origin','Authorization','Content-Type','Content-Length',key,'X-Stasi-Session'):
        if len(headers.get_all(name, [])) > 1:
            return -400
    authenticated = auth is not None and hmac.compare_digest(headers.get('Authorization','').encode(), auth)
    token_ok = bool(token) and hmac.compare_digest(headers.get(key,'').encode(), token.encode())
    host = headers.get('Host','')
    origin = headers.get('Origin','')
    media = headers.get('Content-Type','').split(';')[0]
    length = headers.get('Content-Length','0')
    path = request.path
    if len(length) > 16 or any('\x00' in v for v in (host,origin,path,media,length)):
        return -400
    peer = request.client_address[0]
    port = request.server.server_port
    flags = (request.command == 'POST', authenticated, bool(token), token_ok)
    transfer = 'Transfer-Encoding' in headers
    if native.lib:
        return native.lib.host_request(desktop, socket.inet_aton(peer), (lan or '').encode(), port,
            host.encode(), origin.encode(), path.encode(), *flags, media.encode(), transfer, length.encode(), MAX)
    return _fallback(desktop, peer, lan, port, host, origin, path, *flags, media, transfer, length)


def read_body(request, size):
    body = request.rfile.read(size)
    if len(body) != size:
        raise ValueError('Incomplete request body.')
    return body
