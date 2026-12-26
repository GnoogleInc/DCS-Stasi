-- One mission-clock picture for all Red decision queues. No player roster.
-- A host priority is a request for attention, never proof of enemy presence.
function enemyAir.picture(now)
    local current=enemyAir.pictureCache
    if current and current.now==now then return current end
    local plan=enemyAir.currentPlan(now)
    local at=campaignOffset+math.floor(now-started)
    local board={now=now,at=at,plan=plan,sites={},routes={}}
    local function site(id)
        local row=board.sites[id]
        if not row then
            row={id=id,focus=plan and plan.site==id,predicted=plan and plan.prediction==id,
                avoid=plan and plan.avoid==id,probe=plan and plan.probe==id,
                defended=enemyAir.hasDefence(id,at),air=0,ground=0,confidence=0}
            board.sites[id]=row
        end
        return row
    end
    board.site=site
    for id,r in pairs(enemyAir.intel) do
        local age=at-r.seconds
        if age>=0 and age<900 then
            local s=site(id)
            s.air=r.air or 0;s.ground=r.ground or 0
            s.confidence=math.floor((900-age)*100/900)
            s.radar=r.radar and now>=r.radar.at and now-r.radar.at<=120
            s.defended=s.defended or (r.airDefence or 0)>0
        end
    end
    for key,req in pairs(enemyAir.counterRequests) do
        if req.status=="p" and not enemyAir.counterSpent[key] then
            local s=site(req.site)
            s.paid=true;s.wait=math.max(s.wait or 0,math.min(12,math.floor(math.max(0,at-tonumber(key))/60)))
        end
    end
    enemyAir.pictureCache=board
    return board
end

-- The same rating drives nomination, grant dispatch, surveying and deliveries.
-- Preserve an available first patrol even during intense activity.
function enemyAir.rateObjective(o,now)
    if not o.site or o.site==0 or o.reason=="baseline-coverage" then return o end
    local s=enemyAir.picture(now).site(o.site)
    local score,why=o.score,o.reason
    if s.focus then score=score+9 elseif s.predicted then score=score+5 end
    if s.paid and o.kind~="cap" then score=score+3+s.wait end
    if o.kind=="recon" then
        if s.defended and not s.radar then score=score+18;why="refresh-defence-report"
        elseif s.avoid then score=score+16;why="review-failed-operation"
        elseif s.predicted then score=score+16;why="predicted-activity"
        elseif s.focus then score=score+18;why="commander-survey"
        elseif s.confidence>70 then score=score-12 end
    elseif o.kind=="qrf" then
        score=score+math.min(12,s.air*3)
        if s.probe and s.air<=1 and not (o.target and (o.target.sustained or o.target.alert)) then
            score=score-18;why="possible-diversion"
        elseif s.air>=2 then why="multiple-contacts" end
    elseif o.kind=="sead" then
        if s.paid then score=score+17;why="unblock-operation"
        elseif s.radar then score=score+9;why="recent-radar" end
    elseif o.kind=="strike" then
        score=score+math.floor(s.confidence/10)+math.min(6,s.ground)-math.min(12,s.air*4)
        if s.avoid and not s.paid then score=score-14 end
    elseif o.kind=="delivery" and s.focus then why="commander-delivery" end
    o.score=math.min(99,math.max(1,score));o.reason=why
    return o
end

-- Use the same observed map exclusions as the final waypoint solver.
-- Cache geometric cost per field and destination for this decision pass.
function enemyAir.travelCost(base,dest,now,assignment)
    local board=enemyAir.picture(now)
    local key=assignment and assignment.seadId and assignment or dest
    local routes=board.routes[key]
    if not routes then routes={};board.routes[key]=routes end
    if routes[base]~=nil then return routes[base] end
    local zones=enemyAir.routeZones(now,assignment)
    local length=math.sqrt(distance(base,dest))
    local cost=length+enemyAir.routeMargin(base,dest,zones)
    for _,o in ipairs(zones) do
        if not enemyAir.gameSegmentClear(base,dest,{o},true) then
            cost=cost+o.radius*3
        end
    end
    routes[base]=cost
    return cost
end

function enemyAir.operationUrgency(site,now,request)
    if request and enemyAir.routeUrgency(request,now)=="priority" then return "priority" end
    if site then
        local row=enemyAir.picture(now).site(site)
        if row.paid or row.focus then return "priority" end
    end
    return "routine"
end

-- A blocked site centre can still be surveyed from inside its observation
-- radius. Never grant an exclusion override or mark a survey complete here.
function enemyAir.surveyPoint(site,zones)
    if enemyAir.gameSegmentClear(site,site,zones,false) then return site end
    local best,margin
    for k=0,11 do
        local angle=k*math.pi/6
        local p={id=site.id,x=site.x+5750*math.cos(angle),z=site.z+5750*math.sin(angle)}
        if enemyAir.gameSegmentClear(p,p,zones,false) then
            local cost=enemyAir.routeMargin(p,p,zones)
            if not best or cost<margin then best,margin=p,cost end
        end
    end
    return best
end
