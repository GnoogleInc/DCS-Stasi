"""Use the 05b physical tracker without the 05c parking-warning dependency."""
from pathlib import Path
import hashlib,zipfile
old=Path('releases/DCS_Stasi_Foundation_05b.miz')
assert hashlib.sha256(old.read_bytes()).hexdigest()=='f59ff1ede3034f52324e562ca3024dbad3050b0b381038222367d19f29a8bb03'
out=Path(str(old).replace('05b','05d'))
path='l10n/DEFAULT/foundation.lua'
with zipfile.ZipFile(old) as z:
    s=z.read(path).decode().replace('05b','05d')
def change(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
change('local function debugAck(id,state,detail)','local paid={}\nlocal function debugAck(id,state,detail)\n    local order=paid[id]\n    if order and (state=="rejected" or state=="review") then\n        order.reason=detail;state="applied";detail="cargo guaranteed without transport"\n    end')
change('StasiDebug={}',Path('rebuild/guarantee05.lua').read_text()+'\nStasiDebug={}')
change('    debugAck(id,"queued"', '    if cargo then promise(debugQueue[#debugQueue],timer.getTime()) end\n    debugAck(id,"queued"')
change('    f.state=state\n    if state=="complete"', '''    f.state=state
    local order=paid[f.id]
    if order then
        if order.done then return end
        if state=="lost" or state=="review" or state=="uncertain_spawn" or state=="complete" then
            order.reason=state
            return
        end
    end
    if state=="complete"''')
change('    debugFlights[name]=f','''    debugFlights[name]=f
    if paid[q.id] then paid[q.id].flight=f end''')
change('    return true,"supplier dispatched; no stock credit"','    return true,q.cargo and "supplier dispatched; cargo guaranteed" or "supplier dispatched; no stock credit"')
change('local function debugPoll(b,now,safe,busy)','local function trackFlight(b,now,safe,busy)')
change('                        local credited=depot.deliver(b,f,now)','                        local credited=paid[f.id] or depot.deliver(b,f,now)')
change('world.addEventHandler({onEvent=function(_,e)\n    local touch=', '''local function debugPoll(b,now,safe,busy)
    local active=trackFlight(b,now,safe,busy)
    for _,order in pairs(paid) do
        if not order.done then
            local f=order.flight
            local reason=order.reason
            if f and f.landed then reason="landed"
            elseif f and f.missing and now-f.missing>=60 then reason="missing"
            elseif now>=order.due then reason="timeout" end
            if reason and ((safe and not busy) or now>=order.due) then
                for i=#debugQueue,1,-1 do
                    if debugQueue[i].id==order.id then
                        table.remove(debugQueue,i)
                        debugAck(order.id,"applied","cargo guaranteed without transport")
                    end
                end
                settle(b,order,now,reason,safe and not busy)
                return true
            end
        end
    end
    return active
end
world.addEventHandler({onEvent=function(_,e)
    local touch=''')
change('        outcomes[id]="restart"', '        promise(debugQueue[1],timer.getTime())\n        outcomes[id]="restart"')
change('arrival missing after Rayak landing for 60s, check DCS parking warnings','transport missing 60s after landing')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out,'w') as w:
    for i in z.infolist():
        w.writestr(i,s.encode() if i.filename==path else z.read(i))
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out) as w:
    assert not w.testzip() and z.namelist()==w.namelist()
    for k in z.namelist(): assert w.read(k)==(s.encode() if k==path else z.read(k))
Path(str(out)+'.sha256').write_text(hashlib.sha256(out.read_bytes()).hexdigest()+'  '+out.name+'\n')
