"""Cross-language fixed fixture and authenticated ordered receiver tests."""
from pathlib import Path
import sys
from dataclasses import replace
sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'engine'))
from permission_wire import Frame, Receiver, encode, decode

key = bytes(range(32))
b = (1,2,3)
f = Frame(2,b,1,7,9,11,13,3)
p = encode(key,f)
checks = 0

def check(ok):
    global checks
    checks += 1
    if not ok: raise AssertionError(f'check {checks}')

check(p.hex() == '53545045524d31000203000000000000000000000000000100000000000000020000000000000003000000000000000100000000000000070000000000000009000000000000000b000000000000000dc188912693f976f11c86a7861768d075032fd43f43b70ce9b88fe1a5fd4f0cf0')
check(decode(key,p)==f)
for i in range(len(p)):
    bad=bytearray(p);bad[i]^=1
    check(decode(key,bytes(bad)) is None)
check(decode(key,p[:-1]) is None)
check(decode(key,p+b'x') is None)
check(decode(bytes(32),p) is None)
r=Receiver(key,b)
check(r.receive(p)==f)
check(r.receive(p) is None and r.fenced)
check(r.receive(encode(key,replace(f,transport=2))) is None)
r=Receiver(key,b)
check(r.receive(encode(key,replace(f,transport=2))) is None and r.fenced)
q=Frame(1,b,1,1,0,0,0,0)
check(Receiver(key,b,guard_side=True).receive(encode(key,q))==q)
check(Receiver(key,b).receive(encode(key,q)) is None)
check(Receiver(key,(1,2,4),guard_side=True).receive(encode(key,q)) is None)
r=Receiver(key,b)
restrict=Frame(3,b,1,0,0,2,3,0)
stop=Frame(4,b,2,0,0,0,0,0)
check(r.receive(encode(key,restrict))==restrict)
check(r.receive(encode(key,stop))==stop and r.fenced)
check(r.receive(encode(key,replace(f,transport=3))) is None)
for bad in (replace(f,classes=2),replace(f,power=0),replace(f,kind=1),replace(f,transport=True),replace(f,binding=(1,2,0))):
    try: encode(key,bad)
    except ValueError: check(True)
    else: check(False)
print(f'{checks} Python permission wire assertions passed')
