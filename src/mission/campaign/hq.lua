-- Commander requests run on the mission thread and use the existing order ledger.
do
local A=Anti
local function announce(s) trigger.action.outTextForCoalition(coalition.side.BLUE,s,12) end
local function airport(name)
    local z=ZoneHandler.getFromName(name)
    if z and z.side==coalition.side.BLUE and z.zone_type==ZoneTypes.AIRBASE and z.airbase_name then
        local b=Airbase.getByName(z.airbase_name)
        if b and b:getCoalition()==coalition.side.BLUE and b:getWarehouse() then return z end
    end
end
function A.initBases()
    local s=A.state
    s.depots=s.depots or {[s.hq]=s.parts or {}}
    s.depots[s.hq]=s.depots[s.hq] or {}
    s.parts=s.depots[s.hq]
end
function A.command(o,q)
    local s=A.state
    local z=airport(q.target)
    o.action=q.action
    o.target=type(q.target)=='string' and q.target or '?'
    if q.action=='move' then o.sku='Move HQ' o.origin=q.origin end
    if not z or z==blue_airbase or z.name==scenario.red_airbase or q.origin~=s.hq then
        o.reason='Stale HQ or unavailable destination' return
    end
    if s.moving then o.reason='HQ move in progress' return end
    if q.action=='move' then
        for _,x in pairs(s.orders) do
            if x.action=='export' and x.status=='queued' then o.reason='Await queued pickup or cancel it first' return end
        end
        o.origin=s.hq
        o.status='active'
        o.remaining=60
        o.reason='Preparing HQ transfer to '..z.name
        s.moving=o.id
        announce(o.reason)
    elseif q.action=='purchase' then
        local price=A.config.aircraft_prices[o.sku]
        if q.quantity~=1 or type(price)~='number' or price<=0 or price>A.availableCash() then
            o.reason='Invalid purchase or insufficient funds' return
        end
        local ok,r=pcall(A.placePurchase,o,z.airbase_name)
        if not ok or not r then o.reason='No compatible spare stand or model. No charge.' return end
        o.cost=price
        A.post(-price,'Aircraft',o.id)
        o.airframe=r.id
        o.status='awaiting_ferry'
        o.reason=r.id..' at '..z.name..' | ferry to HQ'
        announce(o.reason)
    else o.reason='Unknown command' end
end
function A.advanceMove()
    local s=A.state
    local o=s.moving and s.orders[s.moving]
    if not o then s.moving=nil return end
    local z=airport(o.target)
    if not z or s.hq~=o.origin or z.name==scenario.red_airbase then
        s.moving=nil
        o.status='failed'
        o.reason='Destination unavailable. HQ unchanged.'
    elseif A.awaitingInbound() then
        o.reason='Waiting for inbound deliveries at '..o.origin
        return
    else
        o.remaining=math.max(0,o.remaining-10)
        if o.remaining>0 then o.reason='Moving to '..o.target..' in '..o.remaining..' s' return end
        s.depots[z.name]=s.depots[z.name] or {}
        s.hq,s.parts=z.name,s.depots[z.name]
        blue_airbase,scenario.blue_airbase=z,z.name

        s.moving=nil
        o.status='completed'
        o.reason='HQ moved from '..o.origin..' to '..z.name
    end
    announce(o.reason)
end
end

