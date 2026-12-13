-- Four configured DCS warehouse entries. Keep the wire order stable.
local depot={items=__ITEMS__,mass=__MASSES__,ready=false,blocked=false,last=-100}
function depot.parse(raw,carrier)
    local a,b,c,d=raw:match("^(%d+):(%d+):(%d+):(%d+)$")
    if not a then return nil end
    local result={tonumber(a),tonumber(b),tonumber(c),tonumber(d)}
    local weight=0
    for i,n in ipairs(result) do
        if n>1000000 then return nil end
        weight=weight+depot.mass[i]*n
    end
    if carrier and weight>(carrier=="C-130" and 18000 or carrier=="IL-76MD" and 40000 or 0) then return nil end
    return result
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        local n=w:getItemCount(item)
        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count")
        stock[i]=n
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local current=depot.read(w)
        if not depot.ready then
            for i,n in ipairs(depot.desired) do
                if current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch")
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        log("depot "..debugSession.." "..table.concat(current,":"))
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
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch")
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end
