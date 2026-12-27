"""Exercise the actual host bridge with both native and fallback implementations."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
from types import SimpleNamespace
import random
import sys
import tempfile
from unittest.mock import patch

sys.path.insert(0,'rebuild')
import campaign04 as campaign
import commander03 as commander
import commander_map
import dedicated_host
import debug_bridge
import territory06
import native_campaign as native
import release

native.prepare(print)
dll=native.lib
assert dll and dll.campaign_abi()==3
prefix=release.prefix()
sid='a'*32


def fails(exc,action,*args):
    try:
        action(*args)
    except exc:
        return
    raise AssertionError('Invalid input was accepted')


def check_host():
    status=native.HostStatus(False)
    assert status.update([],False,0)=='waiting for DCS'
    assert status.update([],False,35)=='waiting for DCS'
    assert status.update([('dcs_updater.exe','10')],False,40)=='updating'
    assert status.update([('dcs_server.exe','11')],False,50)=='running'
    assert status.update([],False,55)=='waiting for DCS'
    assert status.update(None,False,85)=='unknown'
    assert status.update([],True,106)=='waiting for DCS'
    assert status.update([],False,120)=='waiting for DCS'
    assert status.update([],False,149.999)=='waiting for DCS'
    assert status.update([],False,150)=='stopped'
    startup=native.HostStatus(True)
    assert startup.update([],False,0)=='waiting for DCS'
    assert startup.update([],False,30)=='stopped'


def check_save(root):
    path=root/'checkpoint with spaces Ł.json'
    values=[bytes([i])*(32768+i) for i in range(12)]
    campaign.atomic(path,b'')
    assert native.read_checkpoint(path,1)==b''
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda b:campaign.atomic(path,b),values))
    old=path.read_bytes()
    assert old in values
    assert native.read_checkpoint(path,len(old))==old
    fails(ValueError,native.read_checkpoint,path,len(old)-1)
    with patch('os.replace',side_effect=OSError('locked')):
        fails(OSError,campaign.atomic,path,b'bad')
    if native.lib:
        with patch.object(native.lib,'write_verified',return_value=0):
            fails(OSError,campaign.atomic,path,b'bad')
    assert path.read_bytes()==old and not list(root.glob('*.tmp'))
    data={'fleet':'Łódź','b':{'nested':[None,False,True,'\\']}}
    old_wire=campaign.encode(dict(data=data,sha256=hashlib.sha256(campaign.encode(data)).hexdigest()))
    assert campaign.envelope_bytes(data)==old_wire
    envelope=json.loads(old_wire)
    envelope['data']['fleet']='changed'
    fails(ValueError,campaign.unpack,envelope)
    raw='a;b;c;d;e;f;g;h;i'
    c=native.Checkpoint()
    c.add(1,1,'discard')
    c.add(2,2,raw[9:])
    c.add(1,1,'late')
    assert c.finish(1,1,'00000000') is None
    c.add(2,1,'old')
    c.add(2,1,raw[:9])
    assert c.finish(2,2,campaign.checksum(raw))==raw
    for bad in (0,1498):
        fails(ValueError,c.add,3,bad,'x')
    fails(ValueError,c.add,3,1,'x'*701)
    for part,count,digest in [(raw,2,campaign.checksum(raw)),(raw,1,'00000000'),('x',1,campaign.checksum('x'))]:
        c.add(3,1,part)
        fails(ValueError,c.finish,3,count,digest)
    huge=';'*9+'Z'*(1497*700-9)
    for i in reversed(range(1497)):
        c.add(4,i+1,huge[i*700:i*700+700])
    assert c.finish(4,1497,campaign.checksum(huge))==huge
    log=root/'dcs.log'
    profile=root/'profile'
    bridge=profile/'StasiDebug'
    bridge.mkdir(parents=True)
    host=campaign.Campaign(SimpleNamespace(profile=profile,root=bridge,reader=SimpleNamespace(path=log)))
    host.session=sid
    host.waiting='b'*32
    commits=[]
    host.commit=lambda seconds,wire:commits.append((seconds,wire))
    start=prefix+f'save {sid} '.encode()
    def rows(seq):
        return (start+f'{seq} 1 {raw}!\n'.encode()+
                b'INFO SCRIPTING: '+start+f'{seq} end 1 42 {campaign.checksum(raw)} {host.waiting}\r\n'.encode())
    log.write_bytes(b'noise\n'+b'private '+start+b'100 1 bogus!\n'+rows(1)[:-1])
    host.poll()
    assert not commits and host.waiting
    with log.open('ab') as f:
        f.write(b'\n'+rows(1))
    host.poll()
    assert commits==[(42,raw)] and host.confirmed=='b'*32 and not host.waiting
    log.rename(root/'previous.log')
    log.write_bytes(rows(2))
    host.poll()
    assert commits==[(42,raw)]*2
    mission=root/'Syria.miz'
    mission.write_bytes(b'example')
    dedicated_host.prepare(profile,mission,'127.0.0.1',password='local-test')
    settings=profile/'Config/serverSettings.lua'
    previous=settings.read_bytes()
    dedicated_host.prepare(profile,mission,'127.0.0.1',password='local-test-2')
    assert settings.with_name('serverSettings.stasi.previous.lua').read_bytes()==previous


def check_map():
    rng=random.Random(96)
    line=prefix+b'elapsed=3.25 heartbeat Rayak | stock=A-10A:2,Su-25T:4 | occupied=3 | parked=1 | held=0 | lost=1\r\n'
    for candidate in [line,line[:-1],line.replace(b'A-10A',b'Su-25T'),line.replace(b'parked=1',b'parked=7'),
                      line.replace(b'3.25',b'000000003.251234567'),line.replace(b'heartbeat',b'status'),
                      line.replace(b'4 |',b'10001 |'),line.replace(prefix,b'[other] ')]:
        raw=b'noise\n'+line+b'INFO '+candidate
        with patch.object(native,'lib',None):
            expected=commander.parse_tail(raw)
        assert commander.parse_tail(raw)==expected
    for _ in range(150):
        mutated=bytearray(line)
        mutated[rng.randrange(len(line))]=rng.randrange(128)
        raw=line+bytes(mutated)
        with patch.object(native,'lib',None):
            expected=commander.parse_tail(raw)
        assert commander.parse_tail(raw)==expected
    for jobs in (b'1:ground:pending:12:4|2:air:landing:-8:0',b'0:air:missing:-1000000:1000000',
                 b'1:air:moving:1000001:2',b'1:air:moving:1:2|',b'none',b'1:air:unknown:1:0'):
        raw=prefix+b'blue journeys '+sid.encode()+b' 50 '+jobs+b'\n'
        with patch.object(native,'lib',None):
            expected=commander_map.journeys(sid,50,native.read_log(raw))
        assert commander_map.journeys(sid,50,native.read_log(raw))==expected
    bridge=debug_bridge.DebugBridge
    site=next(s for s in territory06.SITES if s['kind']=='airbase')
    x,z=int(site['x']),int(site['z'])
    marker=prefix+f"airbase layout {sid} {site['id']} ".encode()
    for layout in (f'r:{x}:{z}:2000:3000:40|p:{x}:{z}',f'r:{x}:{z}:10001:3000:40',
                   f'p:{x+16000}:{z}',f'p:{x}:{z}|'*300+f'p:{x}:{z}','broken'):
        lines=[marker+layout.encode()]
        with patch.object(native,'lib',None):
            expected=bridge.airbase_layouts(None,sid,lines)
        assert bridge.airbase_layouts(None,sid,lines)==expected
    for points in ['1:2:3,2:4:5,3:6:7','1:1000001:2','17:1:2','none','1::2']:
        lines=[prefix+f'deploy zone {sid} 42 1 131 2 {points} 2:3,4:5,6:7'.encode(),
               prefix+f'deploy zones {sid} 42 1'.encode()]
        with patch.object(native,'lib',None):
            expected=bridge.deploy_zones(None,sid,lines)
        assert bridge.deploy_zones(None,sid,lines)==expected
    raw=(commander_map.ALPHABET*4)[:224]
    assert native.terrain_row(raw)==[i%64 for i in range(224)]
    fails(ValueError,native.terrain_row,b'?'*224)


for selected in (dll,None):
    with patch.object(native,'lib',selected),tempfile.TemporaryDirectory() as tmp:
        check_host()
        check_save(Path(tmp))
check_map()
print('Host lifecycle, checkpoint assembly, atomic failure recovery, log rotation and Commander parity passed')

# Validate the Win32 bridge contract without launching an actual simulator.
import ctypes as ct
import subprocess

class WindowsStub:
    def __init__(self):
        self.closed=[]
    def launch_dcs(self,exe,line,directory,handle,pid):
        assert exe==command[0] and directory==str(folder)
        assert line.value==subprocess.list2cmdline(command)
        ct.cast(handle,ct.POINTER(ct.c_void_p))[0]=123456
        ct.cast(pid,ct.POINTER(ct.c_uint32))[0]=789
        return 0
    def dcs_alive(self,handle):
        return self.alive
    def release_dcs(self,handle):
        self.closed.append(handle.value)
    def dcs_processes(self,output,capacity):
        output[:4]=[1,23,2,45]
        return 2

stub=WindowsStub()
folder=Path('DCS World Server/bin').resolve()
with patch.object(native,'lib',stub):
    assert native.processes()==[('dcs_server.exe','23'),('dcs_updater.exe','45')]
    for command in ([str(folder/'DCS.exe')],dedicated_host.command(folder/'DCS_server.exe','DCS.Stasi')):
        child=native.DcsChild(command,str(folder))
        assert child.pid==789
        for stub.alive in (-1,1,0):
            assert child.poll()==(None if stub.alive else 0)
        child.close()
        child.close()
    assert stub.closed==[123456,123456]
print('Mock Windows host arguments, process states and handle cleanup passed')
