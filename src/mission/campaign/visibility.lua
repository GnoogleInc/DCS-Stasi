-- Zone knowledge is separate from the player-only map export.
do
local A=Anti
local clock,last,ttl,checkpoint
function A.rememberZone(z)
    if not clock then return end
    A.state.fogTime=clock
    A.state.redMemory[z.name]={side=z.side,seen=clock}
    A.cargoChanged=true
end
function A.knownZone(z)
    if z.side==coalition.side.RED then return true end
    local m=A.state.redMemory[z.name]
    return m and clock-m.seen<ttl and m.side==z.side
end
function A.visibilityTick(now)
    clock=clock+math.max(0,now-last)
    last=now
    local s=A.state
    local red={}
    for _,z in ipairs(zones) do
        local m=s.redMemory[z.name]
        if z.side==coalition.side.RED then
            if not m or m.side~=z.side then A.rememberZone(z) end
        elseif m and clock-m.seen>=ttl then
            s.redMemory[z.name]=nil
            A.cargoChanged=true
        end
        if A.knownZone(z) then red[#red+1]=z.name end
    end
    stats.red_discovered_zones=red
    s.fogTime=clock
    if clock-checkpoint>=60 then checkpoint=clock A.cargoChanged=true end
end
local function collect(out,group,kind)
    for _,u in pairs(group:getUnits() or {}) do
        if u:isExist() and u:isActive() and u:getLife()>0 then
            local p=u:getPoint()
            local k=kind
            if k=='Ground' and (u:hasAttribute('Trucks') or u:hasAttribute('Transport')) then k='Logistics' end
            out[#out+1]={kind=k,label=u:getTypeName(),x=math.floor(p.x),z=math.floor(p.z)}
        end
    end
end
function A.exportMap()
    local rows={}
    local C=Group.Category
    for _,pair in ipairs({{C.AIRPLANE,'Aircraft'},{C.HELICOPTER,'Aircraft'},{C.GROUND,'Ground'},{C.SHIP,'Ships'}}) do
        for _,g in pairs(coalition.getGroups(coalition.side.RED,pair[1]) or {}) do
            local ok,err=pcall(collect,rows,g,pair[2])
            if not ok then env.warning('Map group skipped '..tostring(err)) end
        end
    end
    return rows
end
A.liveMap=A.exportMap
function A.initVisibility()
    local s=A.state
    last=timer.getTime()
    clock=type(s.fogTime)=='number' and s.fogTime or 0
    s.fogTime=clock
    checkpoint=clock
    ttl=math.max(1,tonumber(A.config.red_memory_minutes) or 120)*60
    local old=type(s.redMemory)=='table' and s.redMemory or {}
    s.redMemory={}
    for _,z in ipairs(zones) do
        local m=old[z.name]
        if type(m)=='table' and type(m.seen)=='number' and m.seen<=clock and type(m.side)=='number' then s.redMemory[z.name]=m end
    end
    A.visibilityTick(last)
    A.cargoChanged=true
    if A.sessionOnly then return end
    AS_TRACE.schedule("crossfire:26278",function(_,now)
        local ok,err=pcall(A.exportMap)
        if not ok then env.warning('Map feed '..tostring(err)) end
        return now+5
    end,nil,last+2)
end
end

