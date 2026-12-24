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
    if Fleet and Fleet.services and Fleet.services.closed(r.base,"w") then return false end
    if enemyAir.samHoldActive and enemyAir.samHoldActive(site.site.id,now) then return false end
    local b=enemyAir.home(r)
    local info=spec(r.model)
    if not b or not info or info.mode~="helicopter" then return false end
    local dest=enemyAir.deliveryPoint(site,info.rad)
    if not dest then return false end
    local home=b:getPoint()
    local stand,departure,mode=enemyAir.departure(b,info,r.id,0,dest.x,dest.z,nil)
    if not stand then return false end
    local plan=enemyAir.planWaypoints(info,"delivery","routine",stand,dest,home,false,{now=now})
    if not plan then return false end
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    local function tasks(landing)
        local list={{number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}}
        if landing then list[2]={number=2,enabled=true,auto=false,id="Land",params={point={x=dest.x,y=dest.z},durationFlag=true,duration=120}} end
        return {id="ComboTask",params={tasks=list}}
    end
    local start,work,finish=tasks(),tasks(true),tasks()
    departure.task=start
    local route=enemyAir.sortieRoute(departure,dest,home,b:getID(),plan,start,work,finish)
    local data={name=groupName,x=stand.x,y=stand.z,task="Transport",lateActivation=false,uncontrolled=false,route={points=route},
        units={{name=name,type=r.model,skill="Excellent",parking=stand.id,x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=departure.speed,heading=stand.heading,
        callsign=100+enemyAir.serial%900,onboard_num=string.format("%03d",enemyAir.serial%999+1),
        payload={pylons={},fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=0}}}}
    return enemyAir.beginSpawn(r,{name=name,group=groupName,departure=mode,departurePoint=stand,waypointPlan=plan,delivery=site.site.id,dest=dest,
        delivered=false,counterId=counterId,dutyTracked=true,missionTasks={start=start,work=work,finish=finish}},data,Group.Category.HELICOPTER,now)
end
function enemyAir.deliveryObserve(r,u,now,mutate)
    if not r.delivery or r.returning or r.delivered or not r.airborne or u:inAir() then r.deliveryStopped=nil;return end
    local p,v=u:getPoint(),u:getVelocity()
    local site=garrison.sites[r.delivery] or garrison.neutral[r.delivery]
    local req=r.counterId and enemyAir.counterRequests[r.counterId]
    if not site or (r.counterId and enemyAir.counterBlocked(req,now)) or (not req and site.site.owner~="red") or not p or not v or distance(p,r.dest)>150^2 or
        v.x*v.x+v.y*v.y+v.z*v.z>4 or math.abs(p.y-land.getHeight({x=p.x,y=p.z}))>10 then
        r.deliveryStopped=nil;return
    end
    r.deliveryStopped=r.deliveryStopped or now
    if now-r.deliveryStopped>=20 and r.counterId then
        if mutate and enemyAir.counterLand(r,now) then return true end
    elseif now-r.deliveryStopped>=20 and enemyAir.upgrades[r.delivery]=="p" then
        if enemyAir.installUpgrade(r.delivery,false,true) then
            r.delivered=true;r.dutyVerified=true;checkpointRequested=true
            log("red upgrade delivery verified "..r.id.." site "..r.delivery)
        end
    end
end
function enemyAir.deliveryPoll(players,now,mutate)
    if not mutate or not enemyAir.startupPublished or not enemyAir.synced or now<enemyAir.nextDelivery then return false end
    enemyAir.nextDelivery=now+120
    enemyAir.counterReview(now)
    local reserved,reservedSites={},{}
    for _,flights in ipairs({enemyAir.flights,enemyAir.pendingSpawn,enemyAir.quarantine or {}}) do
        for _,flight in pairs(flights) do
            if flight.delivery then
                if flight.counterId then reserved[flight.counterId]=true end
                reservedSites[flight.delivery]=true
            end
        end
    end
    local candidates={}
    do
        enemyAir.counterGroupCount()
        for id,req in pairs(enemyAir.counterRequests) do
            local r=garrison.sites[req.site] or garrison.neutral[req.site]
            local occupied=reserved[id] == true or reservedSites[req.site] == true
            for _,g in pairs(enemyAir.counterGroups) do if g.site==req.site then occupied=true;break end end
            if req.status=="p" and not enemyAir.counterSpent[id] and r and enemyAir.counterTarget(req,r.site) and not occupied then
                local phase=enemyAir.counterStage(id,req,now)
                if phase=="ready" then candidates[#candidates+1]={site=req.site,counter=id,kind="delivery",score=90,reason="paid-operation"}
                elseif phase=="inconclusive" then enemyAir.counterAbort(id,"support attempts exhausted") end
            end
        end
    end
    table.sort(candidates,function(a,b)return tonumber(a.counter)<tonumber(b.counter)end)
    local sites={}
    for id,status in pairs(enemyAir.upgrades) do
        local r=garrison.sites[id]
        if not reservedSites[id] and status=="p" and (enemyAir.upgradeApplied[id] or 0)<#enemyAir.upgradeSources[id] and r and r.site.owner=="red" and
            (r.phase=="dormant" or r.phase=="cleared") then sites[#sites+1]=id end
    end
    table.sort(sites)
    for _,id in ipairs(sites) do candidates[#candidates+1]={site=id,kind="delivery",score=45,reason="paid-upgrade"} end
    local plan=enemyAir.currentPlan(now)
    if plan then
        for _,candidate in ipairs(candidates) do
            if candidate.site==plan.site then candidate.score=candidate.counter and 98 or 95
            elseif not candidate.counter and candidate.site==plan.prediction then candidate.score=60 end
        end
    end
    enemyAir.objectiveOrder(candidates)
    enemyAir.objectiveNote("logistics",candidates)
    for _,candidate in ipairs(candidates) do
        if candidate.counter and enemyAir.counterGround(candidate.counter,now) then
            candidate.status="selected";candidate.reason="paid-ground-movement"
            enemyAir.objectiveNote("logistics",candidates);return true
        end
        do
            local available={}
            for ident,row in pairs(enemyAir.manifest) do
                if row.model=="Mi-8MT" and (row.status=="a" or row.status=="t") and (not enemyAir.relocated[ident] or enemyAir.relocated[ident]==row.base) and not enemyAir.states[ident] and not enemyAir.pendingSpawn[ident] and not enemyAir.flights[ident] and not (enemyAir.quarantine or {})[ident] and now>=(enemyAir.cooldown[ident] or 0) and now>=(enemyAir.modelRetry[row.model] or 0) then
                    available[#available+1]=row
                end
            end
            local record=garrison.sites[candidate.site] or garrison.neutral[candidate.site]
            local target=record.site
            table.sort(available,function(a,b)
                local sa,sb=territoryCapture.byId[a.base],territoryCapture.byId[b.base]
                local da=sa and distance(sa,target) or math.huge
                local db=sb and distance(sb,target) or math.huge
                if da~=db then return da<db end
                return tonumber(a.id)<tonumber(b.id)
            end)
            for _,row in ipairs(available) do
                if enemyAir.launchDelivery(row,record,now,candidate.counter) then candidate.status="selected";enemyAir.objectiveNote("logistics",candidates);return true end
            end
            candidate.status=#available==0 and "no-ready-aircraft" or "native-unavailable"
        end
    end
    enemyAir.objectiveNote("logistics",candidates)
    return false
end

