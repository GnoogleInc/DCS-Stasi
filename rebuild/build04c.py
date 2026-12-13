"""Build from the verified 04b baseline, keeping all earlier mission assets."""
from pathlib import Path
import hashlib,zipfile
p=Path('releases/DCS_Stasi_Foundation_04c.miz')
old=Path(str(p).replace('04c','04b'))
assert hashlib.sha256(old.read_bytes()).hexdigest()=='89f427db147aefb69fe6ad52ae4d9c53233604ab902a21d62bc86ef8c02a6e02'
path='l10n/DEFAULT/foundation.lua'
s=zipfile.ZipFile(old).read(path).decode().replace('04b','04c')
a=s.index('-- Data-only transport.')
b=s.index('local function tick(_,now)',a)
s=s[:a]+Path('rebuild/checkpoint04c.lua').read_text(encoding='utf8')+'\n'+s[b:]
s=s.replace('log("resume "..boot)','log("resume "..boot.." "..worldStamp)')
s=s.replace('function Parking.choose(rows,blocks,mode,rad,clear,excluded)','function Parking.choose(rows,blocks,mode,rad,clear,excluded,preferred)')
s=s.replace('        if a.cost~=b.cost then','''        if preferred and (a.s.id==preferred)~=(b.s.id==preferred) then return a.s.id==preferred end
        if a.cost~=b.cost then''')
s=s.replace('    local s=Parking.choose(list,keep,info.mode,info.rad,clear,excluded)','''    for _,other in ipairs(fleet.records) do
        if other~=r and other.state=="available" and not other.display and other.homeStand then
            excluded[other.homeStand]=true
        end
    end
    local s=Parking.choose(list,keep,info.mode,info.rad,clear,excluded,r.homeStand)''')
s=s.replace('    r.display=d','    r.display=d;r.homeStand=s.id')
s=s.replace('    r.state="occupied";r.key=key;', '    r.state="occupied";r.homeStand=nil;r.key=key;')
s=s.replace('                    if r.state=="available" and not r.display and not r.noDisplay and not tried[r.kind] then','''                    if r.state=="available" and not r.display and not r.noDisplay and (r.homeStand or not tried[r.kind]) then''')
s=s.replace('                    if a.rad~=b.rad then','''                    if (a.r.homeStand~=nil)~=(b.r.homeStand~=nil) then return a.r.homeStand~=nil end
                    if a.rad~=b.rad then''')
s=s.replace('    local dx,dz=bp.x-start.x,bp.z-start.z','''    local speed=155
    local candidate=q.resumePoint
    if candidate then
        -- Only resume an observed airborne transport in the arrival region.
        local dist2=(candidate.x-bp.x)^2+(candidate.z-bp.z)^2
        if dist2>=12000^2 and dist2<=95000^2 and candidate.y<=7500 and
           candidate.y>=land.getHeight({x=candidate.x,y=candidate.z})+750 then
            start=candidate
            speed=math.max(115,math.min(candidate.speed,185))
            log("resuming supplier "..q.id)
        else
            log("supplier "..q.id.." position unsuitable; restarting offshore")
        end
    end
    local dx,dz=bp.x-start.x,bp.z-start.z''')
s=s.replace('    local first=flightPoint(start)','    local first=flightPoint(start);first.speed=speed')
s=s.replace('    debugFlights[name]=f','    f.resumePoint=start==candidate and candidate or nil\n    debugFlights[name]=f')
s=s.replace('points={first,flightPoint(approach),stop}','points=length>32000 and {first,flightPoint(approach),stop} or {first,stop}').replace('speed=155,heading=heading','speed=speed,heading=heading')
s=s.replace('                local parked=false','''                if airborne then
                    local pos,velocity=u:getPoint(),u:getVelocity()
                    f.resumePoint={x=pos.x,y=pos.y,z=pos.z,speed=math.sqrt(velocity.x^2+velocity.z^2)}
                else f.resumePoint=nil end
                local parked=false''')
s=s.replace('local function reconcile(b,players)','local terminalCache\nlocal function reconcile(b,players)')
s=s.replace('        if r and r.kind==p.kind then r.missing=0','''        if r and r.kind==p.kind then
            r.missing=0
            if not p.near then r.lastStand=nil;r.lastParkPoint=nil
            elseif not r.lastParkPoint or distance(p.point,r.lastParkPoint)>4^2 then
                -- Remember only a nearby terminal. Never use an arbitrary player position as a spawn.
                r.lastParkPoint=p.point;r.lastStand=nil
                local best=12^2
                if not terminalCache then terminalCache=b:getParking(false) or {} end
                for _,spot in pairs(terminalCache) do
                    if spot.Term_Type~=16 and spot.vTerminalPos and spot.Term_Index then
                        local d=distance(p.point,spot.vTerminalPos)
                        if d<best then r.lastStand=spot.Term_Index;best=d end
                    end
                end
            end''')
s=s.replace('                    Fleet.release(r,id);active[id]=nil','''                    Fleet.release(r,id);active[id]=nil
                    r.homeStand=r.lastStand;r.lastStand=nil;r.lastParkPoint=nil''')
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p,'w') as out:
 for i in z.infolist():
  data=z.read(i)
  out.writestr(i,s.encode() if i.filename==path else data)
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p) as out:
 assert not out.testzip() and out.namelist()==z.namelist()
 for k in z.namelist():assert out.read(k)==(s.encode() if k==path else z.read(k))
Path(str(p)+'.sha256').write_text(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n')
