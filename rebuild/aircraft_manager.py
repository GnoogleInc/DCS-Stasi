"""One native aircraft boundary for every generated mission flight."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'aircraft_manager.lua'

def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+Path(__file__).read_bytes()).hexdigest()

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


def patch_runtime(raw):
    raw=optimize_parking(raw)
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
    replace(b'                    if g and g:isExist() and u:getTypeName()==r.kind and not u:getPlayerName() then',
            b'                    if Fleet.aircraft.lookup(d.name.."-GROUP",d.name,r.kind,BLUE) then')
    replace(b'    local ok=pcall(g.destroy,g)\n    if not ok then failDisplay(r,"retirement uncertain")',
            b'    local ok=Fleet.aircraft.retire(d.name.."-GROUP",d.name,r.kind,BLUE,d.unitId,d.groupId,true)\n    if not ok then failDisplay(r,"retirement uncertain")')
    replace(b'                if not u or not u:isExist() then r.display=nil\n                elseif now-d.since>8 then failDisplay(r,"retirement still present")',
            b'                if Fleet.aircraft.gone(d.name.."-GROUP",d.name) then r.display=nil\n                elseif now-d.since>8 then failDisplay(r,"retirement still present")')
    # Every aircraft creation must use the common boundary. Ground spawns
    # deliberately retain their own placement and accounting.
    import re
    remaining=re.findall(rb'pcall\(coalition\.addGroup,([^\n]+)',raw)
    if any(b'Group.Category.GROUND' not in row for row in remaining):
        raise ValueError('Aircraft creation bypasses shared manager')
    if raw.count(b'return coalition.addGroup(nation,category,data)')!=1:
        raise ValueError('Shared native aircraft creation missing')
    return raw
