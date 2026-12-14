-- Game-only transport of purchased site upgrade kits.
enemyAir.nextDelivery=0
function enemyAir.deliveryPoint(r,rad)
    local rs,ps=garrison.airfield(r.site)
    if not rs then return nil end
    for index=20,32 do
        local p=garrison.position(r,index,{},rs,ps)
        if p and clear(p,math.max(rad,30)) then return p end
    end
end
function enemyAir.launchDelivery(r,site,now,counterId)
    local b=enemyAir.home(r)
    local info=spec(r.model)
    if not b or not info or info.mode~="helicopter" then return false end
    local stand=Parking.choose(rows(b),{},info.mode,info.rad,clear)
    if not stand then return false end
    local dest=enemyAir.deliveryPoint(site,info.rad)
    if not dest then return false end
    local home=b:getPoint()
    local altitude=math.max(home.y,dest.y)+500
    for i=0,20 do
        local t=i/20
        altitude=math.max(altitude,land.getHeight({x=home.x+(dest.x-home.x)*t,y=home.z+(dest.z-home.z)*t})+300)
    end
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    local function tasks(landing)
        local list={{number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}}
        if landing then list[2]={number=2,enabled=true,auto=false,id="Land",params={point={x=dest.x,y=dest.z},durationFlag=true,duration=120}} end
        return {id="ComboTask",params={tasks=list}}
    end
    local route={
        {type="TakeOffParking",action="From Parking Area",airdromeId=b:getID(),x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=0,task=tasks()},
        {type="Turning Point",action="Turning Point",x=dest.x,y=dest.z,alt=altitude,alt_type="BARO",speed=55,task=tasks(true)},
        {type="Land",action="Landing",airdromeId=b:getID(),x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=30,task=tasks()}}
    local data={name=groupName,task="Transport",lateActivation=false,uncontrolled=false,route={points=route},
        units={{name=name,type=r.model,skill="High",parking=stand.id,x=stand.x,y=stand.z,alt=stand.y,speed=0,
        onboard_num=string.format("%03d",enemyAir.serial%999+1),
        payload={pylons={},fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=0}}}}
    enemyAir.hold(r.id,{name=name,group=groupName,delivery=true},"native transport launch pending")
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,Group.Category.HELICOPTER,data)
    if not ok or not g then warn("Red transport launch failed "..r.id.." "..tostring(g));return true end
    local unit=g:getUnit(1)
    if not unit or not unit:isExist() or unit:getName()~=name or unit:getTypeName()~=r.model or unit:getCoalition()~=coalition.side.RED then
        warn("Red transport identity unverified "..r.id);return true
    end
    local controller=g:getController()
    if not controller then return true end
    controller:setOption(AI.Option.Air.id.ROE,AI.Option.Air.val.ROE.WEAPON_HOLD)
    for _,entry in pairs(unit:getAmmo() or {}) do
        if entry.count and entry.count>0 then
            warn("Red upgrade transport payload not empty "..r.id)
            pcall(function()g:destroy()end);return true
        end
    end
    enemyAir.flights[r.id]={id=r.id,base=r.base,name=name,group=groupName,unitId=unit:getID(),started=now,
        delivery=site.site.id,dest=dest,delivered=false,counterId=counterId}
    enemyAir.quarantine[r.id]=nil
    enemyAir.change(r.id,"t")
    log("red upgrade delivery launched "..r.id.." site "..site.site.id)
    return true
end
function enemyAir.deliveryObserve(r,u,now,mutate)
    if not r.delivery or r.delivered or not r.airborne or u:inAir() then r.deliveryStopped=nil;return end
    local p,v=u:getPoint(),u:getVelocity()
    local site=garrison.sites[r.delivery]
    if not site or site.site.owner~=(r.counterId and "blue" or "red") or not p or not v or distance(p,r.dest)>150^2 or
        v.x*v.x+v.y*v.y+v.z*v.z>4 or math.abs(p.y-land.getHeight({x=p.x,y=p.z}))>10 then
        r.deliveryStopped=nil;return
    end
    r.deliveryStopped=r.deliveryStopped or now
    if now-r.deliveryStopped>=20 and r.counterId then
        if mutate and enemyAir.counterLand(r,now) then return true end
    elseif now-r.deliveryStopped>=20 and enemyAir.upgrades[r.delivery]=="p" then
        if enemyAir.installUpgrade(r.delivery,false,true) then
            r.delivered=true;checkpointRequested=true
            log("red upgrade delivery verified "..r.id.." site "..r.delivery)
        end
    end
end
function enemyAir.deliveryPoll(players,now,mutate)
    if not mutate or not enemyAir.startupPublished or not enemyAir.synced or now<enemyAir.nextDelivery then return false end
    enemyAir.nextDelivery=now+120
    local _,_,heldDelivery=enemyAir.quarantineCount()
    if heldDelivery>0 then return false end
    for _,flight in pairs(enemyAir.flights) do if flight.delivery then return false end end
    local candidates={}
    if enemyAir.counterGroupCount()<4 then
        for id,req in pairs(enemyAir.counterRequests) do
            local r=garrison.sites[req.site]
            local occupied=false
            for _,g in pairs(enemyAir.counterGroups) do if g.site==req.site then occupied=true;break end end
            if req.status=="p" and not enemyAir.counterSpent[id] and r and r.site.owner=="blue" and not occupied then
                candidates[#candidates+1]={site=req.site,counter=id}
            end
        end
    end
    table.sort(candidates,function(a,b)return tonumber(a.counter)<tonumber(b.counter)end)
    local sites={}
    for id,status in pairs(enemyAir.upgrades) do
        local r=garrison.sites[id]
        if status=="p" and not enemyAir.upgradeApplied[id] and r and r.site.owner=="red" and
            (r.phase=="dormant" or r.phase=="active") then sites[#sites+1]=id end
    end
    table.sort(sites)
    for _,id in ipairs(sites) do candidates[#candidates+1]={site=id} end
    for _,candidate in ipairs(candidates) do
        local available={}
        for ident,row in pairs(enemyAir.manifest) do
            if row.model=="Mi-8MT" and (row.status=="a" or row.status=="t") and not enemyAir.states[ident] and now>=(enemyAir.cooldown[ident] or 0) then
                available[#available+1]=row
            end
        end
        table.sort(available,function(a,b)return tonumber(a.id)<tonumber(b.id)end)
        for _,row in ipairs(available) do
            if enemyAir.launchDelivery(row,garrison.sites[candidate.site],now,candidate.counter) then return true end
        end
    end
    return false
end
