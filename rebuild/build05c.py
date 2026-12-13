"""Add verified parking overflow receipts to the immutable 05b mission."""
from pathlib import Path
import hashlib,zipfile
old=Path('releases/DCS_Stasi_Foundation_05b.miz')
assert hashlib.sha256(old.read_bytes()).hexdigest()=='f59ff1ede3034f52324e562ca3024dbad3050b0b381038222367d19f29a8bb03'
out=Path(str(old).replace('05b','05c'))
path='l10n/DEFAULT/foundation.lua'
with zipfile.ZipFile(old) as z:
    s=z.read(path).decode().replace('05b','05c')
def change(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
change('local compactEnabled=true','''-- Only the host log watcher can corroborate a parking refusal.
function StasiDebug.noParking(session,id,attempt)
    if session~=debugSession then return "stale" end
    for _,f in pairs(debugFlights) do
        if f.id==id and f.attempt==attempt and f.missing and f.eligible and
           not f.finished and not f.destroyed and f.state=="landed_rechecking" then
            f.noParking=true
            return "confirmed"
        end
    end
    return "stale"
end
local function parkingTrace(f,phase)
    log("parking "..debugSession.." "..f.id.." "..f.attempt.." "..f.kind.." "..phase)
end
local compactEnabled=true''')
change('if touch then f.touched=true else f.landed=true end','''if touch then f.touched=true
                elseif not f.landed then
                    f.landed=true
                    if f.unitId and f.cargo and type(e.time)=="number" then
                        f.attempt=(f.attempt or 0)+1
                        f.landTime=e.time
                        parkingTrace(f,"land")
                    end
                end''')
change('                    f.stopped=nil;f.zeroSince=nil','''                    if not f.missing and f.landTime and not f.zeroSince and
                       now>=f.landTime and now-f.landTime<=30 and f.landed then
                        f.eligible=true
                        parkingTrace(f,"missing")
                    end
                    f.stopped=nil;f.zeroSince=nil''')
change('                f.missing=nil','''                if f.missing then
                    f.eligible=nil;f.noParking=nil;f.landTime=nil
                end
                f.missing=nil''')
change('f.landed=nil;f.touched=nil;transition(f,"inbound")','f.landTime=nil;f.landed=nil;f.touched=nil;transition(f,"inbound")')
change('                    f.zeroSince=f.zeroSince or now','                    f.landTime=nil\n                    f.zeroSince=f.zeroSince or now')
change('                        log("arrival missing after Rayak landing for 60s, check DCS parking warnings "..f.name)','''                        if f.noParking and f.eligible and f.cargo and not f.checked then
                            if busy or not safe then return end
                            f.finished=true
                            log("Rayak parking fallback unloading "..f.id)
                            local credited=depot.deliver(b,f,now)
                            flightReport(f,credited and "complete" or "review")
                            busy=true
                            return
                        end
                        log("arrival missing after Rayak landing for 60s, check DCS parking warnings "..f.name)''')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out,'w') as w:
    for i in z.infolist():
        w.writestr(i,s.encode() if i.filename==path else z.read(i))
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out) as w:
    assert not w.testzip() and z.namelist()==w.namelist()
    for k in z.namelist(): assert w.read(k)==(s.encode() if k==path else z.read(k))
Path(str(out)+'.sha256').write_text(hashlib.sha256(out.read_bytes()).hexdigest()+'  '+out.name+'\n')
