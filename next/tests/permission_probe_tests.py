"""Actual C++ child pipe tests, with no external process control."""
from pathlib import Path
import struct
import subprocess
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from permission_probe import probe
from permission_wire import Frame, encode

exe=Path(sys.argv[1]).resolve()
checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

for n in (1,3,16,3): check(probe(exe,n)==n)
key=bytes(range(32));binding=(1,2,3)
header=key+struct.pack('>3QB',*binding,2)
p=encode(key,Frame(1,binding,1,1,0,0,0,0))
q=encode(key,Frame(1,binding,2,2,0,0,0,0))
for raw in (b'',header[:-1],header+p,header+p+q[:-1],header+p+p,
            header+q+p,header+p+q+b'x',header+p+q[:-1]+bytes([q[-1]^1]),
            header+p+encode(key,Frame(1,(1,2,4),2,2,0,0,0,0)),
            header+p+encode(key,Frame(1,binding,2,3,0,0,0,0)),
            header[:-1]+b'\x00',header[:-1]+b'\x11'):
    result=subprocess.run([str(exe)],input=raw,capture_output=True,timeout=5)
    check(result.returncode!=0 and result.stdout==b'')
for n in (0,17,True):
    try: probe(exe,n)
    except ValueError: check(True)
    else: check(False)
print(f'{checks} local diagnostic pipe assertions passed')
