-- Native DCS counterattack groups: finite paid scenario units, no free respawn.
enemyAir.counterRequests={}
enemyAir.counterSpent={}
enemyAir.counterResults={}
enemyAir.counterGroups={}
enemyAir.counterHolds={}
function enemyAir.counterTarget(req,site)
    return site.owner=="neutral" or (not req.expansion and site.owner=="blue")
end
-- Shared game objective for the existing reconnaissance, ground-sortie and
-- delivery schedulers. No new aircraft or unit types, and no synthetic wins.
enemyAir.counterSupport={}
enemyAir.reconObservedVisit={}
function enemyAir.counterObjective()
    local best,selected
    for id,req in pairs(enemyAir.counterRequests) do
        local site=territoryCapture.byId[req.site]
        if req.status=="p" and not enemyAir.counterSpent[id] and site and enemyAir.counterTarget(req,site)
            and (not best or tonumber(id)<tonumber(best)) then best,selected=id,req end
    end
    return best,selected
end
function enemyAir.counterAbort(id,why)
    local req=enemyAir.counterRequests[id]
    if not req or req.status~="p" or enemyAir.counterSpent[id] then return false end
    enemyAir.counterSpent[id]=true;enemyAir.counterResults[id]="u"
    checkpointRequested=true
    log("red operation inconclusive "..id.." "..why)
    return true
end
function enemyAir.counterFlightOutcome(r,state)
    if r.counterId and not r.delivered and not r.retryDeparture then
        enemyAir.counterAbort(r.counterId,"transport did not deliver")
    end
    if r.operationId and not r.retryDeparture then
        local item=enemyAir.counterSupport[r.operationId] or {attempts=0}
        item.attempts=item.attempts+1
        item.finished=campaignOffset+math.floor(timer.getTime()-started)
        item.returned=not state and not r.earlyReturn and not r.retryDeparture
        enemyAir.counterSupport[r.operationId]=item
        checkpointRequested=true
    end
end
function enemyAir.counterBlocked(req,now)
    if not req then return true end
    local at=campaignOffset+math.floor(now-started)
    local row=enemyAir.intel[req.site]
    local current=row and at>=row.seconds and at-row.seconds<900
    local site=territoryCapture.byId[req.site]
    return req.status~="p" or not site or not enemyAir.counterTarget(req,site)
        or req.hold or enemyAir.hasDefence(req.site,at) or (current and row.ground>=8)
end
function enemyAir.counterStage(id,req,now,skip)
    if not req or req.status~="p" or enemyAir.counterSpent[id] then return "resolved" end
    local site=territoryCapture.byId[req.site]
    if not site or not enemyAir.counterTarget(req,site) then return "resolved" end
    local at=campaignOffset+math.floor(now-started)
    for _,flight in pairs(enemyAir.flights) do
        if flight.counterId==id then return "transport" end
    end
    for _,flight in pairs(enemyAir.pendingSpawn) do
        if flight.counterId==id then return "transport" end
    end
    local row=enemyAir.intel[req.site]
    local current=row and at>=row.seconds and at-row.seconds<900
    local overdue=at-tonumber(id)>=3600
    if enemyAir.counterBlocked(req,now) then return overdue and "inconclusive" or "held-threat" end
    if req.ground or (current and row.ground>0) then
        for _,flight in pairs(enemyAir.flights) do
            if flight.strikeSite==req.site and not flight.retiring then return "support-active" end
        end
        for _,flight in pairs(enemyAir.pendingSpawn) do
            if flight.strikeSite==req.site then return "support-active" end
        end
        for other,job in pairs(enemyAir.assignments) do
            if other~=skip and enemyAir.requests[other] and job.kind=="strike" and job.site==req.site then return "support-active" end
        end
        local outcome=enemyAir.counterSupport[id]
        -- A completed sortie is an attempt, not proof of a cleared objective.
        -- New positive opposition after it requires a fresh decision.
        if not outcome or not outcome.returned or (current and row.ground>0 and row.seconds>outcome.finished) then
            if overdue or (outcome and outcome.attempts>=2) then return "inconclusive" end
            if outcome and at-outcome.finished<300 then return "support-cooldown" end
            return "needs-support"
        end
    elseif not req.expansion and not current then
        -- If an owned reconnaissance aircraft exists, give it the objective
        -- before sending the already-purchased ground team into an unknown area.
        local canRecon=false
        for ident,air in pairs(enemyAir.manifest) do
            local base=territoryCapture.byId[air.base]
            if enemyAir.drones[air.model] and base and base.owner=="red" and air.status~="l" and air.status~="h" and air.status~="x"
                and enemyAir.states[ident]~="l" and enemyAir.states[ident]~="h" then canRecon=true;break end
        end
        local visited=enemyAir.reconObservedVisit[req.site]
        if canRecon and (not visited or now-visited>=900) then return overdue and "inconclusive" or "awaiting-recon" end
    end
    return "ready"
end
function enemyAir.counterReview(now)
    for id,req in pairs(enemyAir.counterRequests) do
        if enemyAir.counterStage(id,req,now)=="inconclusive" then
            enemyAir.counterAbort(id,"operation did not meet readiness conditions")
        end
    end
end
function enemyAir.reportCounterPlans(now,at)
    for id,req in pairs(enemyAir.counterRequests) do
        if req.status=="p" then
            local phase=enemyAir.counterStage(id,req,now)
            local outcome=enemyAir.counterSupport[id]
            log("red operation "..debugSession.." "..id.." "..req.site.." "..at.." "..phase.." "..(outcome and outcome.attempts or 0))
        end
    end
end
function territoryCapture.counterPending(site)
    local target=territoryCapture.byId[site]
    for _,r in pairs(enemyAir.counterGroups) do
        if r.site==site and target and not r.failed then
            local g=Group.getByName(r.name)
            if g and g:isExist() then
                for _,u in pairs(g:getUnits() or {}) do
                    if u:isExist() and u:getLife()>0 and not u:inAir() and garrison.inside(target,u:getPoint()) then return true end
                end
            end
        end
    end
    return false
end
function enemyAir.counterWire()
    local parts={}
    for id in pairs(enemyAir.counterSpent) do
        local result=enemyAir.counterResults[id]
        parts[#parts+1]=id..(result and ":"..result or "")
    end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.counterGroupCount()
    local n=0
    for id,r in pairs(enemyAir.counterGroups) do
        local g=Group.getByName(r.name)
        if g and g:isExist() then n=n+1
        elseif not r.uncertain or r.failed then
            enemyAir.counterGroups[id]=nil
            if not enemyAir.counterResults[id] then enemyAir.counterResults[id]="u";checkpointRequested=true end
        else n=n+1 end
    end
    return n
end
function enemyAir.counterLand(f,now)
    local id=f.counterId
    local req=enemyAir.counterRequests[id]
    local site=req and (garrison.sites[req.site] or garrison.neutral[req.site])
    if not req or req.status~="p" or enemyAir.counterSpent[id] or not site or not enemyAir.counterTarget(req,site.site) or enemyAir.counterGroupCount()>=4 then return false end
    local rs,ps=garrison.airfield(site.site)
    if not rs then return false end
    local units,placed={}, {f.dest}
    local name="STASI-COUNTER-"..debugSession:sub(1,8).."-"..id
    if Group.getByName(name) then return false end
    local desc=Unit.getDescByName("Infantry AK")
    if not desc or desc.category~=Unit.Category.GROUND_UNIT then return false end
    for i=1,4 do
        local point=garrison.position(site,40+i,placed,rs,ps)
        if not point then return false end
        placed[#placed+1]=point
        units[#units+1]={name=name.."-"..i,type="Infantry AK",x=point.x,y=point.z,heading=0,skill="Average",playerCanDrive=false}
    end
    -- Spend the purchased team once, including ambiguous native outcomes.
    enemyAir.counterSpent[id]=true;f.delivered=true;checkpointRequested=true
    local expected={}
    for _,u in ipairs(units) do expected[u.name]=u.type end
    local record={site=req.site,name=name,uncertain=true,expected=expected,started=now,expansion=req.expansion}
    enemyAir.counterGroups[id]=record
    local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,placed[2])
    if not ok or not g then record.failed=true;enemyAir.counterResults[id]="u";warn("red counterattack team unverified "..id) end
    return true
end
function enemyAir.counterCapturePoll(players,now,mutate)
    if not enemyAir.synced or not next(players) then enemyAir.counterHolds={};return false end
    if now<(enemyAir.counterNextCheck or 0) then return false end
    enemyAir.counterNextCheck=now+5
    enemyAir.counterGroupCount()
    local ok,blue=pcall(territoryCapture.ground,BLUE)
    if not ok then return false end
    for id,r in pairs(enemyAir.counterGroups) do
        local site=territoryCapture.byId[r.site]
        if r.uncertain and not r.failed and now-r.started>=10 then
            local verified=Fleet.ground.verify(r.name,r.expected,coalition.side.RED)
            if verified then
                r.uncertain=false;r.unitIds={}
                for _,u in pairs(verified:getUnits() or {}) do
                    if u:isExist() and r.expected[u:getName()] then r.unitIds[u:getName()]=u:getID() end
                end
                log("red "..(r.expansion and "expansion" or "counterattack").." team deployed "..id.." site "..r.site)
            elseif now-r.started>=40 then r.failed=true;enemyAir.counterResults[id]="u";checkpointRequested=true;warn("red counterattack team unverified "..id) end
        end
        local g=Group.getByName(r.name)
        local points={}
        if site and enemyAir.counterTarget(r,site) and site.openingOwner~="blue" and site.kind~="airbase" and g and g:isExist() and not r.uncertain then
            for _,u in pairs(g:getUnits() or {}) do
                if u:isExist() and r.unitIds[u:getName()]==u:getID() and u:getLife()>0 and u:getCoalition()==coalition.side.RED and not u:inAir() then points[#points+1]=u:getPoint() end
            end
        end
        if not r.uncertain and not enemyAir.counterResults[id] and now-r.started>=1800 then
            enemyAir.counterResults[id]="u";checkpointRequested=true
        end
        local present=site and Fleet.territory.uncontested(site,points,blue,garrison.inside)
        if Fleet.territory.hold(enemyAir.counterHolds,id,present,now,territoryCapture.holdSeconds) and mutate then
            local reserve=garrison.neutral[site.id]
            local adopt=r.expansion and reserve and not garrison.sites[site.id] and garrison.remaining(reserve)==#reserve.units
            if territoryCapture.transfer(site,"red",adopt) then
                enemyAir.counterResults[id]="w";checkpointRequested=true
                enemyAir.counterHolds[id]=nil
                if adopt then
                    -- Adopt the exact delivered team into the persistent
                    -- garrison. No replacement team or bonus defenders.
                    local guard=garrison.sites[site.id]
                    guard.name=r.name;guard.groupId=g:getID();guard.expected={};guard.started=now-10;guard.phase="active"
                    for i=1,#guard.units do
                        local name=r.name.."-"..i
                        guard.expected[name]={token=site.id..":"..i,kind=guard.units[i],id=r.unitIds[name]}
                    end
                    enemyAir.counterGroups[id]=nil
                end
                return true
            end
        end
    end
    return false
end

