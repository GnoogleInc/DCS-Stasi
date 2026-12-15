"""Exercise real host startup methods with temporary files and simulated sharing failures."""
import ast
import json
import logging
from pathlib import Path
import re
import secrets
import tempfile
from threading import RLock
from types import SimpleNamespace as NS
import zlib

ROOT=Path(__file__).resolve().parents[2]
methods={'begin','cleanup_restore','line','watch_loop'}
source=ast.parse((ROOT/'rebuild/campaign04.py').read_text(encoding='utf8'))
cls=next(n for n in source.body if isinstance(n,ast.ClassDef) and n.name=='Campaign')
cls.bases=[]
cls.body=[n for n in cls.body if isinstance(n,ast.FunctionDef) and n.name in methods]
assert {n.name for n in cls.body}==methods

writes=[]
fail_manifest=False

def atomic(path,data):
    writes.append(path.name)
    if fail_manifest and path.name=='enemy-aircraft.txt':
        raise PermissionError('fixture sharing violation')
    path.write_bytes(data)

ns=dict(logging=logging,re=re,secrets=secrets,ID=re.compile('[a-f0-9]{32}'),CONFIG={},
        release=NS(prefix=lambda:b'[STASI-fixture] '),atomic=atomic,
        encode=lambda d:json.dumps(d).encode(),checksum=lambda s:'%08x'%zlib.adler32(s.encode()),
        territory06=NS(initial=lambda d:{'131':'blue'},loss_wire=lambda d:'none',capture_wire=lambda d:'none'),
        supply06=NS(initial=lambda d:{},construction_credit=lambda *a:0),
        ground06=NS(validate=lambda *a:[],wire=lambda d:'none'),
        economy05=NS(initial=lambda *a:{'carry':0}),enemy06=NS(initial=lambda *a:{},summary=lambda *a:{}),
        inventory05=NS(restore=lambda d:('none','none')),world04=NS(wire=lambda d:['none','none']),
        transport07=NS(wire=lambda d:'none'),inventory_view=lambda d:{'airbaseAmmo':{}},
        enemy07=NS(manifest=lambda s,*a,**k:(s+'|none').encode()))
exec(compile(ast.Module(body=[cls],type_ignores=[]),'campaign04.py','exec'),ns)

class Packet:
    def __init__(self,path): self.path=path;self.name=path.name;self.locked=False
    def write_bytes(self,data): return self.path.write_bytes(data)
    def exists(self): return self.path.exists()
    def unlink(self,**kw):
        if self.locked: raise PermissionError('fixture sharing violation')
        self.path.unlink(**kw)

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

with tempfile.TemporaryDirectory() as d:
    root=Path(d)
    c=ns['Campaign']()
    c.b=NS(root=root,lock=RLock());c.guard=RLock();c.packet=Packet(root/'restore.txt')
    c.defeat_file=root/'defeat.txt';c.ground_budget=root/'ground-budget.txt';c.enemy_manifest=root/'enemy-aircraft.txt'
    c.session=c.boot=None;c.loaded=False;c.waiting=None;c.message='waiting'
    c.activate=lambda:setattr(c,'loaded',False)
    c.load=lambda:dict(seconds=0,fleet='new',orders=[])
    c.read_enemy_settings=lambda:{};c.accept_world=lambda tag:True
    c.poll=lambda:None;c.refresh_world=lambda:None
    stop=NS(wait=lambda seconds:True)
    def line(s): c.line(('[STASI-fixture] '+s).encode())
    boot='a'*32
    fail_manifest=True
    try: line('resume '+boot+' test')
    except PermissionError: check(True)
    else: check(False)
    check(not c.packet.exists() and c.session is None and c.boot is None and not c.loaded)
    check(writes==['enemy-aircraft.txt'])
    fail_manifest=False;writes.clear();line('resume '+boot+' test')
    check(writes==['enemy-aircraft.txt','market-'+c.session+'.json','restore.txt'])
    check(c.packet.path.read_bytes().split(b';')[:2]==[boot.encode(),c.session.encode()])
    check(c.enemy_manifest.read_bytes()==(c.session+'|none').encode())
    check(c.boot==boot and not c.loaded)
    line('restored '+'f'*32+' seconds=0');check(not c.loaded and c.packet.exists())
    c.watch_loop(stop);check(c.packet.exists())
    c.packet.locked=True;line('restored '+c.session+' seconds=0')
    check(c.loaded and c.packet.exists() and 'waiting for restore file cleanup' in c.message)
    line('startup report '+c.session+' ready abc');check((root/'startup-report.txt').read_text()==c.session+'|ready|abc')
    c.watch_loop(stop);check(c.loaded and c.packet.exists())
    c.packet.locked=False;c.watch_loop(stop);check(c.loaded and not c.packet.exists())
    check('autosave every 60s' in c.message)
    old=c.session;line('resume '+'b'*32+' test');check(c.session!=old and not c.loaded and c.packet.exists())
    line('restored '+old+' seconds=0');c.watch_loop(stop);check(not c.loaded and c.packet.exists())
    line('restored '+c.session+' seconds=0');check(c.loaded and not c.packet.exists())
print(f'{checks} restore startup assertions passed')
