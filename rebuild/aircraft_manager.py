"""One native aircraft boundary for every generated mission flight."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'aircraft_manager.lua'
HELICOPTER_SOURCE=SOURCE.with_name('helicopter_delivery.lua')

def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+HELICOPTER_SOURCE.read_bytes()+Path(__file__).read_bytes()).hexdigest()

def optimize_parking(raw):
    # The neighbour's small-aircraft footprint depends only on the current
    # stand list and blocks, not on the candidate being scored. Reuse it
    # within one choice; never cache native clearance or occupancy.
    old=b'''    if not finite(rad) or rad<=0 then return nil end
    for _,s in ipairs(rows) do'''
    new=b'''    if not finite(rad) or rad<=0 then return nil end
    local neighbours={}
    for _,other in ipairs(rows) do
        if point(other) and other.free then
            local usable=true
            local p={x=other.x,z=other.z,rad=10.6}
            for _,b in ipairs(blocks) do
                if not Parking.separated(p,b) then usable=false;break end
            end
            if usable then neighbours[#neighbours+1]=other end
        end
    end
    for _,s in ipairs(rows) do'''
    inner=b'''                for _,other in ipairs(rows) do
                    if other.id~=s.id and point(other) and other.free and distance(s,other)<(rad+14.6)^2 then
                        local usable=true
                        for _,b in ipairs(blocks) do
                            if not Parking.separated({x=other.x,z=other.z,rad=10.6},b) then usable=false;break end
                        end
                        if usable then cost=cost+1 end
                    end
                end'''
    scored=b'''                for _,other in ipairs(neighbours) do
                    if other.id~=s.id and distance(s,other)<(rad+14.6)^2 then cost=cost+1 end
                end'''
    helper=b'''function Parking.hasWaiting(records)
    for _,r in ipairs(records) do
        if r.state=="available" and not r.display and not r.noDisplay then return true end
    end
    return false
end
'''
    reserve=b'function Parking.reserve(rows,blocks,clear)'
    idle=b'if not busy and not rampDisabled and now>=nextRamp and not arrivalActive(b) then'
    for before,after in ((old,new),(inner,scored),(reserve,helper+reserve),
                         (idle,b'if not busy and not rampDisabled and now>=nextRamp and Parking.hasWaiting(fleet.records) and not arrivalActive(b) then')):
        if raw.count(before)!=1:
            raise ValueError('Parking optimisation anchor changed: '+str(before[:90]))
        raw=raw.replace(before,after)
    return raw


def optimize_observation(raw):
    def replace(old,new):
        nonlocal raw
        if raw.count(old)!=1:
            raise ValueError('Aircraft observation anchor changed: '+str(old[:90]))
        raw=raw.replace(old,new)
    # Model metadata is static for this mission. Never cache a failed lookup.
    replace(b'local function spec(kind)\n    local ok,d=pcall(Unit.getDescByName,kind)',
            b'Parking.modelSpecs={}\nlocal function spec(kind)\n    if type(kind)~="string" then return nil end\n    local cached=Parking.modelSpecs[kind]\n    if cached then return cached end\n    local ok,d=pcall(Unit.getDescByName,kind)')
    replace(b'    return {mode=mode,rad=rad,desc=d}\nend\nlocal function rows(b)',
            b'    local info={mode=mode,rad=rad,desc=d}\n    Parking.modelSpecs[kind]=info\n    return info\nend\nlocal function rows(b)')
    # The shared retirement boundary already checks native identity, player
    # occupancy, formation size and movement. Keep saved IDs mandatory.
    replace(b'''    local u=Unit.getByName(d.name)
    if not u or not u:isExist() then
        failDisplay(r,"display absent before retirement");return false
    end
    if d.unitId~=u:getID() or u:getPlayerName() then
        failDisplay(r,"display identity changed");return false
    end
    local g=Group.getByName(d.name.."-GROUP")
    if not g or not g:isExist() or g:getID()~=d.groupId then
        failDisplay(r,"display group identity changed");return false
    end
    d.phase="retiring";d.since=now
    log("BEFORE retire "..r.id)
    local ok=pcall(g.destroy,g)
    if not ok then failDisplay(r,"retirement uncertain")''',
            b'''    if not d.unitId or not d.groupId then
        failDisplay(r,"display identity unavailable");return false
    end
    d.phase="retiring";d.since=now
    log("BEFORE retire "..r.id)
    local ok,why=Fleet.aircraft.retire(d.name.."-GROUP",d.name,r.kind,BLUE,d.unitId,d.groupId,true)
    if not ok then failDisplay(r,"retirement uncertain: "..tostring(why))''')
    replace(b'''            local u=Unit.getByName(d.name)
            if d.phase=="retiring" then
                if not u or not u:isExist() then r.display=nil''',
            b'''            if d.phase=="retiring" then
                if Fleet.aircraft.gone(d.name.."-GROUP",d.name) then r.display=nil''')
    replace(b'''                if u and u:isExist() then
                    local g=Group.getByName(d.name.."-GROUP")
                    local p=u:getPoint()
                    if g and g:isExist() and u:getTypeName()==r.kind and not u:getPlayerName() then''',
            b'''                local u,why,absent,g=Fleet.aircraft.lookup(d.name.."-GROUP",d.name,r.kind,BLUE)
                if u then
                    local p=u:getPoint()''')
    replace(b'''                    else failDisplay(r,"post-spawn identity not confirmed") end
                elseif now-d.since>8 then failDisplay(r,"display not observed",true)
                else pending=true end
            elseif d.phase=="visible" then
                if not u''',
            b'''                elseif absent or why=="native unit absent (group exists)" then
                    if now-d.since>8 then failDisplay(r,"display not observed",true)
                    else pending=true end
                else failDisplay(r,"post-spawn identity not confirmed") end
            elseif d.phase=="visible" then
                local u=Unit.getByName(d.name)
                if not u''')
    return raw


def optimize_inbound(raw):
    # Only the static airfield geometry is shared within this count. Aircraft
    # observations stay live, and a failed geometry query is never cached.
    header=b'function landingTests.countInbound(b,now)\n    local n=0'
    call=b'landingTests.approaching(b,u:getPoint(),u:getVelocity())'
    if raw.count(header)!=1 or raw.count(call)!=2:
        raise ValueError('Inbound observation anchors changed')
    replacement=b'''function landingTests.countInbound(b,now)
    local bp,runways
    local view={
        getPoint=function()
            if bp then return bp end
            local p=b:getPoint()
            if point(p) and finite(p.y) then bp=p end
            return p
        end,
        getRunways=function()
            if runways then return runways end
            local rs=b:getRunways()
            if type(rs)=="table" and next(rs) then runways=rs end
            return rs
        end
    }
    local n=0'''
    return raw.replace(header,replacement).replace(call,b'landingTests.approaching(view,u:getPoint(),u:getVelocity())')


def helicopter_delivery(raw):
    patches=(
        (b'local function startSupplier(b,q,now)\n',HELICOPTER_SOURCE.read_bytes()+b'\nlocal function startSupplier(b,q,now)\n'),
        (b'if not info or info.mode=="helicopter" then debugAck(id,"rejected","fixed-wing delivery model unavailable");return "limit" end',
         b'if not info then debugAck(id,"rejected","aircraft delivery model unavailable");return "limit" end'),
        (b'if not info or info.mode=="helicopter" then return false,"fixed-wing model unavailable" end',
         b'if not info then return false,"aircraft model unavailable" end\n    if info.mode=="helicopter" then\n        if not delivery then return false,"helicopter freight unavailable" end\n        return supplierOptions.startHelicopter(b,q,now,info)\n    end'),
        (b'if not info then return false,"arrival model unavailable" end',
         b'if not info then return false,"arrival model unavailable" end\n    if info.mode=="helicopter" then return true end'),
        (b'if (t.Term_Type==104 or t.Term_Type==72) and t.Term_Index and t.vTerminalPos then',
         b'if (t.Term_Type==104 or t.Term_Type==72 or (f.helicopter and t.Term_Type==40)) and t.Term_Index and t.vTerminalPos then'),
        (b'if not f.finished and f.state=="inbound" and not f.landed and f.unitId and now-f.started>=60 then',
         b'if not f.helicopter and not f.finished and f.state=="inbound" and not f.landed and f.unitId and now-f.started>=60 then'),
        (b'if not f.runwayObserved and (f.wasAirborne or f.touchAtBase) then',
         b'if not f.helicopter and not f.runwayObserved and (f.wasAirborne or f.touchAtBase) then'),
        (b'                if not f.runwayObserved then\n',
         b'                if not f.helicopter and not f.runwayObserved then\n'),
    )
    for old,new in patches:
        if raw.count(old)!=1:
            raise ValueError('Helicopter delivery anchor changed: '+str(old[:90]))
        raw=raw.replace(old,new)
    return raw


def patch_runtime(raw):
    raw=helicopter_delivery(optimize_inbound(optimize_observation(optimize_parking(raw))))
    def replace(old,new):
        nonlocal raw
        if raw.count(old)!=1:
            raise ValueError('Shared aircraft manager anchor changed: '+str(old[:100]))
        raw=raw.replace(old,new)
    marker=b'local function create(b,r,now,list,keep,reserved)'
    replace(marker,SOURCE.read_bytes()+b'\n'+marker)
    replace(b'pcall(coalition.addGroup,country.id.CJTF_BLUE,cat,data)',b'Fleet.aircraft.spawn(country.id.CJTF_BLUE,cat,data)')
    replace(b'pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,data)',b'Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.AIRPLANE,data)')
    replace(b'pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,groupData)',b'Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.AIRPLANE,groupData)')
    replace(b'pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,{',b'Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.AIRPLANE,{')
    start=b'local function onArrivalField(b,p)'
    end=b'-- Geometry-based estimates only:'
    if raw.count(start)!=1 or raw.count(end)!=1:
        raise ValueError('Shared airfield geometry anchor changed')
    a=raw.index(start);b=raw.index(end,a)
    raw=raw[:a]+b'local function onArrivalField(b,p) return Fleet.aircraft.onField(b,p) end\n'+raw[b:]
    # Every aircraft creation must use the common boundary. Ground spawns
    # deliberately retain their own placement and accounting.
    import re
    remaining=re.findall(rb'pcall\(coalition\.addGroup,([^\n]+)',raw)
    if any(b'Group.Category.GROUND' not in row for row in remaining):
        raise ValueError('Aircraft creation bypasses shared manager')
    if raw.count(b'return coalition.addGroup(nation,category,data)')!=1:
        raise ValueError('Shared native aircraft creation missing')
    return raw
