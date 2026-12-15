"""Read-only worker transport and arithmetic regression, no native side effects."""
import pathlib
import subprocess
import sys

exe = pathlib.Path(sys.argv[1]).resolve()
checks = 0

def run(data):
    return subprocess.run([str(exe), '--shadow-stdio'], input=data, capture_output=True, timeout=10)

def check(value):
    global checks
    checks += 1
    if not value:
        raise AssertionError(f'check {checks}')

def valid(rows):
    payload = b''.join(f'STASI1 {verb} {i} {rev} {args}\n'.replace(' \n', '\n').encode('ascii')
                       for i, (verb, rev, args, _) in enumerate(rows, 1))
    result = run(payload)
    check(result.returncode == 0)
    expected = [f'STASI1 OK {verb} {i} {rev} {a} {b}'
                for i, (verb, rev, _, (a,b)) in enumerate(rows, 1)]
    actual = result.stdout.decode('ascii').splitlines()
    check(len(actual)==len(expected))
    for a,b in zip(actual,expected): check(a==b)

rows = [('PING',1,'',(1,0))]
for carry in (0,1,299,598,599):
    for elapsed in range(0,2401,7):
        for rate in (0,1,150,100000):
            periods, rest = divmod(carry+elapsed,600)
            rows.append(('INCOME',42,f'123 {carry} {elapsed} {rate}',(123+periods*rate,rest)))
for count in range(0,22):
    for oil in range(count+1):
        for factories in (0,count-oil):
            rows.append(('POLICY',43,f'{count} {oil} {factories} 100',((count+oil)*100,10 if factories else 0)))
for price in list(range(10000))+[2**64-1]:
    for discount in (0,10):
        rows.append(('PRICE',44,f'{price} {discount}',(max(1,price*(100-discount)//100),0)))
valid(rows)
valid([('PING',99,'',(1,0))]) # replacement worker starts a fresh link
bad = [b'',b'\n',b'STASI1 PING 1 1',b'STASI1 PING 0 1\n',b'STASI1 PING 2 1\n',
       b'STASI1 PING 1 0\n',b'STASI1 PING 01 1\n',b'STASI1 PING +1 1\n',
       b'STASI1 PING 1 1 extra\n',b'STASI1  PING 1 1\n',b'STASI1 PING 1 1 \n',
       b'STASI1 PING 1 1\x00\n',b'STASI2 PING 1 1\n',b'STASI1 WRITE 1 1\n',
       b'STASI1 INCOME 1 1 0 600 0 1\n',b'STASI1 INCOME 1 1 999999999999 599 1 1\n',
       b'STASI1 INCOME 1 1 0 599 18446744073709551615 1\n',
       b'STASI1 POLICY 1 1 1 1 1 100\n',b'STASI1 POLICY 1 1 2 0 0 18446744073709551615\n',
       b'STASI1 PRICE 1 1 100 20\n',b'X'*257+b'\n']
for payload in bad:
    result=run(payload)
    check(result.returncode==(0 if not payload else 3) and not result.stdout)
result=run(b'STASI1 PING 1 1\nSTASI1 PING 1 2\nSTASI1 PING 2 2\n')
check(result.returncode==3 and result.stdout.splitlines()==[b'STASI1 OK PING 1 1 1 0'])
print(f'{checks} shadow worker assertions passed')
