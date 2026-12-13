"""Three independent inbound cargo flights and native return routes."""
from pathlib import Path
import hashlib,zipfile
old=Path('releases/DCS_Stasi_Foundation_05d.miz')
assert hashlib.sha256(old.read_bytes()).hexdigest()=='da6ecdea9cc9fe8bcd3a23a50f15d2886747a65d84fb5a1fe55eef13a829c7e8'
out=Path(str(old).replace('05d','05e'))
path='l10n/DEFAULT/foundation.lua'
with zipfile.ZipFile(old) as z:
    s=z.read(path).decode().replace('05d','05e')
def change(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
change('StasiDebug={}', '''local function supplierSlot()
    local used={}
    for _,f in pairs(debugFlights) do
        if not f.finished and f.slot then used[f.slot]=true end
    end
    for i=1,3 do if not used[i] then return i end end
end
StasiDebug={}''')
change('        cargo=depot.parse(manifest,kind)','''        local pending=0
        for _,o in pairs(paid) do if not o.done then pending=pending+1 end end
        if pending>=3 then debugAck(id,"rejected","three pending deliveries");return "limit" end
        cargo=depot.parse(manifest,kind)''')
change('''    for _,f in pairs(debugFlights) do
        if not f.finished then return false,"one supplier at a time" end
    end''','''    if not supplierSlot() then return false,"three transports active" end''')
change('    for _,f in pairs(debugFlights) do if not f.finished then return false,"one debug supplier at a time" end end','''    local slot=supplierSlot()
    if not slot then return false,"three transports active" end''')
change('    local start=coord.LLtoLO(33.90,35.30,3800)','''    local origin=coord.LLtoLO(33.90+(slot-1)*0.04,35.30,3800+(slot-1)*400)
    local start=origin''')
change('    log("supplier approach "','''    if q.cargo then
        stop.type="LandReFuAr";stop.action="LandingReFuAr";stop.timeReFuAr=2
        route[#route+1]=flightPoint(origin)
    end
    log("supplier approach "''')
change('    debugFlights[name]=f','''    f.slot=slot
    if q.cargo then f.origin=origin end
    debugFlights[name]=f''')
change('    f.state=state\n    local order=paid[f.id]', '''    f.state=state
    if f.slot then log("transport "..debugSession.." "..f.id.." "..f.kind.." "..state) end
    local order=paid[f.id]''')
change('                local stand,point,why','''                if f.origin and f.landed and airborne then
                    f.stopped=nil
                    transition(f,"outbound")
                    if safe and not busy and distance(f.resumePoint,f.origin)<10000^2 then
                        f.retireAt=now;flightReport(f,"retiring")
                        busy=true
                        log("supplier offshore retirement "..f.id)
                        g:destroy()
                    end
                    return
                end
                local stand,point,why''')
change('if now-f.stopped>=20 and safe and not busy then','if now-f.stopped>=(f.origin and 600 or 20) and safe and not busy then')
change('if f.landed and now-f.missing>=60 then','if (f.landed or f.origin) and now-f.missing>=60 then')
change('transport missing 60s after landing','transport missing 60s')
change('local stands,flight,weather={}, "", ""','local stands,flight,weather={}, {}, ""')
change('flight=string.format("%s:%.0f','flight[#flight+1]=string.format("%s:%.0f')
change('..";"..flight..";"..weather','..";"..table.concat(flight,"|")..";"..weather')
a=s.index('    if flight~="none" then')
b=s.index('    depot.desired=supplies',a)
change(s[a:b],'''    if flight~="none" then
        local queue,byId,cargoes={},{},{}
        for raw in manifest:gmatch("[^|]+") do cargoes[#cargoes+1]=raw end
        for row in flight:gmatch("[^|]+") do
            local id,kind=row:match("^(%x+):([%w%-]+)$")
            if not id or #id~=32 or byId[id] or #queue>=3 or
               (kind~="C-130" and kind~="IL-76MD") then return "invalid" end
            local cargo=depot.parse(cargoes[#queue+1] or "",kind)
            if not cargo then return "invalid" end
            local q={id=id,kind=kind,action="supplier",quantity=1,cargo=cargo}
            queue[#queue+1]=q;byId[id]=q
        end
        if #queue==0 or #queue~=#cargoes then return "invalid" end
        if position~="none" then
            for item in position:gmatch("[^|]+") do
                local token,x,y,z,speed=item:match("^(%x+):(%-?%d+):(%d+):(%-?%d+):(%d+)$")
                local q=byId[token]
                if not q or q.resumePoint then return "invalid" end
                q.resumePoint={x=tonumber(x),y=tonumber(y),z=tonumber(z),speed=tonumber(speed)}
            end
        end
        for i,q in ipairs(queue) do
            debugQueue[i]=q;debugSeen[q.id]=true
            promise(q,timer.getTime())
            outcomes[q.id]="restart"
        end
    end
''')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out,'w') as w:
    for i in z.infolist():
        w.writestr(i,s.encode() if i.filename==path else z.read(i))
with zipfile.ZipFile(old) as z,zipfile.ZipFile(out) as w:
    assert not w.testzip() and z.namelist()==w.namelist()
    for k in z.namelist(): assert w.read(k)==(s.encode() if k==path else z.read(k))
Path(str(out)+'.sha256').write_text(hashlib.sha256(out.read_bytes()).hexdigest()+'  '+out.name+'\n')
