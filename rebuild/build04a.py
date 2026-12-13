"""Developer packaging only. Run from the repository root."""
from pathlib import Path
import zipfile,hashlib
p=Path('releases/DCS_Stasi_Foundation_04a.miz')
old=Path(str(p).replace('04a','03h'))
assert hashlib.sha256(old.read_bytes()).hexdigest()=='5bff770b5b1a97816c2c6a49ef0bb59854694040f31aae7faf5589c23347f006'
path='l10n/DEFAULT/foundation.lua'
s=zipfile.ZipFile(old).read(path).decode().replace('03h','04a')
s=s.replace('local function debugAck(id,state,detail)','''local outcomes={}
local function debugAck(id,state,detail)
    if state~="queued" then outcomes[id]=state end''')
s=s.replace('    f.state=state\n    log("debug flight','    f.state=state\n    if state=="complete" or state=="lost" then outcomes[f.id]=state end\n    log("debug flight')
s=s.replace('local outcomes={}', 'local checkpointRequested=false\nlocal outcomes={}')
s=s.replace('outcomes[id]=state end','outcomes[id]=state;checkpointRequested=true end')
s=s.replace('outcomes[f.id]=state end','outcomes[f.id]=state;checkpointRequested=true end')
s=s.replace('local function tick(_,now)',Path('rebuild/checkpoint.lua').read_text(encoding='utf8')+'''
local function tick(_,now)
    if not ready then
        log("resume "..boot)
        return now+2
    end''')
s=s.replace('        if now-lastReport>=15', '        checkpoint(now)\n        if now-lastReport>=15')
s=s.replace('        timer.getTime()-started,event,','        timer.getTime()-started+campaignOffset,event,').replace('local started=timer.getTime()','local campaignOffset=0\nlocal started=timer.getTime()')
s=s.replace('log("ready; native dynamic slots and automatic ramp")','log("resume "..boot)')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p,'w') as out:
 for i in z.infolist():
  data=z.read(i)
  out.writestr(i,s.encode() if i.filename==path else data)
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p) as out:
 assert not out.testzip() and out.namelist()==z.namelist()
 for k in z.namelist():assert out.read(k)==(s.encode() if k==path else z.read(k))
Path(str(p)+'.sha256').write_text(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n')
