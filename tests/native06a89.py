"""Differential checks for the optional C++ host library. Run from repo root."""
import os
import random
import sys
import timeit
from unittest.mock import patch

sys.path.insert(0,'rebuild')
import commander03
import commander_map
import debug_bridge
import enemy_regions25 as regions
import enemy_tracks
import native_campaign as native
import release
import strategy
import unitmap07

rng = random.Random(89)
native.prepare(print)
dll = native.lib
assert dll, 'This test requires a C++20 compiler'


def compare(fn, *args):
    def run():
        try:
            return fn(*args)
        except ValueError:
            return ValueError
    with patch.object(native,'lib',None):
        expected = run()
    actual = run()
    assert actual == expected, (fn,actual,expected)


def bench(fn, *args, loops=15):
    for library in (None,dll):
        with patch.object(native,'lib',library):
            timing = min(timeit.repeat(lambda:fn(*args),repeat=3,number=loops))
            print(fn.__name__, 'C++' if library else 'Python', round(1000*timing/loops,3),'ms')


grid = {i:[rng.randrange(64) for _ in range(224)] for i in range(224)}
for rows in ({},grid,{i:r for i,r in grid.items() if i%5}):
    compare(commander_map.relief, rows)

unit = b'2:ground:41:42:43:-32:1000000:10000:2400:300:12'
for row in (unit,unit[:-3],unit+b'|'+unit,b'none',b'',unit+b'|',unit+b':0',
            unit.replace(b'42',b'ff'),unit.replace(b'42',b'0'),
            unit.replace(b'42',b'zz'),unit.replace(b'1000000',b'1000001'),
            b'1:plane:43:41:44:1:3:1:0:0',b'1'+unit[1:]):
    for fog in (True,False):
        compare(unitmap07.parse,row,fog)
units = b'|'.join(f'{i%3}:plane:41:{str(i).encode().hex()}:42:{i}:-1:100:0:0'.encode() for i in range(3000))
assert len(unitmap07.parse(units,False))==3000
compare(unitmap07.parse,units,True)

sites = list(regions.SITES)
now = 3600
for _ in range(60):
    tracks = {i:dict(x=rng.randrange(-200000,300000),z=rng.randrange(-200000,300000),
                     seconds=rng.randrange(2500,3601),site='0') for i in range(rng.randrange(100))}
    state = dict(tracks=tracks,
        observations={k:dict(seconds=rng.randrange(now)) for k in rng.sample(sites,40)},
        intel={k:dict(seconds=rng.randrange(now),air=rng.randrange(8),airDefence=rng.randrange(4))
               for k in rng.sample(sites,30)},
        counterattacks={'1':dict(site=rng.choice(sites),kind='expand',status='pending')})
    compare(enemy_tracks.review_sites,tracks,now)
    compare(regions.reconnaissance_targets,state,now,{})
    events=[dict(site=rng.choice(sites[:3]),first=t,last=t,kind=rng.choice(['air','damage','presence']))
            for t in rng.choices(range(0,now,30),k=192)]
    compare(strategy.forecast,events,now)
events=[dict(site=k,first=t*600,last=t*600,kind='damage') for t,k in enumerate('12121')]
assert strategy.forecast(events,2400)==('2',66)
compare(strategy.forecast,events,3300)
compare(strategy.forecast,events+[events[-1]],2400)

session='a'*32
prefix=release.prefix()
raw=(b'other\n'+b'time '+prefix+b'unitmap '+session.encode()+b' '+b'x'*500+b'\r\n')*3200
raw+=prefix+f'red live flight {session} 120 airborne 90 5 95 escort 131 strike routine 2500 180 165 sam-diverted group=abc loadout=test'.encode()+b'\n'
raw+=prefix+f'capture status {session} 1 2 3'.encode()+b'\n'
bridge=object.__new__(debug_bridge.DebugBridge)
bridge.ground_results={}
status=dict(admitted=True,session=session,enabled=True,last=None)
data=dict(status='recent',hook='active',elapsed=90,fogOfWar=False,release=release.CURRENT)
def snapshot(raw):
    lines=native.read_log(raw)
    return (commander03.intelligence_snapshot(bridge,status,lines,90),
            commander03.map_snapshot(bridge,status,lines,data))
assert snapshot(raw)[0]['enemyLiveFlights']['120']['seconds']==90
compare(snapshot,raw)
for buf in (raw,b'',b'[STASI-other] foo\r\n',prefix+prefix+b'bad\n'):
    compare(native.read_log,buf)
if os.getenv('STASI_BENCH'):
    bench(commander_map.relief,grid,loops=4)
    bench(unitmap07.parse,units,False,loops=4)
    bench(enemy_tracks.review_sites,tracks,now)
    bench(regions.reconnaissance_targets,state,now,{})
    bench(snapshot,raw,loops=3)
print('Native campaign parity passed')
def path(raw):
    flights={'120':dict(seconds=90)}
    commander_map.tracks(session,flights,[prefix+f'red path {session} 90 120 1 '.encode()+raw])
    return flights
for sample in (b'-1:2:3:4,0:0:0:0',b'1:2:3:4,1:2:3:4,',b'1:2:3:4,2:3:4:1501',
               b'1:2:3:4,'*129+b'1:2:3:4',b'1:2:3:4,2:3:4:5:6'):
    compare(path,sample)
assert path(b'-1:2:3:4,0:0:0:0')['120']['path'][0]['x']==0
ready=prefix+b'debug ready session='+session.encode()
logs=native.read_log(ready+b'\n'+raw)
assert logs.control==[ready]
assert list(native.reverse_indices(logs,b'capture'))==[len(logs)-1]
with patch.dict(os.environ,STASI_PYTHON_ONLY='1'):
    native.prepare(print)
    assert not native.lib
print('Route decoding, report order and fallback passed')

# The command bridge must see receipts in their original order.
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace

with TemporaryDirectory() as tmp:
    log=Path(tmp)/'Logs'/'dcs.log'
    log.parent.mkdir()
    reader=SimpleNamespace(path=log)
    action='b'*32
    receipt=prefix+f'debug ack session={session} id={action} result=applied detail=ok'.encode()
    log.write_bytes(ready+b'\n'+raw+receipt+b'\n')
    def check_status():
        debug=debug_bridge.DebugBridge(reader,[],clock=lambda:1)
        debug.session=session
        debug.pending=dict(action='capture',id=action,sent=debug.clock())
        result=debug._status(debug._read(),snapshot={})
        assert result['session']==session and result['last']['result']=='applied'
        return result
    native.lib=dll
    compare(check_status)
print('Host command receipt passed')
