-- 0.7 | Persistent depot transfers and recovery
do
local A=Anti
local BLUE,RED,NEUTRAL=coalition.side.BLUE,coalition.side.RED,coalition.side.NEUTRAL
local function depot(z)
    return z and (z.zone_type==ZoneTypes.AIRBASE or z.zone_type==ZoneTypes.LOGISTICS)
end
local function friendly(z)
    if not depot(z) or z.side~=BLUE then return false end
    if z.zone_type==ZoneTypes.AIRBASE then
        local b=Airbase.getByName(z.airbase_name)
        return b and b:getCoalition()==BLUE
    end
    return true
end
local zone=ZoneHandler.getFromName
local function locate(p)
    for _,z in ipairs(zones) do if friendly(z) and z:isPointInsideZone(p) then return z end end
end
local function credit(z,key,n)
    local s=A.state
    local d=s.depots[z.name] or {}
    s.depots[z.name]=d
    d[key]=(d[key] or 0)+n
    A.cargoChanged=true
end
local function live(u) return u and u:isExist() and u:getLife()>1 and u:getCoalition()==BLUE end
local function still(u)
    local v=u:getVelocity()
    return v.x^2+v.z^2<0.25
end
local distance=AS_SHARED.distanceSquared
function A.initLogistics()
    local s=A.state
    s.recovered=s.recovered or {}


    s.formerRed=s.formerRed or {}

    s.haulers={}
    s.truckLabels=s.truckLabels or {}
    s.nextTruck=s.nextTruck or 0
    A.trucks={}
    A.running={}
    for _,o in pairs(s.orders) do
        if o.action=='haul' and (o.status=='driving' or o.status=='held' or o.status=='waiting') then
            A.running[o.truck]=o
            o.resume=o.status=='driving'
        end
    end
end
-- Called immediately before a confirmed change of ownership. Preserve the
-- former owner's limit across neutralisation without adding a second balance.
function A.changeOwner(z,side)
    if A.ready and A.state.defence and side~=z.side then A.state.defence.sites[z.name]=nil end
    if z.side==coalition.side.BLUE and side~=z.side and A.clearSpawnMenu then A.clearSpawnMenu(z.airbase_name) end
    if not A.ready or not depot(z) then return end
    local s=A.state


    if side==RED then s.formerRed[z.name]=nil return end
    if z.side==RED then
        s.formerRed[z.name]=z.ammo_depot_intact and math.floor(z.local_supplies or 0) or 0
    end
    if side~=BLUE or not s.formerRed[z.name] or s.recovered[z.name] then return end
    local key=A.config.catalog.truck.item
    local part=ctld.findPartByName(key)
    local cost=part and part.req_supplies
    local n=0
    if z.ammo_depot_intact and cost and cost>0 then
        n=math.max(0,math.min(2,math.floor(math.min(s.formerRed[z.name],z.local_supplies or 0)/cost)))
    end
    s.recovered[z.name]={item=key,quantity=n,spent=n*(cost or 0)}
    s.formerRed[z.name]=nil
    if n>0 then
        z.local_supplies=z.local_supplies-n*cost
        credit(z,key,n)
        trigger.action.outTextForCoalition(BLUE,z.name..' | Recovered truck crates x'..n,12)
    end
    A.cargoChanged=true
end
function A.storeCrate(u)
    if not A.ready or not live(u) or u:inAir() or not still(u) then return 'Stop on the ground to store cargo.' end
    local p=u:getPoint()
    local z=locate(p)
    if not z then return 'A friendly airport or logistics depot is required.' end
    local best,crate,dist=nil,nil,75^2
    for i,a in ipairs(ctld.placed_assets) do
        if a.coalition==BLUE and a.type==ctld.AssetTypes.CARGO_CRATES and a.part_name
            and A.catalogParts[a.part_name] and a.unit_name and not a.unit_name:match('^CRG:') then
            local obj=StaticObject.getByName(a.unit_name)
            if obj and obj:isExist() and not obj:inAir() and obj:getLife()>0 and obj:getName()==a.unit_name then
                local pos=obj:getPoint()
                local d=distance(pos,p)
                if d<dist and z:isPointInsideZone(pos) then best,crate,dist=i,obj,d end
            end
        end
    end
    if not crate then return 'No registered loose crate within 75 m.' end
    local a=ctld.placed_assets[best]
    AS_TRACE.method("crossfire:25668 destroy",crate,"destroy")
    if crate:isExist() then return 'Crate still present. No stock added.' end
    table.remove(ctld.placed_assets,best)
    credit(z,a.part_name,1)
    return z.name..' received '..a.part_name
end
local function endpoint(z)
    local p=z.zone and z.zone.point
    if not p then return end
    local x,y=land.getClosestPointOnRoads('roads',p.x,p.z)
    if not x or not y then return end
    local dest={x=x,y=0,z=y}
    if z:isPointInsideZone(dest) then return dest end
end
local function drive(u,z)
    if not friendly(z) then return end
    local dest=endpoint(z)
    if not dest then return end
    local p=u:getPoint()
    local function wp(pos,mode)
        return {x=pos.x,y=pos.z,type='Turning Point',action=mode,speed=10,speed_locked=true,
            task={id='ComboTask',params={tasks={}}}}
    end
    local c=u:getGroup():getController()
    AS_TRACE.method("crossfire:25692 setTask",c,"setTask",{id='Mission',params={route={points={wp(p,'Off Road'),wp(dest,'On Road')}}}})
    return dest
end
local function hold(o,u,why)
    if live(u) then pcall(function() u:getGroup():getController():setTask({id='Hold',params={}}) end) end
    o.status,o.reason,o.resume,o.stops='held',why,nil,0
    A.cargoChanged=true
end
local function route(o,u,z)
    local ok,dest=pcall(drive,u,z)
    if not ok or not dest then return false end
    o.target,o.goal,o.status,o.reason=z.name,dest,'driving','En route to '..z.name
    o.resume,o.stops,o.idle=nil,0,0
    A.cargoChanged=true
    return true
end
local function limit(n,minimum)
    return type(n)=='number' and n>=minimum and n<=1000 and n==math.floor(n)
end
local function waiting(o,why)
    if o.status~='waiting' or o.reason~=why then A.cargoChanged=true end
    o.status,o.reason,o.target='waiting',why,o.depot
    o.quantity,o.received,o.returning,o.stops=0,nil,nil,0
end
local function refill(o,u)
    local src,dst=zone(o.origin),zone(o.depot)
    if not friendly(src) or not friendly(dst) then
        waiting(o,'Waiting for friendly depots') return
    end
    if not still(u) or not src:isPointInsideZone(u:getPoint()) then
        waiting(o,'Waiting for truck at origin') return
    end
    local c=A.config.catalog[o.sku]
    if not c or c.kind~='part' or c.item~=o.item or c.mass<=0 or o.batch*c.mass>4000 then
        waiting(o,'Catalogue changed. Stop and recreate route.') return
    end
    local from=A.state.depots[o.origin] or {}
    local to=A.state.depots[o.depot] or {}
    local inbound=0
    for _,j in pairs(A.running) do
        if j~=o and j.target==o.depot and j.item==o.item and not j.received
            and (j.status=='held' or j.status=='driving') then inbound=inbound+j.quantity end
    end
    local shortage=o.targetStock-(to[o.item] or 0)-inbound
    if shortage<=0 then waiting(o,'Target covered by stock and inbound cargo') return end
    local n=math.min(o.batch,shortage,(from[o.item] or 0)-o.keepStock)
    if n<1 then waiting(o,'Waiting for stock above the source minimum') return end
    if not route(o,u,dst) then waiting(o,'No road available. Retrying.') return end
    from[o.item]=from[o.item]-n
    o.quantity=n
end
function A.groundCommand(o,q)
    o.action=q.action
    local id=type(q.truck)=='string' and q.truck or ''
    local u=A.trucks[id]
    o.truck=id
    local job=A.running[id]
    if not live(u) then o.reason='Truck unavailable' return end
    local dest=zone(q.target)
    if q.action=='label' then
        if type(q.label)~='string' or #q.label>24 or q.label:find('[^%w _%-]') then o.reason='Invalid truck label' return end
        A.state.truckLabels[id]=q.label
        o.status,o.reason='completed','Truck label updated'
        return
    end
    if q.action=='haul' then
        local src=locate(u:getPoint())
        if job or not src or src.name~=q.origin or not still(u) or not friendly(dest) or src==dest then
            o.reason='Check truck, origin and destination' return
        end
        local c=A.config.catalog[o.sku]
        local d=A.state.depots[src.name] or {}
        local n=o.quantity
        if q.repeatRoute==true then
            if not c or c.kind~='part' or not limit(n,1) or n>12 or c.mass<=0 or n*c.mass>4000
                or not limit(q.targetStock,1) or not limit(q.keepStock,0) then
                o.reason='Invalid recurring route settings' return
            end
            o.repeatRoute,o.roundTrip=true,true
            o.origin,o.depot,o.item=src.name,dest.name,c.item
            o.batch,o.targetStock,o.keepStock=n,q.targetStock,q.keepStock
            o.trips,o.moved=0,0
            waiting(o,'Route scheduled')
            A.running[id]=o
            return
        end
        if o.sku=='empty' then n=0 o.quantity=0
        elseif not c or c.kind~='part' or n<1 or n~=math.floor(n) or n>12 or n*c.mass>4000 or (d[c.item] or 0)<n then
            o.reason='Invalid load, capacity or stock' return
        end
        o.origin=src.name
        o.roundTrip=q.roundTrip==true
        if not route(o,u,dest) then o.reason='No usable destination road' return end
        if n>0 then o.item=c.item d[c.item]=d[c.item]-n end
        A.running[id]=o
    elseif not job or job.id~=q.job then o.reason='Stale transfer'
    elseif q.action=='stop_route' and job.repeatRoute then
        job.repeatRoute=false
        if job.status=='waiting' then
            job.status,job.reason='completed','Route stopped at source'
            A.running[id]=nil
        end
        o.status,o.reason='completed','No further loads for '..id
        A.cargoChanged=true
    elseif job.status=='waiting' then o.reason='Stop the route to release this truck'
    elseif q.action=='recall' and not job.returning and friendly(zone(job.origin)) and route(job,u,zone(job.origin)) then
        job.repeatRoute=false
        job.roundTrip=false
        job.recalled=true
        o.status,o.reason='completed','Returning '..id..' to '..job.origin
    elseif q.action=='hold' and job.status=='driving' then
        hold(job,u,'Commander hold')
        o.status,o.reason='completed','Hold requested for '..id
    elseif q.action=='resume' and job.status=='held' and friendly(dest) and route(job,u,dest) then
        if job.repeatRoute and dest.name~=(job.returning and job.origin or job.depot) then job.repeatRoute=false end
        o.status,o.reason='completed','Routed '..id..' to '..dest.name
    else o.reason='Invalid truck state or route' end
end
local function progress(id,u,o)
    local dest=zone(o.target)
    if not live(u) then
        o.status,o.reason='lost',o.returning and 'Truck lost after delivery' or 'Truck lost or missing. No delivery.'
        A.running[id]=nil
        A.cargoChanged=true
    elseif o.status=='waiting' then refill(o,u)
    elseif o.status=='driving' then
        if not friendly(dest) then hold(o,u,'Destination lost. Select another friendly depot.') return end
        if o.resume and not route(o,u,dest) then hold(o,u,'Route restoration failed') return end
        local p=u:getPoint()
        local stopped=still(u)
        if stopped and dest:isPointInsideZone(p) and distance(p,o.goal)<=120^2 then
            o.stops=(o.stops or 0)+1
            if o.stops>=3 then
                if o.item and not o.received then
                    credit(dest,o.item,o.quantity)
                    o.received=o.target

                    if o.batch and o.target==o.depot then
                        o.trips=o.trips+1
                        o.moved=o.moved+o.quantity
                    end
                end
                if o.roundTrip and not o.returning and o.target~=o.origin then
                    o.returning=true
                    o.target=o.origin
                    if not route(o,u,zone(o.origin)) then hold(o,u,'Return route unavailable') end
                    return
                end
                if o.repeatRoute and o.returning and o.target==o.origin then
                    waiting(o,'Returned to source') return
                end
                o.status,o.reason='delivered',(o.returning and 'Empty return complete at ' or 'Arrived at ')..o.target
                A.running[id]=nil
                A.cargoChanged=true
            end
        else
            o.stops=0
            o.idle=stopped and (o.idle or 0)+10 or 0
            if o.idle>=180 then hold(o,u,'Stationary for 3 minutes. Retry or redirect.') end
        end
    end
end
function A.logisticsTick(defer)
    local s=A.state
    A.trucks={}
    for _,a in ipairs(ctld.placed_assets or {}) do
        if a.coalition==BLUE and a.type==ctld.AssetTypes.VEHICLES and a.asset_name==A.config.catalog.truck.item and a.unit_name then
            local u=Unit.getByName(a.unit_name)
            if live(u) and ctld.isUnpackedAsset(a.unit_name) and u:getTypeName()==a.asset_name then
                if not a.haulId then
                    s.nextTruck=s.nextTruck+1
                    a.haulId=string.format('TR-%03d',s.nextTruck)
                    A.cargoChanged=true
                end
                A.trucks[a.haulId]=u
            end
        end
    end
    local ordered={}
    for id in pairs(A.running) do ordered[#ordered+1]=id end
    table.sort(ordered)
    local moving=false
    for _,id in ipairs(ordered) do
        local job=A.running[id]
        if not defer or job.status~='waiting' then progress(id,A.trucks[id],job) end
        if job.status=='driving' then moving=true end
    end
    local rows={}
    for id,u in pairs(A.trucks) do
        local p=u:getPoint()
        local z=locate(p)
        local job=A.running[id]
        rows[id]={id=id,base=z and z.name,point=p,unit=u:getName(),job=job and job.id,stopped=still(u)}
    end
    if not A.haulStarted or (moving and timer.getTime()-(A.lastRoadSave or -30)>=30) then
        A.lastRoadSave=timer.getTime()
        A.haulStarted=true
        A.cargoChanged=true
    end
    for id in pairs(s.haulers) do if not rows[id] then A.cargoChanged=true end end
    s.haulers=rows
    A.syncTruckJobs()
end
-- Process waiting routes after the inbox so stop requests take precedence.
function A.refillRoutes()
    local ids={}
    for id,j in pairs(A.running) do if j.status=='waiting' then ids[#ids+1]=id end end
    table.sort(ids)
    for _,id in ipairs(ids) do progress(id,A.trucks[id],A.running[id]) end
    A.syncTruckJobs()
end
function A.syncTruckJobs()
    for id,row in pairs(A.state.haulers) do
        local j=A.running[id]
        row.job=j and j.id
        row.label=A.state.truckLabels[id]
    end
end
end


do
local A=Anti
function A.releaseExport(o)
    if o.loaded or o.released or o.paid then return false end
    local d=A.state.depots[o.origin]
    if not d then return false end
    d[o.item]=(d[o.item] or 0)+o.quantity
    o.released=true
    return true
end
function A.exportCommand(o,q)
    local s=A.state
    o.action=q.action
    if q.action=='cancel_export' then
        local x=s.orders[q.job]
        if not x or x.action~='export' or not (x.status=='queued' or x.status=='in_transit' or x.status=='resuming' or x.status=='loading') or not A.releaseExport(x) then
            o.reason='Pickup already loaded or unavailable' return
        end
        x.status,x.reason='cancelled','Stock released at '..x.origin
        o.status,o.reason='completed','Cancelled '..x.id:sub(1,8)
        local f=A.flights[x.id]
        A.flights[x.id]=nil
        if f then
            local g=Group.getByName(f.name)
            if g and g:isExist() then AS_TRACE.method("crossfire:25937 destroy",g,"destroy") end
        end
        return
    end
    local c=A.config.catalog[o.sku]
    local price=A.config.export_prices[o.sku]
    local n=o.quantity
    if s.moving or q.origin~=s.hq or blue_airbase.side~=coalition.side.BLUE or not c or c.kind~='part'
        or type(price)~='number' or price<=0 or price>=c.price or n~=math.floor(n) or n<1 or n>100
        or n*c.mass>18000 or (s.parts[c.item] or 0)<n then
        o.reason='HQ, item, export price, capacity or stock invalid' return
    end
    s.parts[c.item]=s.parts[c.item]-n
    s.sequence=(s.sequence or 0)+1
    o.sequence,o.origin,o.destination=s.sequence,s.hq,blue_airbase.airbase_name
    o.item,o.mass,o.proceeds=c.item,c.mass*n,price*n
    o.status,o.reason='queued','Reserved at '..s.hq
end
function A.finishExport(o,exited)
    if o.paid or o.released or o.status=='lost' then return end
    if exited and o.loaded and o.status=='departing' then
        o.paid=true
        A.post(o.proceeds,'Export',o.id)
        o.status,o.reason='sold','Supplier exited. Received $'..o.proceeds
    elseif A.releaseExport(o) then
        o.status,o.reason='failed','Pickup failed. Stock released at '..o.origin
    else
        o.status,o.reason='lost','Loaded shipment lost. No payment.'
    end
end
end

