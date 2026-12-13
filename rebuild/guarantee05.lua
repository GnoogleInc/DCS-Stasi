-- A paid manifest belongs to the campaign. Aircraft tracking cannot cancel it.
local function promise(q,now)
    paid[q.id]={id=q.id,kind=q.kind,cargo=q.cargo,due=now+900}
    outcomes[q.id]="applied"
    checkpointRequested=true
end

local function settle(b,order,now,reason,canWrite)
    if order.done then return end
    local before=depot.stock or depot.desired
    local target={}
    if canWrite and depot.ready and not depot.blocked then
        local ok,current=pcall(function() return depot.read(b:getWarehouse()) end)
        if ok then before=current end
    end
    for i,n in ipairs(order.cargo) do target[i]=before[i]+n end
    order.done=true
    local ok,credited=false,false
    if canWrite then ok,credited=pcall(depot.deliver,b,order,now) end
    if not ok or not credited then
        -- Never replay an additive write after an ambiguous result. The next
        -- host restores the absolute post-receipt inventory from this checkpoint.
        depot.stock=target
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        log("cargo recorded for warehouse restore "..order.id)
    end
    outcomes[order.id]="complete"
    checkpointRequested=true
    log("guaranteed delivery "..order.id.." "..reason)
    log("debug flight session="..debugSession.." id="..order.id.." type="..order.kind.." state=complete")
end
