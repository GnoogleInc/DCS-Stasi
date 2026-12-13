-- Campaign IDs belong to stock at an airfield, not DCS runtime unit names.
do
local A=Anti
function A.redSurvivors(enroute,stock,seen)
    local g=Group.getByName(enroute.group_name)
    if not g or not g:isExist() then return end
    for _,u in ipairs(g:getUnits() or {}) do
        if u:isExist() and u:getLife()>0 and u:inAir() and u:getCoalition()==coalition.side.RED then
            local id=u:getID()
            local kind=u:getTypeName()
            if not seen[id] then
                seen[id]=true
                stock[kind]=(stock[kind] or 0)+1
            end
        end
    end
end
function A.redRegister(d)
    local a=d.antistasi
    if not a or a.commandVersion~=11 then return end
    local old=a.redInventory or {serial=0,bases={}}
    local new={serial=old.serial,bases={}}
    for _,z in pairs(d.zones) do
        if z.side==coalition.side.RED and z.zone_type==ZoneTypes.AIRBASE and z.airbase_name then
            local base=z.airbase_name
            local stock=d.warehouses[base]
            if stock and not new.bases[base] then
                local entries={}
                new.bases[base]=entries
                for kind,n in pairs(stock.aircraft or {}) do
                    if n>0 then
                        assert(n<=10000 and n==math.floor(n),'Unexpected aircraft count')
                        local prior=(old.bases[base] or {})[kind] or {}
                        local ids={}
                        for i=1,n do
                            if prior[i] then ids[i]=prior[i]
                            else new.serial=new.serial+1 ids[i]=new.serial end
                        end
                        entries[kind]=ids
                    end
                end
            end
        end
    end
    a.redInventory=new
end
function A.clearAbsentRedStock(d,name,warehouse,saved)
    for _,z in pairs(d.zones) do
        if z.side==coalition.side.RED and z.zone_type==ZoneTypes.AIRBASE and z.airbase_name==name then
            local existing=AS_TRACE.method("crossfire:26446 getInventory",warehouse,"getInventory")
            for kind,n in pairs(existing.aircraft or {}) do
                if n>0 and not (saved.aircraft or {})[kind] then AS_TRACE.method("crossfire:26448 setItem",warehouse,"setItem",kind,0) end
            end
            return
        end
    end
end
function A.redCount(z)
    if z.side~=coalition.side.RED then return nil end
    local n=0
    for name in pairs(z._redRegular or {}) do
        local dormant=AS_GROUND_STREAM and AS_GROUND_STREAM.dormantCount(z,name)
        local g=not dormant and Group.getByName(name)
        if dormant then n=n+dormant
        elseif g and g:isExist() and g:getCoalition()==coalition.side.RED then
            for _,u in ipairs(g:getUnits() or {}) do
                if u:isExist() and u:getLife()>0 then n=n+1 end
            end
        end
    end
    return n
end
function A.redLimit(z,saved)
    if z.side~=coalition.side.RED then return nil end
    z._redRegular={}
    if saved~=nil then return {free=saved,paid=0} end
    if not A.ready then return nil end
    return {free=0,paid=0}
end
function A.limitGroup(gt,b)
    if b then
        local n=b.free+(b.restore and 0 or A.redRoom())
        while #gt.units>n do table.remove(gt.units) end
    end
    return #gt.units>0
end
function A.recordGroup(z,gt,b)
    if z.side~=coalition.side.RED then return end
    z._redRegular[gt.name]=true
    if b then
        local used=math.min(b.free,#gt.units)
        b.free=b.free-used
        if #gt.units>used then A.buyGround(#gt.units-used) end
    end
end
end

