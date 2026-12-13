-- Versioned campaign checks and coalesced writes. The DCS JSON codec stays in charge.
do
local A=Anti
local function whole(n)
    return type(n)=='number' and n>=0 and n<9007199254740992 and n==math.floor(n)
end
local function counts(t)
    if type(t)~='table' then return false end
    for _,n in pairs(t) do if not whole(n) then return false end end
    return true
end
local statuses={parked=true,held=true,lost=true,occupied=true,airborne=true,reserved=true,['ready to return']=true}
local function valid(d)
    local a=d.antistasi
    local sc=d.scenario
    if type(sc)~='table' or sc.theater~='Syria' or not sc.name or type(d.zones)~='table'
        or not d.zones[sc.blue_airbase] or not d.zones[sc.red_airbase] or type(d.eras)~='table' or not next(d.eras)
        or type(d.stats)~='table' or type(d.warehouses)~='table' or type(a)~='table'
        or a.hq~=sc.blue_airbase or not whole(a.cash) or type(a.orders)~='table'
        or type(a.fleet)~='table' or not counts(a.parts) then return false end
    local v=a.commandVersion or 2
    if not whole(v) or v<2 or v>11 then return false end
    if d.revision~=nil and not whole(d.revision) then return false end
    if v>=8 and (not whole(d.revision) or type(a.campaign)~='string' or #a.campaign~=32) then return false end
    if v>=10 then
        local r=a.redEconomy
        if type(r)~='table' then return false end
        for _,key in ipairs({'opening','cash','income','batches','aircraft','supplies','batchCost','aircraftCost','supplyCost','slots','payClock','deliveryClock'}) do
            if not whole(r[key]) then return false end
        end
        if r.payClock>=900 or r.opening+r.income~=r.cash+r.batchCost+r.aircraftCost+r.supplyCost+(v==11 and r.groundCost or 0) then return false end
    end
    if v==11 then
        local r,t=a.redEconomy,a.redInventory
        if not whole(r.ground) or not whole(r.groundCost) or not whole(r.groundSlots)
            or not whole(t.serial) or type(t.bases)~='table' then return false end
        local seen,expected={},{}
        for _,z in pairs(d.zones) do
            if z.side==1 then
                if not whole(z.redRegular) then return false end
                local b=z.airbase_name
                if z.zone_type=='AIRBASE' and b and d.warehouses[b] then
                    expected[b]=true
                    local stock=d.warehouses[b].aircraft or {}
                    local entries=t.bases[b]
                    if type(entries)~='table' then return false end
                    for k,n in pairs(stock) do
                        if not whole(n) or n>10000 or #(entries[k] or {})~=n then return false end
                    end
                    for k,ids in pairs(entries) do
                        if #ids~=stock[k] then return false end
                        for i=1,#ids do
                            local id=ids[i]
                            if not whole(id) or id<1 or id>t.serial or seen[id] then return false end
                            seen[id]=true
                        end
                    end
                end
            end
        end
        for b in pairs(t.bases) do if not expected[b] then return false end end
    end
    local inc=a.income
    if type(inc)~='table' or type(inc.elapsed)~='number' or inc.elapsed<0 or inc.elapsed>=300
        or type(inc.credit)~='number' or inc.credit<0 then return false end


    for k,z in pairs(d.zones) do
        if type(z)~='table' or z.name~=k or not whole(z.side) or z.side>2 then return false end
    end
    if v>=3 and (type(a.depots)~='table' or not a.depots[a.hq]) then return false end
    for _,stock in pairs(a.depots or {}) do if not counts(stock) then return false end end
    for k,r in pairs(a.fleet) do
        if type(r)~='table' or k~=r.id or type(r.type)~='string' or type(r.base)~='string' or not statuses[r.status] then return false end
    end
    local busy={}
    for k,o in pairs(a.orders) do
        if type(o)~='table' or k~=o.id or type(o.status)~='string' then return false end
        if o.action=='haul' and (o.status=='driving' or o.status=='held' or o.status=='waiting') then
            if not o.truck or busy[o.truck] or not whole(o.quantity) then return false end
            busy[o.truck]=true
        end
        if o.paid and (o.status~='sold' or not o.loaded or o.released) then return false end
    end
    if a.moving and (not a.orders[a.moving] or a.orders[a.moving].status~='active') then return false end
    if v>=7 then
        local t=a.treasury
        if not whole(t.opening) or not whole(t.seq) or not whole(t.reserve or 0) or type(t.entries)~='table' then return false end
        local total=t.opening
        for _,n in pairs(t.totals) do total=total+n end
        if total~=a.cash or #t.entries~=math.min(t.seq,100) then return false end
        local balance=a.cash
        for i=#t.entries,1,-1 do
            local e=t.entries[i]
            if e.seq~=t.seq-#t.entries+i or e.balance~=balance then return false end
            balance=balance-e.value
        end
        if t.seq<=100 and balance~=t.opening then return false end
    end
    return true
end
function A.validSave(d)
    local ok,result=pcall(valid,d)
    return ok and result==true
end
function A.requestSave()
    A.savePending=true
    if not A.batching then return A.flush() end
end
function A.flush()
    if A.sessionOnly then A.savePending,A.cargoChanged=false,false return true end
    if not A.savePending and not A.cargoChanged then return true end
    if not PersistenceManager.enabled then return false end
    local ok,done=pcall(PersistenceManager.saveMissionToFile,PersistenceManager)
    if ok and done then
        A.savePending,A.cargoChanged=false,false
        if A.saveFailed then trigger.action.outText('Campaign saving resumed.',15) end
        A.saveFailed=false
        return true
    end
    if not A.saveFailed then
        trigger.action.outText('Campaign save failed. New orders paused until recovery. Check dcs.log.',30)
        env.error('Campaign save: '..tostring(done))
    end
    A.savePending,A.saveFailed=true,true
    return false
end
function A.tick(_,now)
    if A.saveFailed and not A.flush() then return now+10 end
    A.batching=true
    local ok,result=pcall(A.updateCampaign,nil,now)
    A.batching=false
    A.flush()
    if not ok then error(result) end
    return result
end
end

