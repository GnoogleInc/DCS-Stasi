-- ANTISTASI FOUNDATION: commander orders, single HQ, physical supplier transport.
Anti = {catalogParts={}, flights={}, ready=false}
local A=Anti
local alive=AS_SHARED.exists
local function hq() return blue_airbase and Airbase.getByName(blue_airbase.airbase_name) end
local function warehouse() local b=hq(); return b and b:getWarehouse() end
local function tell(t) trigger.action.outTextForCoalition(coalition.side.BLUE,'Antistasi: '..t,10) end
function A.takePart(zone,name)
    if not A.ready or not zone or zone.side~=coalition.side.BLUE then return false end
    local stock=A.state.depots[zone.name]
    if not stock then return false end
    local n=stock[name] or 0
    if n<1 then return false end
    stock[name]=n-1; return true
end
-- Campaign shipping units. Never assemble executable text from item IDs.
function A.market()
    if A.goods then return A.goods end
    local goods,seen,names={},{},{}
    for k,c in pairs(A.config.catalog) do goods[k]=c seen[c.item]=true end
    local function include(name)
        if type(name)=='string' and name~='' and not seen[name] then
            names[#names+1]=name seen[name]=true
        end
    end
    local ok,map=pcall(function()return Warehouse.getResourceMap()end)
    if not ok or type(map)~='table' then ok,map=pcall(function()return warehouse():getResourceMap()end) end
    for name,v in pairs(ok and map or {}) do
        if type(v)=='table' and (v[1]==4 or (type(name)=='string' and name:match('^weapons%.'))) then include(name) end
    end
    local got,inv=pcall(function()return warehouse():getInventory()end)
    if got and inv then for key in pairs(inv.weapon or inv.weapons or {}) do include(key) end end
    table.sort(names)
    for i,name in ipairs(names) do
        goods['w'..i]={label=name:gsub('^weapons%.',''):gsub('_',' '),kind='weapon',item=name,mass=200,price=1000}
    end
    if #names>0 then A.goods=goods end
    return goods
end
function A.freight(o,q)
    local cap=({['C-130']=18000,['IL-76MD']=40000})[q.transport]
    local wire=q.basket
    o.action='freight'
    o.reason='Invalid freight order'
    if not cap or type(wire)~='string' or #wire>3000 or q.origin~=A.state.hq or A.state.moving then return end
    local goods,seen,lines=A.market(),{},{}
    local mass,cost,total,used=0,0,0,0
    for k,n in wire:gmatch('([%w_]+)=(%d+);') do
        used=used+#k+#n+2
        local c=goods[k]
        n=tonumber(n)
        if seen[k] or not c or (c.kind~='weapon' and c.kind~='part') or n<1 or n>cap or c.mass<=0 or c.price<=0 then return end
        seen[k]=true
        mass=mass+n*c.mass cost=cost+n*c.price total=total+n
        lines[#lines+1]={item=c.item,kind=c.kind,label=c.label,quantity=n,cost=n*c.price}
    end
    if used~=#wire or total==0 or mass>cap then return end
    if cost>A.availableCash() then o.reason='Insufficient funds' return end
    A.state.sequence=(A.state.sequence or 0)+1
    o.sequence=A.state.sequence
    o.lines,o.quantity,o.cost,o.mass,o.transport=lines,total,cost,mass,q.transport
    A.post(-cost,'Cargo',o.id)
    o.status='queued' o.reason='Awaiting dispatch'
end
-- A write may mutate native inventory even when it throws. Never retry an uncertain write.
function A.unload(o,w)
    if not w then return false end
    for _,row in ipairs(o.lines) do
        if not row.done then
            if row.phase=='writing' or row.phase=='review' then
                row.phase='review';o.deliveryReview=true
            elseif row.kind=='part' then
                A.state.parts[row.item]=(A.state.parts[row.item] or 0)+row.quantity
                row.received=row.quantity
            else
                local ok,before=pcall(w.getItemCount,w,row.item)
                if not ok or type(before)~='number' then
                    -- No write attempted, safe to refund this line.
                    row.received=0
                else
                    row.before=before;row.phase='writing'
                    local wrote,why=pcall(AS_TRACE.method,'supplier receipt addItem',w,'addItem',row.item,row.quantity)
                    local read,after=pcall(w.getItemCount,w,row.item)
                    if read and type(after)=='number' then
                        row.received=math.max(0,math.min(row.quantity,after-before))
                        row.after=after
                    else
                        row.phase='review';o.deliveryReview=true
                        row.error='Receipt count unavailable after attempted write'
                    end
                    if not wrote then row.writeError=tostring(why):sub(1,300) end
                end
            end
            if row.phase~='review' then
                row.done=true;row.phase='settled'
                local received=row.received or 0
                if received<row.quantity then
                    local refund=(row.quantity-received)*row.cost/row.quantity
                    o.refund=(o.refund or 0)+refund
                    A.post(refund,'Refund',o.id)
                end
            else
                row.done=true -- no automatic retry or refund; evidence retained in saved order
            end
        elseif row.phase=='review' then o.deliveryReview=true end
    end
    if o.deliveryReview then return nil,'review' end
    return true
end

function A.applyDelivery(o)
    if o.credited then return false end
    if o.lines then return A.unload(o,warehouse()) end
    local c=A.config.catalog[o.sku]; local w=warehouse()
    if not c or not w then return false end
    if c.kind=='part' or c.kind=='weapon' then
        o.lines={{item=c.item,kind=c.kind,label=c.label,quantity=o.quantity,cost=o.cost or c.price*o.quantity}}
        return A.unload(o,w)
    elseif c.kind=='fuel' then
        -- Native fuel is unlimited at HQ. For a legacy finite-fuel order, never retry a failed write.
        if o.fuelAttempted then o.deliveryReview=true;return nil,'review' end
        o.fuelAttempted=true
        local ok,err=pcall(w.addLiquid,w,c.item,o.quantity*1000)
        if not ok then o.deliveryReview=true;o.deliveryError=tostring(err):sub(1,300);return nil,'review' end
    else return false end
    return true
end
local function persist() A.requestSave() end
function A.runOrder(o,q,roadOK)
    if q.action=="freight" then return A.freight(o,q) end
    if not q.action and A.state.moving then o.reason='HQ move in progress' return end
    local c=A.config.catalog[q.sku]
    local n=q.quantity
                if q.action=='export' or q.action=='cancel_export' then
                    A.exportCommand(o,q)
                elseif q.action=='label' or q.action=='stop_route' or q.action=='recall' or q.action=='haul' or q.action=='hold' or q.action=='resume' then
                    if roadOK then A.groundCommand(o,q) A.syncTruckJobs() else o.reason='Truck registry unavailable' end
                elseif q.action then
                    A.command(o,q)
                elseif c and type(n)=='number' and n==math.floor(n) and n>=1 and n<=100 and n*c.mass<=18000 and c.price>0 and A.availableCash()>=n*c.price then
                    A.state.sequence=(A.state.sequence or 0)+1
                    o.sequence=A.state.sequence
                    o.cost=n*c.price; o.mass=n*c.mass; A.post(-o.cost,'Cargo',o.id); o.status='queued'
                else o.reason='Invalid quantity, capacity, item or insufficient funds' end

end
function A.updateCampaign(_,now)
    if not A.ready then return now+10 end
    local roadOK,roadError=pcall(A.logisticsTick,true)
    if not roadOK then env.error('Depot update '..tostring(roadError)) end
    A.monitorImports(now)


    A.dispatchImports(true)
    A.hold=A.hold or {}
    if now-(A.lastCaptureCheck or 0)>=30 then
        A.lastCaptureCheck=now
        local candidates={}
        for _,asset in ipairs(ctld.placed_assets or {}) do
            if asset.coalition==coalition.side.BLUE then
                local u=asset.unit_name and Unit.getByName(asset.unit_name)
                if not alive(u) and asset.group_name then local g=Group.getByName(asset.group_name); if alive(g) then u=g:getUnit(1) end end
                if alive(u) and u:getDesc().category==Unit.Category.GROUND_UNIT and (asset.is_group or ctld.isUnpackedAsset(u:getName())) then
                    local z=utils.getZoneOfUnitFromPosition(u:getPoint())
                    if z and z.side==coalition.side.NEUTRAL then candidates[z.name]=z end
                end
            end
        end
        for name,z in pairs(candidates) do
            local enemies=utils.getUnitsInZoneObj(z,coalition.side.RED) or {}
            if #enemies==0 then
                A.hold[name]=A.hold[name] or now
                if now-A.hold[name]>=60 then
                    z:capture(coalition.side.BLUE)


                    A.hold[name]=nil
                    persist()
                end
            else A.hold[name]=nil end
        end
        for name in pairs(A.hold) do if not candidates[name] then A.hold[name]=nil end end
    end
    if A.state.moving then A.advanceMove() persist() end
    if roadOK then A.refillRoutes() end
    A.dispatchImports(false)
    local ok,err=pcall(A.defenceTick)
    if not ok then env.warning('Antistasi defence '..tostring(err)) end
    if A.redTick then A.redTick(now) end
    if A.visibilityTick then A.visibilityTick(now) end
    A.incomeTick(now)
    A.health(now)
    return now+10
end
local function validConfig(v)
    if type(v)~='table' or type(v.starting_cash)~='number' then return false end
    for _,k in ipairs({'fleet','catalog','aircraft_prices','starting_aircraft','starting_weapons','starting_ctld'}) do
        if type(v[k])~='table' then return false end
    end
    return type(v.fleet.return_seconds)=='number' and type(v.catalog.truck)=='table'
end
function A.init(restored,saved)
    if not validConfig(A.config) then error('Invalid embedded campaign settings') end
    A.config.export_prices=A.config.export_prices or {}
    for _,c in pairs(A.config.catalog) do if c.kind=='part' then A.catalogParts[c.item]=true end end
    if restored then
        if type(saved)~='table' or type(saved.orders)~='table' then tell('Incompatible save: start a fresh Antistasi campaign'); return end
        A.state=saved
        A.restoreImports()
    else
        A.state={cash=A.config.starting_cash,hq=blue_airbase.name,parts={},orders={},earned=0}
        local w=warehouse()
        if w then
            WarehouseManager:clearWarehouse(blue_airbase.airbase_name,true)
            for sku,n in pairs(A.config.starting_weapons) do local c=A.config.catalog[sku]; AS_TRACE.method("crossfire:24881 setItem",w,"setItem",c.item,n) end
            -- Native fuel remains unlimited in the retained mission warehouse settings.
        end
        for sku,n in pairs(A.config.starting_ctld) do local c=A.config.catalog[sku]; A.state.parts[c.item]=n end
    end
    -- No client-side money operations; Blue site ownership earns shared funds.
    A.initTreasury()
    A.initBases()
    if A.initRedEconomy then A.initRedEconomy() end
    A.initLogistics()
    A.startFleet(restored)
    A.initIncome()
    if A.initVisibility then A.initVisibility() end
    A.startDefence()
    A.startJournal()
    A.ready=true
    A.handler={}
    function A.handler:onEvent(e)
        local ok,err=pcall(A.reportHit,e)
        if not ok then env.warning('Antistasi site report '..tostring(err)) end
        A.importEvent(e)


    end
    AS_TRACE.event("crossfire:24906",A.handler)
    AS_TRACE.schedule("crossfire:24907",function(_,now) local ok,n=pcall(A.tick,nil,now); if not ok then env.error('Antistasi tick: '..tostring(n)); return now+10 end; return n end,{},timer.getTime()+10)
end


