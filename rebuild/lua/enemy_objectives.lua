-- Shared game objective selection. Existing native controllers, paid grants,
-- and capacity checks remain authoritative; this module never spawns units.
enemyAir.objectiveNotes={}
enemyAir.reviewVisits={}
function enemyAir.objectiveOrder(rows)
    table.sort(rows,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        if a.site~=b.site then return a.site<b.site end
        return a.kind<b.kind
    end)
    return rows
end
function enemyAir.objectiveNote(domain,rows)
    local notes={}
    for i=1,math.min(8,#rows) do
        local r=rows[i]
        notes[i]={kind=r.kind,site=r.site,score=r.score,status=r.status or "candidate",reason=r.reason}
    end
    enemyAir.objectiveNotes[domain]=notes
end
-- Rank paid requests by current game assignment, not airframe purchase ID.
-- Native registering flights already occupy coverage; unpaid requests do not.
function enemyAir.paidQueue(ids,now)
    local nativeCaps=enemyAir.coverage(nil,true)
    local rows={}
    local baseline=false
    for _,id in ipairs(ids) do
        local job=enemyAir.assignments[id]
        if job and enemyAir.requests[id] then
            local score,reason=30,"reserve-coverage"
            if job.kind=="cap" and nativeCaps==0 then score,reason=100,"baseline-coverage";baseline=true
            elseif job.kind=="qrf" then score,reason=80,"reported-disturbance"
            elseif job.kind=="sead" then score,reason=78,"confirmed-radar"
            elseif job.opening then score,reason=95,"opening-order"
            elseif job.kind=="strike" then
                score,reason=job.operationId and 85 or 55,job.operationId and "operation-support" or "eligible-site-report"
            end
            local grant=enemyAir.grants[id]
            rows[#rows+1]={id=id,kind=job.kind,site=job.site or 0,score=score,reason=reason,
                started=enemyAir.requestStarted[id] or now,
                status=grant and grant.nonce==enemyAir.requests[id] and "grant-ready" or "awaiting-payment"}
        end
    end
    for _,row in ipairs(rows) do
        enemyAir.rateObjective(row,now)
        if row.reason=="opening-order" and row.status=="grant-ready" then row.score=100 end
    end
    table.sort(rows,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        if a.status~=b.status then return a.status=="grant-ready" end
        if (a.reason=="opening-order")~=(b.reason=="opening-order") then return a.reason=="opening-order" end
        if a.started~=b.started then return a.started<b.started end
        return tonumber(a.id)<tonumber(b.id)
    end)
    return rows,baseline
end
function enemyAir.chooseCombatObjective(now,extraOnly)
    local caps,strikes,bases=enemyAir.coverage()
    local rows={}
    local function add(kind,site,score,reason,target,role)
        rows[#rows+1]={kind=kind,site=site or 0,score=score,reason=reason,target=target,role=role}
    end
    if caps==0 then add("cap",0,100,"baseline-coverage",nil,"fighter") end
    local qrf=enemyAir.pickQrf(now)
    if qrf then add("qrf",qrf.site,80,"reported-disturbance",qrf,"fighter") end
    do
        local radar=enemyAir.seadTarget(now)
        if radar then add("sead",radar.site.id,78,"confirmed-radar",radar,"sead") end
        local target=enemyAir.strikeTarget(now)
        if target and (not extraOnly or target.operationId) then
            add("strike",target.site.id,target.operationId and 85 or 55,target.operationId and "operation-support" or "eligible-site-report",target,"ground")
        end
    end
    if not extraOnly and caps==1 then add("cap",0,30,"reserve-coverage",nil,"fighter") end
    for _,o in ipairs(rows) do enemyAir.rateObjective(o,now) end
    enemyAir.objectiveOrder(rows)
    local selected,assignment
    for _,o in ipairs(rows) do
        local r=enemyAir.pickAircraft(o.role,now,o.site~=0 and o.site or nil,o.kind=="cap" and bases or nil,o.kind=="qrf" and o.target or nil,o.target and o.target.position,o.target)
        if not r then o.status="no-ready-aircraft"
        elseif selected then o.status="deferred"
        else
            selected=r;o.status="selected"
            assignment={kind=o.kind,site=o.site~=0 and o.site or r.base,radar=o.kind=="sead" and o.target.seadId or nil,operationId=o.kind=="strike" and o.target.operationId or nil}
        end
    end
    if not extraOnly then enemyAir.objectiveNote("combat",rows) end
    return selected,assignment
end
function enemyAir.nearestSearchSite(p)
    local best,d
    for id,s in pairs(territoryCapture.byId) do
        local value=distance(p,s)
        if not d or value<d or value==d and id<best then best,d=id,value end
    end
    return best
end
function enemyAir.reconObjectives(now)
    local rows,assigned,reviewAssigned={},{},{}
    for key,visit in pairs(enemyAir.reviewVisits) do if now-visit>1800 then enemyAir.reviewVisits[key]=nil end end
    for _,flights in ipairs({enemyAir.flights,enemyAir.pendingSpawn}) do
        for _,r in pairs(flights) do
            if not r.returning and not r.retiring and not r.onGroundAfterFlight then
                if r.reconReview then reviewAssigned[r.reconReview]=true
                elseif r.reconSite then assigned[r.reconSite]=true end
            end
        end
    end
    local operations
    if enemyAir.counterObjectives then operations=enemyAir.counterObjectives()
    else
        local id,request=enemyAir.counterObjective()
        operations=request and {{id=id,request=request}} or {}
    end
    local operationSites={}
    for _,operation in ipairs(operations) do
        local request=operation.request
        if territoryCapture.byId[request.site] and not operationSites[request.site] then
            local phase=enemyAir.counterStage(operation.id,request,now)
            if phase=="awaiting-recon" or phase=="held-threat" or phase=="needs-support" then
                operationSites[request.site]=true
                rows[#rows+1]={kind="recon",site=request.site,score=95,reason="operation-review",target=territoryCapture.byId[request.site],
                    status=assigned[request.site] and "assigned" or (now-(enemyAir.reconVisits[request.site] or -600)<300 and "cooldown" or nil)}
            end
        end
    end
    -- Off-site reports remain separate from a site ledger. Review the actual
    -- observed game coordinate; the nearest site is only a UI reference.
    local at=campaignOffset+math.floor(now-started)
    local seen={}
    local reports={}
    for _,item in ipairs(enemyAir.trackRows(now)) do reports[#reports+1]=item.row end
    for _,row in ipairs(enemyAir.hostReviews or {}) do reports[#reports+1]=row end
    table.sort(reports,function(a,b)
        if a.at~=b.at then return a.at>b.at end
        if a.x~=b.x then return a.x<b.x end
        return a.z<b.z
    end)
    for _,r in ipairs(reports) do
        if r.site==0 and r.kind~="a" and at>=r.at and at-r.at<900 then
            local key=math.floor(r.x/10000)..":"..math.floor(r.z/10000)
            if not seen[key] then
                seen[key]=true
                local id=enemyAir.nearestSearchSite(r)
                if id then
                    rows[#rows+1]={kind="recon",site=id,score=65+math.floor(15*(1-(at-r.at)/900)),reason="offsite-contact-review",
                        target={id=id,x=r.x,z=r.z,review=key},status=reviewAssigned[key] and "assigned" or (now-(enemyAir.reviewVisits[key] or -600)<600 and "cooldown" or nil)}
                end
            end
        end
    end
    for i,id in ipairs(enemyAir.reconTargets) do
        local s=territoryCapture.byId[id]
        if s and not seen["site:"..id] and not operationSites[id] then
            seen["site:"..id]=true
            local visited=(enemyAir.reconObservedVisit or {})[id]
            -- A completed native game survey temporarily yields priority to
            -- unvisited objectives. A mere departure does not earn this credit.
            local rotation=visited and math.floor(20*math.max(0,1-(now-visited)/1800)) or 0
            rows[#rows+1]={kind="recon",site=id,score=50-i-rotation,reason="routine-survey",target=s,
                status=assigned[id] and "assigned" or (enemyAir.reconVisits[id] and now-enemyAir.reconVisits[id]<600 and "cooldown" or nil)}
        end
    end
    local zones=enemyAir.routeZones(now)
    for _,row in ipairs(rows) do
        enemyAir.rateObjective(row,now)
        if not row.status and not row.target.review and #zones>0 then
            local target=enemyAir.surveyPoint(row.target,zones)
            if not target then row.status="route-blocked"
            elseif target~=row.target then row.target=target;row.reason="survey-site-edge" end
        end
        if not row.status and enemyAir.samHoldActive and enemyAir.samHoldActive(row.site,now,row.target.review) then
            row.status="sam-hold"
        end
    end
    return enemyAir.objectiveOrder(rows)
end
function enemyAir.chooseReconObjective(now)
    local rows=enemyAir.reconObjectives(now)
    local launched=false
    for _,o in ipairs(rows) do
        if not o.status then
            if launched then o.status="deferred"
            else
                local r=enemyAir.pickAircraft("recon",now,o.site,nil,nil,o.target)
                if not r then o.status="no-ready-aircraft"
                elseif enemyAir.launch(r,now,nil,o.target) then o.status="selected";launched=true
                else o.status="native-unavailable" end
            end
        end
    end
    enemyAir.objectiveNote("recon",rows)
    return launched
end
function enemyAir.reportObjectives(at)
    local wire={}
    for _,domain in ipairs({"combat","recon","logistics","queue","reuse"}) do
        for _,r in ipairs(enemyAir.objectiveNotes[domain] or {}) do
            if #wire<32 then wire[#wire+1]=table.concat({domain,r.kind,r.site,r.score,r.status,r.reason},":") end
        end
    end
    log("red objectives "..debugSession.." "..at.." "..(#wire>0 and table.concat(wire,"|") or "none"))
end
