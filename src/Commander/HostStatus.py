"""Read DCS log for health and flight diagnostics only."""
import os,re,time,threading


message='Waiting for DCS log.'
stage="No startup marker yet"
registered=False
lastReport=None
def health():
    if lastReport and time.monotonic()-lastReport[0]<35:
        return lastReport[1]
    return None
import json
detail='No bridge or flight marker yet'
class Reader:
    def __init__(self,profile):
        self.profile=profile
        self.log=profile/'Logs'/'dcs.log'
        self.pos=0
        self.buffer=b''
        self.identity=None
    def poll(self):
        global message,lastReport,stage,registered,detail
        try:
            with self.log.open('rb') as f:
                st=os.fstat(f.fileno())
                if st.st_size<self.pos or self.identity!=st.st_ino:
                    self.pos=max(0,st.st_size-16*1024*1024)
                    self.identity=st.st_ino
                    self.buffer=b''
                    detail='No bridge or flight marker yet'
                    registered=False
                    stage="No startup marker yet"
                    lastReport=None
                    message='DCS log detected. Host the bundled mission and unpause.'
                    self.initial_end=st.st_size
                start=self.pos-len(self.buffer)
                f.seek(self.pos)
                chunk=f.read(4*1024*1024)
                self.pos=f.tell()
        except OSError:
            message='No readable dcs.log in the selected profile. Check the profile in the launcher.'
            return
        lines=(self.buffer+chunk).split(b'\n')
        self.buffer=lines.pop()[-65536:]
        for line in lines:
            start+=len(line)+1
            if b'[AS31I]' in line:
                detail=line.split(b'[AS31I]',1)[1].strip().decode(errors='replace')
                registered=True
            if b'[AS30]' in line:
                tail=line.split(b'[AS30]',1)[1].strip()
                for name in ('Campaign script loaded','Waiting for unpause','Checking templates','Preparing zones','Updating map','Preparing warehouses','Starting fleet and economy','Startup failed','Startup complete'):
                    if tail.startswith(name.encode()):stage=name
            if b'AS30LIVE|' in line:
                m=re.search(rb'AS30LIVE\|([0-9]{1,12})\|([0-9]{1,15})\|([0-9]{1,5})\|([0-9]{1,5})',line)
                if m and start>self.initial_end and time.time()-st.st_mtime<35:
                    sec,cash,owned,ramp=map(int,m.groups())
                    lastReport=(time.monotonic(),dict(seconds=sec,cash=cash,owned=owned,ramp=ramp))
                continue

def monitor(profile):
    def run():
        global message
        reader=Reader(profile)
        while True:
            try:reader.poll()
            except Exception as e:message='Log reader failed. '+str(e)[:150]
            time.sleep(0.25)
    threading.Thread(target=run,daemon=True).start()
