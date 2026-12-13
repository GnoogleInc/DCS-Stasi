"""Build the parking fix from the immutable 05a release."""
from pathlib import Path
import hashlib,zipfile
old=Path('releases/DCS_Stasi_Foundation_05a.miz')
assert hashlib.sha256(old.read_bytes()).hexdigest()=='df9d33f0aa5c5e35efed6724aa060309792f9280d26c9dcbd50ead13f7129e47'
out=Path(str(old).replace('05a','05b'))
path='l10n/DEFAULT/foundation.lua'
with zipfile.ZipFile(old) as z:
    s=z.read(path).decode().replace('05a','05b')
def change(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
change('local compactEnabled=true',Path('rebuild/arrival05.lua').read_text()+'\nlocal compactEnabled=true')
start=s.index('                local parked=false',s.index('local compactEnabled=true'))
end=s.index('                    if f.state~="parked"',start)
change(s[start:end],'''                local stand,point,why
                if f.landed and not airborne then
                    stand,point,why=arrivalStand(b,u,f)
                    if why~=f.groundReason then
                        f.groundReason=why
                        log(string.format("arrival %s %s x=%.1f z=%.1f",f.name,why,point.x,point.z))
                    end
                end
                if stand then
                    if not f.stopped or stand~=f.standId or distance(point,f.anchor)>2^2 then
                        f.stopped=now;f.standId=stand;f.anchor=point
                    end
''')
change('                    f.missing=f.missing or now','''                    if not f.missing then log("arrival missing without Stasi retirement "..f.name.." last="..tostring(f.groundReason or f.state)) end
                    f.missing=f.missing or now''')
change('if death then f.destroyed=true;return end','''if death then
                log("arrival event "..e.id.." "..f.name.." last="..tostring(f.groundReason or f.state))
                if e.id==E.S_EVENT_DEAD and (f.landed or f.touched) and not f.destroyed then
                    f.finished=true;flightReport(f,"review")
                else f.destroyed=true end
                return
            end''')
change('if now-f.zeroSince>=6 then f.finished=true;flightReport(f,"lost")','if now-f.zeroSince>=6 then f.finished=true;flightReport(f,(f.landed or f.touched) and "review" or "lost")')
change('if not busy and not rampDisabled and now>=nextRamp then','if not busy and not rampDisabled and now>=nextRamp and not arrivalActive() then')
change('    local q=table.remove(debugQueue,1)','''    if debugQueue[1].action=="supplier" then
        local ok,ready,why=pcall(prepareArrival,b,now)
        if not ok or ready==false then
            local rejected=table.remove(debugQueue,1)
            debugAck(rejected.id,"rejected",ok and why or "parking check failed")
            if not ok then warn("arrival preflight "..tostring(ready)) end
            return true
        end
        if not ready then return true end
    end
    local q=table.remove(debugQueue,1)''')
change('                    if now-f.missing>=60 then','''                    if f.landed and now-f.missing>=60 then
                        log("arrival missing after Rayak landing for 60s, check DCS parking warnings "..f.name)
                        f.finished=true;flightReport(f,"review");return
                    end
                    if now-f.missing>=60 then''')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out,'w') as w:
    for i in z.infolist():
        w.writestr(i,s.encode() if i.filename==path else z.read(i))
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out) as w:
    assert not w.testzip() and z.namelist()==w.namelist()
    for k in z.namelist(): assert w.read(k)==(s.encode() if k==path else z.read(k))
Path(str(out)+'.sha256').write_text(hashlib.sha256(out.read_bytes()).hexdigest()+'  '+out.name+'\n')
