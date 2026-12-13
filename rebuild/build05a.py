"""Build the playable mission using only the verified 04c template."""
from pathlib import Path
import zipfile,hashlib,json
p=Path('releases/DCS_Stasi_Foundation_05a.miz')
old=Path(str(p).replace('05a','04c'))
assert hashlib.sha256(old.read_bytes()).hexdigest()=='0ca9b6737670e5b847bc61689c5f685bfd9fb932ee051c9b2e1c45a6e0cd3a33'
path='l10n/DEFAULT/foundation.lua'
s=zipfile.ZipFile(old).read(path).decode().replace('04c','05a')
catalog=json.loads(Path('src/Commander/CampaignDefaults.json').read_text())['catalog']
def fields(k):
    return '{'+','.join(json.dumps(catalog[i][k]) for i in ('aim120','aim9x','gbu12','mk82'))+'}'
depot=Path('rebuild/depot05.lua').read_text().replace('__ITEMS__',fields('item')).replace('__MASSES__',fields('mass'))
def change(a,b):
    global s
    assert s.count(a)==1,a
    s=s.replace(a,b)
change('StasiDebug={}',depot+'\nStasiDebug={}')
change('function StasiDebug.submit(session,id,action,kind,quantity)','function StasiDebug.submit(session,id,action,kind,quantity,manifest)')
change('    if debugTotal>=500', '''    local cargo=nil
    if manifest and manifest~="" then
        if action~="supplier" then return "invalid" end
        cargo=depot.parse(manifest,kind)
        if not cargo then return "invalid" end
        if not depot.ready or depot.blocked then debugAck(id,"rejected","warehouse unavailable");return "limit" end
    end
    if debugTotal>=500''')
change('action=action,kind=kind,quantity=quantity}', 'action=action,kind=kind,quantity=quantity,cargo=cargo}')
change('local f={id=q.id,kind=q.kind,name=name','local f={id=q.id,kind=q.kind,cargo=q.cargo,name=name')
change('if state=="complete" or state=="lost" then','if state=="complete" or state=="lost" or state=="review" then')
change('if not u or not u:isExist() then f.finished=true;flightReport(f,"complete")','''if not u or not u:isExist() then
                        if busy or not safe then return end
                        f.finished=true
                        local credited=depot.deliver(b,f,now)
                        flightReport(f,credited and "complete" or "review")
                        busy=true''')
change('local function startSupplier(b,q,now)', 'local compactEnabled=true\nlocal function startSupplier(b,q,now)')
change('missionCommands.addCommandForCoalition(BLUE,"Stasi | Shared fleet"', '''missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle supplier approach",nil,function()
    compactEnabled=not compactEnabled
    trigger.action.outTextForCoalition(BLUE,"Next supplier approach: "..(compactEnabled and "Compact" or "Standard"),10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Shared fleet"''')
change('    local name="STASI-DEBUG-SUPPLY-"..debugFlightSerial','''    -- Compact game approach. DCS chooses runway, final circuit and touchdown.
    local compact=false
    if compactEnabled and length>20000 then
        local gate={x=bp.x-16000*dx/length,z=bp.z-16000*dz/length}
        local terrain=land.getHeight({x=gate.x,y=gate.z})
        gate.y=math.max(bp.y+1700,terrain+1100)
        if gate.y<=start.y and gate.y<=bp.y+2400 then
            approach=gate;compact=true
        end
    end
    local name="STASI-DEBUG-SUPPLY-"..debugFlightSerial''')
change('    local f={id=q.id,kind=q.kind,cargo=q.cargo,name=name','''    local gate=flightPoint(approach)
    if compact then gate.speed=125 end
    local route=(compact or length>32000) and {first,gate,stop} or {first,stop}
    log("supplier approach "..(compact and "compact" or "standard"))
    local f={id=q.id,kind=q.kind,cargo=q.cargo,name=name''')
change('points=length>32000 and {first,flightPoint(approach),stop} or {first,stop}','points=route')
change('rows,flight,stands,position,hash','rows,flight,stands,position,inventory,manifest,hash')
change('([^;]+);(%x+)$','([^;]+);([^;]+);([^;]+);(%x+)$')
change('    local restored=Fleet.new()', '''    local supplies=depot.parse(inventory)
    if not supplies then return "invalid" end
    local restored=Fleet.new()''')
change('        debugQueue[1]={id=id,kind=kind,action="supplier",quantity=1}', '''        local cargo=depot.parse(manifest,kind)
        if not cargo then return "invalid" end
        debugQueue[1]={id=id,kind=kind,action="supplier",quantity=1,cargo=cargo}''')
change('    fleet=restored','    depot.desired=supplies\n    fleet=restored')
change('..captureWorld()', '''..captureWorld()..";"..table.concat(depot.stock or depot.desired,":")''')
change('        local players=roster(b)','        depot.sync(b,now,false)\n        local players=roster(b)')
change('        checkpoint(now)','''        if checkpointRequested or math.floor(now-started)>=nextSave then depot.sync(b,now,true) end
        checkpoint(now)''')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p,'w') as out:
 for i in z.infolist():
  data=z.read(i)
  out.writestr(i,s.encode() if i.filename==path else data)
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p) as out:
 assert not out.testzip() and out.namelist()==z.namelist()
 for k in z.namelist():assert out.read(k)==(s.encode() if k==path else z.read(k))
Path(str(p)+'.sha256').write_text(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n')
