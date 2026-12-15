"""One native aircraft boundary for every generated mission flight."""
import hashlib
from pathlib import Path

SOURCE=Path(__file__).resolve().parent/'lua'/'aircraft_manager.lua'

def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+Path(__file__).read_bytes()).hexdigest()

def patch_runtime(raw):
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
