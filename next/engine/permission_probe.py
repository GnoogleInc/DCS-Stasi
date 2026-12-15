"""Local child-pipe diagnostic. Always denies work; not a live permission source."""
from pathlib import Path
import secrets
import struct
import subprocess
from permission_wire import Frame, Receiver, encode


def probe(executable, count=3, *, timeout=5):
    path=Path(executable)
    if not path.is_absolute() or not path.is_file():
        raise ValueError('absolute trusted diagnostic executable required')
    if type(count) is not int or not 1<=count<=16 or type(timeout) not in (int,float) or not 0<timeout<=10:
        raise ValueError('invalid probe bounds')
    key=secrets.token_bytes(32)
    binding=tuple(secrets.randbelow((1<<64)-1)+1 for _ in range(3))
    requests=key+struct.pack('>3QB',*binding,count)
    requests+=b''.join(encode(key,Frame(1,binding,i,i,0,0,0,0)) for i in range(1,count+1))
    # Trusted fixed-output child only. Inherited anonymous pipes, no shell,
    # no key in arguments, files or environment. No live guard dependency.
    reply=subprocess.run([str(path)],input=requests,stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL,timeout=timeout,check=True)
    if len(reply.stdout)!=112*count:
        raise ValueError('incomplete diagnostic response')
    receiver=Receiver(key,binding)
    for i in range(1,count+1):
        frame=receiver.receive(reply.stdout[(i-1)*112:i*112])
        if frame!=Frame(2,binding,i,i,i,1,1,0):
            raise ValueError('invalid or non-denying diagnostic response')
    return count
