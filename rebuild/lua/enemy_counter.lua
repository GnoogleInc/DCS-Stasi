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
function enemyAir.counterObjectives()
    local rows={}
    for id,req in pairs(enemyAir.counterRequests) do
        local site=territoryCapture.byId[req.site]
        if req.status=="p" and not enemyAir.counterSpent[id] and site and enemyAir.counterTarget(req,site) then
            rows[#rows+1]={id=id,request=req}
        end
    end
    local now=timer.getTime()
    for _,r in ipairs(rows) do
        r.score=enemyAir.rateObjective({kind="delivery",site=r.request.site,score=70},now).score
    end
    table.sort(rows,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        return tonumber(a.id)<tonumber(b.id)
    end)
    return rows
end
function enemyAir.counterObjective()
    local first=enemyAir.counterObjectives()[1]
    if first then return first.id,first.request end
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
    local picture=enemyAir.picture(now).site(req.site)
    local site=territoryCapture.byId[req.site]
    return req.status~="p" or not site or not enemyAir.counterTarget(req,site)
        or req.hold or picture.defended or picture.ground>=8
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
    local plan=enemyAir.currentPlan(now)
    local function needsSurvey(after)
        local visited=enemyAir.reconObservedVisit[req.site]
        if visited and now-visited<900 and campaignOffset+math.floor(visited-started)>=after then return false end
        for ident,air in pairs(enemyAir.manifest) do
            local base=territoryCapture.byId[air.base]
            if enemyAir.drones[air.model] and base and base.owner=="red" and air.status~="l" and air.status~="h" and air.status~="x"
                and enemyAir.states[ident]~="l" and enemyAir.states[ident]~="h" then return true end
        end
        return false
    end
    if req.ground or (current and row.ground>0) or enemyAir.counterSupport[id] then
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
        if not outcome or (not outcome.returned and (req.ground or (current and row.ground>0)))
            or (current and row.ground>0 and row.seconds>outcome.finished) then
            if overdue or (outcome and outcome.attempts>=2) then return "inconclusive" end
            if outcome and at-outcome.finished<300 then return "support-cooldown" end
            return "needs-support"
        end
        -- A returned game sortie does not establish a cleared objective.
        if needsSurvey(outcome.finished) then return overdue and "inconclusive" or "awaiting-recon" end
    elseif not current and (not req.expansion or (plan and plan.avoid==req.site)) and needsSurvey(tonumber(id)) then
        return overdue and "inconclusive" or "awaiting-recon"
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
        if req.status=="p" or enemyAir.counterGroups[id] then
            local group=enemyAir.counterGroups[id]
            local phase=group and group.groundRoute and not group.failed and not enemyAir.counterResults[id] and group.phase or enemyAir.counterStage(id,req,now)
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
    for id,item in pairs(enemyAir.counterSupport) do
        if not enemyAir.counterSpent[id] then
            parts[#parts+1]=table.concat({id,"a",item.attempts,item.finished,item.returned and 1 or 0},":")
        end
    end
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
-- Both native delivery modes consume exactly one already purchased team.
function enemyAir.counterDeploy(id,origin,now,placed,roster,dest,speed)
    local req=enemyAir.counterRequests[id]
    local target=req and territoryCapture.byId[req.site]
    if not req or req.status~="p" or enemyAir.counterSpent[id] or not target or not enemyAir.counterTarget(req,target) then return false end
    local rs,ps=garrison.airfield(origin.site)
    if not rs then return false end
    local units={}
    local name="STASI-COUNTER-"..debugSession:sub(1,8).."-"..id
    if Group.getByName(name) then return false end
    local first
    for i,kind in ipairs(roster) do
        local desc=Unit.getDescByName(kind)
        if not desc or desc.category~=Unit.Category.GROUND_UNIT then return false end
        local point=garrison.position(origin,40+i,placed,rs,ps)
        if not point then return false end
        first=first or point
        placed[#placed+1]=point
        units[#units+1]={name=name.."-"..i,type=kind,x=point.x,y=point.z,heading=0,skill="Excellent",playerCanDrive=false}
    end
    enemyAir.counterSpent[id]=true;checkpointRequested=true
    local expected={}
    for _,u in ipairs(units) do expected[u.name]=u.type end
    local record={site=req.site,name=name,uncertain=true,expected=expected,started=now,expansion=req.expansion,
        groundRoute=dest~=nil,destination=dest,speed=speed,phase=dest and "ground-verifying" or nil}
    enemyAir.counterGroups[id]=record
    local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,first,dest,speed)
    if not ok or not g then record.failed=true;enemyAir.counterResults[id]="u";warn("red counterattack team unverified "..id) end
    return true
end
local infantry={"Infantry AK","Infantry AK","Infantry AK","Infantry AK"}
function enemyAir.counterLand(f,now)
    local req=enemyAir.counterRequests[f.counterId]
    local site=req and (garrison.sites[req.site] or garrison.neutral[req.site])
    if site and enemyAir.counterDeploy(f.counterId,site,now,{f.dest},infantry) then
        f.delivered=true
        local group=enemyAir.counterGroups[f.counterId]
        if group then group.deliveryFlight=f end
        return true
    end
    return false
end
-- Ordinary simulator ground waypoints; DCS handles driving/pathfinding.
-- Keep expansion infantry identical so successful teams remain adoptable.
function enemyAir.counterGround(id,now)
    local req=enemyAir.counterRequests[id]
    if not req or enemyAir.counterStage(id,req,now)~="ready" then return false end
    local target=garrison.sites[req.site] or garrison.neutral[req.site]
    if not target then return false end
    local rs,ps=garrison.airfield(target.site)
    if not rs then return false end
    local dest=garrison.position(target,60,{},rs,ps)
    if not dest then return false end
    local candidates={}
    local radius=req.expansion and 2000 or 16000
    local plan=enemyAir.currentPlan(now)
    for _,origin in pairs(territoryCapture.byId) do
        if origin.owner=="red" and origin.id~=req.site
            and not (Fleet.services and Fleet.services.closed(origin.id,"w"))
            and not (plan and plan.mode=="defend" and origin.id==plan.site) then
            local d=distance(origin,target.site)
            if d<=radius^2 then
                local picture=enemyAir.picture(now).site(origin.id)
                local cost=math.sqrt(d)+math.min(5,picture.ground)*1500+(picture.defended and 5000 or 0)
                candidates[#candidates+1]={site=origin,d=cost}
            end
        end
    end
    table.sort(candidates,function(a,b)if a.d~=b.d then return a.d<b.d end;return a.site.id<b.site.id end)
    for i=1,math.min(3,#candidates) do
        local origin=candidates[i].site
        local roster=req.expansion and infantry or {"BTR-80","Ural-375"}
        if enemyAir.counterDeploy(id,{site=origin},now,{},roster,dest,req.expansion and 2 or 10) then return true end
    end
    return false
end
-- Keep the same paid group. Two bounded retries for a stalled movement,
-- first using roads where available, then a different clear arrival point.
function enemyAir.counterProgress(r,site,g,points,present,now,mutate)
    if r.uncertain then r.phase="ground-verifying";return false end
    if present then r.phase="ground-holding";r.lastMove=now;return false end
    local nearest,best
    for _,p in ipairs(points) do
        if garrison.inside(site,p) then r.phase="ground-contested";r.lastMove=now;return false end
        local d=distance(p,r.destination)
        if not nearest or d<best then nearest=p;best=d end
    end
    if not nearest then return false end
    if not r.sample or distance(nearest,r.sample)>40^2 then
        r.sample={x=nearest.x,z=nearest.z};r.lastMove=now;r.phase="ground-moving"
        return false
    end
    if now-r.lastMove<120 then return false end
    r.phase="ground-stalled"
    if not mutate or (r.retries or 0)>=2 or g:getID()~=r.groupId then return false end
    for _,u in pairs(g:getUnits() or {}) do
        if u:isExist() and (r.unitIds[u:getName()]~=u:getID() or u:getCoalition()~=coalition.side.RED or u:getPlayerName()) then return false end
    end
    local controller=g:getController()
    if not controller then return false end
    r.retries=(r.retries or 0)+1;r.lastMove=now
    local dest=r.destination
    if r.retries==2 or r.expansion then
        local rs,ps=garrison.airfield(site)
        if rs then dest=garrison.position({site=site},60+r.retries,{},rs,ps) or dest end
    end
    local route=Fleet.ground.movementRoute(nearest,dest,r.speed,not r.expansion and r.retries==1)
    if controller:setTask({id="Mission",params={route={points=route}}})~=false then
        r.phase="ground-rerouting";r.destination=dest
    end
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
                r.uncertain=false;r.groupId=verified:getID();r.unitIds={}
                if r.deliveryFlight then
                    r.deliveryFlight.dutyVerified=true;r.deliveryFlight=nil
                end
                for _,u in pairs(verified:getUnits() or {}) do
                    if u:isExist() and r.expected[u:getName()] then r.unitIds[u:getName()]=u:getID() end
                end
                log("red "..(r.expansion and "expansion" or "counterattack").." team deployed "..id.." site "..r.site)
            elseif now-r.started>=40 then r.failed=true;enemyAir.counterResults[id]="u";checkpointRequested=true;warn("red counterattack team unverified "..id) end
        end
        local g=Group.getByName(r.name)
        local points={}
        if site and enemyAir.counterTarget(r,site) and site.openingOwner~="blue" and g and g:isExist() and not r.uncertain and g:getID()==r.groupId then
            for _,u in pairs(g:getUnits() or {}) do
                if u:isExist() and r.unitIds[u:getName()]==u:getID() and u:getLife()>0 and u:getCoalition()==coalition.side.RED and not u:inAir() then points[#points+1]=u:getPoint() end
            end
        end
        if not r.uncertain and not enemyAir.counterResults[id] and now-r.started>=1800 then
            enemyAir.counterResults[id]="u";checkpointRequested=true
        end
        local open=not r.failed and not enemyAir.counterResults[id]
        local present=open and site and Fleet.territory.uncontested(site,points,blue,garrison.inside)
        if open and r.groundRoute and site then
            local ok,issued=pcall(enemyAir.counterProgress,r,site,g,points,present,now,mutate)
            if not ok then warn("Red movement review "..tostring(issued));return true end
            if issued then return true end
        end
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

