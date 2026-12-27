"""Run from the repository root after generating the host mission."""
from pathlib import Path
import sys,threading,http.client,base64,gzip

from unittest.mock import patch
from http.server import ThreadingHTTPServer
sys.path.insert(0,'rebuild')
import commander_map as cm
import commander03 as server
import release, debug_bridge, ground06, launch03
from lupa import lua51
import zipfile,world04,tempfile

session='a'*32
with tempfile.TemporaryDirectory() as tmp:
    mission=Path(tmp)/release.host_name('A')
    world04.prepare(mission,dict(seconds=0,fleet='new',orders=[]))
    with zipfile.ZipFile(mission) as archive:
        raw=archive.read(release.SCRIPT)
    lua=lua51.LuaRuntime()
    lua.compile(raw)
    src=raw.decode()
    def section(start,end):
        i=src.index(start)
        return src[i:src.index(end,i)]
    lines=[]
    lua.globals().record=lambda line:lines.append(release.prefix()+line.encode())
    lua.execute('''
    log=record
    debugSession=string.rep('a',32)
    timer={getTime=function()return 0 end,scheduleFunction=function(f)tick=f end}
    land={getHeight=function(p)return 550 end,getSurfaceType=function(p)return p.y<0 and 3 or 1 end}
    enemyAir={unit=function()return {getPoint=function()return {x=120,y=300,z=-90}end}end}
    ground={captureJobs={[120]={position={x=10,z=5},confirmed=true}}}
    started=0;campaignOffset=0
    ''')
    lua.execute(section('-- Sample one row','local debugQueue={}'))
    lua.execute('for i=1,224 do tick({},i)end')
    terrain=cm.Terrain()
    assert terrain.collect(session,lines)==224 and terrain.png.startswith(b'\x89PNG')
    assert terrain.rows[0][0]==(11 if release.CAUCASUS else 0) and terrain.rows[0][-1]==11
    lua.execute(section('function enemyAir.reportPath','-- Report native presence'))
    lua.execute('enemyAir.reportPath({id=15,waypointPlan={workIndex=2},gameRoute={{x=100,y=-70},{x=800,y=-300,alt=3000,speed=150}}},90)')
    lua.execute(section('function ground.publishCharterRoutes','-- Depart from an eligible'))
    lua.execute('ground.publishCharterRoutes(90)')
    assert cm.journeys(session,90,lines)[0]['mode']=='ground'
    assert not cm.journeys(session,120,lines)
    lines.append(release.prefix()+f'red live flight {session} 15 airborne 90 5 95 cap 120 cap routine 3000 150 130 group=abc loadout=clean route=12000,2,direct'.encode())
    flights=debug_bridge.DebugBridge.enemy_live_flights(None,session,90,lines)
    cm.tracks('b'*32,flights,lines)
    assert 'path' not in flights['15']
    cm.tracks(session,flights,lines)
    assert flights['15']['path'][1]==dict(x=800,z=-300,y=3000,speed=150)
    assert flights['15']['position']['z']==-90
    for mode in ('air','ground'):
        assert ground06.commander_order(dict(action='capture',site=120,mode=mode))[0]=='capture'
    reader=server.Reader(Path(tmp)/'dcs.log')
    reader.terrain=terrain
    with patch.object(server,'connection',return_value=dict(rows='x'*9000)) as build:
        with ThreadingHTTPServer(('127.0.0.1',0),server.handler(reader)) as host:
            threading.Thread(target=host.serve_forever,daemon=True).start()
            def get(path,headers):
                client=http.client.HTTPConnection('127.0.0.1',host.server_port,timeout=3)
                client.request('GET',path,headers=headers)
                response=client.getresponse()
                return response.status,response.read()
            assert get('/api/state',{'Host':'invalid'})[0]==403
            status,data=get('/api/state',{'Accept-Encoding':'gzip'})
            assert status==200 and gzip.decompress(data)==get('/api/state',{})[1] and build.call_count==1
            assert get('/api/terrain.png?v=224',{})[1]==terrain.png
            reader.shared.invalidate()
            get('/api/state',{})
            assert build.call_count==2
            host.shutdown()
    # Supply a simulated LAN peer to the actual policy in either implementation.
    class LanServer(ThreadingHTTPServer):
        def get_request(self):
            client, address = super().get_request()
            return client, ('192.168.1.11', address[1])

    protected=server.handler(reader,lan_address='192.168.1.10',lan_password='fixture')
    with LanServer(('127.0.0.1',0),protected) as host:
        threading.Thread(target=host.serve_forever,daemon=True).start()
        headers={'Host':f'192.168.1.10:{host.server_port}'}
        assert get('/api/sites',headers)[0]==401
        headers['Authorization']='Basic '+base64.b64encode(b'stasi:fixture').decode()
        assert get('/api/sites',headers)[0]==200
        assert get('/api/terrain.png?v=224',headers)[0]==200
        host.shutdown()
    assert launch03.lan_binding(None)==('127.0.0.1',None)
    assert launch03.lan_binding('192.168.1.10')[1]
print('Generated mission, map telemetry, capture commands, host caching and HTTP checks passed')
