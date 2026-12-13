-- Private campaign accounts. No changes to Blue cash or player order history.
do
local A=Anti
local e,c,last,checkpoint
local defaults={opening=450000,ceiling=900000,base_income=75000,airfield_income=5000,income_cap=150000,
    batch_price=15000,aircraft_price=35000,supply_price=1,capacity=8,recovery=2,ground_price=5000,ground_capacity=24,ground_recovery=6}
function A.initRedEconomy()
    c={}
    local cfg=A.config.red_economy or {}
    for key,d in pairs(defaults) do
        local n=cfg[key]
        c[key]=type(n)=='number' and n>=0 and n<=100000000 and math.floor(n)==n and n or d
    end
    for _,k in ipairs({'batch_price','aircraft_price','supply_price','ground_price'}) do
        if c[k]<1 then c[k]=defaults[k] end
    end
    c.opening=math.min(c.opening,c.ceiling)
    e=A.state.redEconomy or {opening=c.opening,cash=c.opening,income=0,batches=0,aircraft=0,supplies=0,
        batchCost=0,aircraftCost=0,supplyCost=0,slots=c.capacity,payClock=0,deliveryClock=0}
    e.slots=math.min(c.capacity,e.slots)
    A.state.redEconomy=e
    e.groundCost=e.groundCost or 0
    e.ground=e.ground or 0
    e.groundSlots=math.min(e.groundSlots or c.ground_capacity,c.ground_capacity)
    A.state.commandVersion=11
    last=timer.getTime()
    checkpoint=0
    A.cargoChanged=true
end
local function debit(key,count,value)
    e.cash=e.cash-value
    e[key]=e[key]+count
    A.cargoChanged=true
end
function A.redRoom()
    if not e then return 0 end
    return math.min(e.groundSlots,math.floor(e.cash/c.ground_price))
end
function A.buyGround(n)
    if n>A.redRoom() then return false end
    debit('ground',n,n*c.ground_price)
    e.groundSlots=e.groundSlots-n
    e.groundCost=e.groundCost+n*c.ground_price
    return true
end
function A.redBatch(side)
    if not e or side~=coalition.side.RED then return true end
    if e.cash<c.batch_price then return false end
    debit('batches',1,c.batch_price)
    e.batchCost=e.batchCost+c.batch_price
    return true
end
function A.redProduction(side,amount)
    if not e or side~=coalition.side.RED or amount<=0 then return amount end
    local n=math.min(math.floor(amount),math.floor(e.cash/c.supply_price))
    if n>0 then
        debit('supplies',n,n*c.supply_price)
        e.supplyCost=e.supplyCost+n*c.supply_price
    end
    return n
end
function A.redAircraft(side,w,id,requested)
    if not e or side~=coalition.side.RED then AS_TRACE.method("crossfire:26348 addItem",w,"addItem",id,requested) return requested end
    local n=math.min(requested,e.slots,math.floor(e.cash/c.aircraft_price))
    if n<1 then return 0 end
    local before=w:getItemCount(id)
    if type(before)~='number' then return 0 end
    local ok,result=pcall(w.addItem,w,id,n)
    if not ok or result==false then return 0 end
    local after=w:getItemCount(id)
    local added=math.min(n,math.max(0,math.floor(after-before)))
    if added>0 then
        debit('aircraft',added,added*c.aircraft_price)
        e.aircraftCost=e.aircraftCost+added*c.aircraft_price
        e.slots=e.slots-added
    end
    return added
end
function A.redTick(now)
    local dt=math.max(0,math.floor(now-last))
    last=last+dt
    checkpoint=checkpoint+dt
    e.payClock=e.payClock+dt
    e.deliveryClock=e.deliveryClock+dt
    if checkpoint>=60 then checkpoint=0 A.cargoChanged=true end
    if e.payClock>=900 then
        local periods=math.floor(e.payClock/900)
        e.payClock=e.payClock%900
        local fields=0
        for _,z in ipairs(zones) do
            if z.side==coalition.side.RED and z.zone_type==ZoneTypes.AIRBASE and z.airbase_name then fields=fields+1 end
        end
        local grant=math.min(c.income_cap,c.base_income+c.airfield_income*fields)
        local paid=math.min(math.max(0,c.ceiling-e.cash),periods*grant)
        e.cash=e.cash+paid
        e.income=e.income+paid
        e.slots=math.min(c.capacity,e.slots+periods*c.recovery)
        e.groundSlots=math.min(c.ground_capacity,e.groundSlots+periods*c.ground_recovery)
        A.cargoChanged=true
    end
    local delay=math.max(60,Config.std_resupply_time or 2700)
    if e.deliveryClock>=delay and e.cash>=c.batch_price then
        e.deliveryClock=0
        A.cargoChanged=true
        local ok,err=pcall(TheatreCommander.sendWarehouseResupply,coalition.side.RED,false)
        if not ok then env.warning('Red supply cycle '..tostring(err)) end
    end
    e.deliveryClock=math.min(delay,e.deliveryClock)
end
end

