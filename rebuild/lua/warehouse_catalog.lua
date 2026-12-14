-- Catalogue-driven DCS warehouse entries; wire order supplied by host.
local depot={items=__ITEMS__,mass=__MASS__,ready=false,blocked=false,last=-100}
depot.candidates=__CANDIDATES__
function depot.parse(raw,carrier)
    if type(raw)~="string" or #raw>4096 or raw:find("[^%d:]") then return nil end
    local result,weight={},0
    for field in (raw..":"):gmatch("(.-):") do
        if field=="" or #field>7 or #result>=#depot.items then return nil end
        local n=tonumber(field)
        if not n or n>1000000 then return nil end
        result[#result+1]=n
        weight=weight+depot.mass[#result]*n
    end
    if #result~=#depot.items then return nil end
    if carrier and weight>(carrier=="C-130" and 18000 or carrier=="IL-76MD" and 40000 or 0) then return nil end
    return result
end
-- Only use resource identifiers advertised by this simulator installation.
-- Keep unsupported desired stock in the checkpoint, not as available stock.
function depot.initSupport(w)
    local map=assert(Warehouse.getResourceMap(),"native resource map unavailable")
    assert(type(map)=="table","invalid resource map")
    depot.support={}
    local mask={}
    for i,item in ipairs(depot.items) do
        local ok,n=false,nil
        if map[item]~=nil then ok,n=pcall(function() return w:getItemCount(item) end) end
        depot.support[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n)
        mask[i]=depot.support[i] and "1" or "0"
    end
    depot.mask=table.concat(mask)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if not ok then
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        warn("warehouse paused: "..tostring(err))
    end
end
function depot.deliver(b,f,now)
    if not f.cargo then return true end
    if f.checked then return false end
    f.checked=true
    if not depot.ready or depot.blocked then return false end
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local before=depot.read(w)
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end
