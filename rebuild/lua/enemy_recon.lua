-- Game intelligence: positive native sensor observations only.
-- No coalition player roster or global object census is used by this module.
enemyAir.intel={}
enemyAir.vacatedAir={}
enemyAir.nextRecon=0
enemyAir.localDefence={}
function enemyAir.hasDefence(id,at)
    local stamp=math.max(enemyAir.localDefence[id] or -1800,(enemyAir.hostDefence or {})[id] or -1800)
    return at>=stamp and at-stamp<1800
end
function enemyAir.reconWire()
    local parts={}
    for site,row in pairs(enemyAir.intel) do
        parts[#parts+1]=table.concat({site,row.airframe,row.seconds,row.air,row.ground,row.airDefence},":")
    end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.reconSite(point,air)
    local best,bestDistance
    for id,site in pairs(territoryCapture.byId) do
        local dx,dz=point.x-site.x,point.z-site.z
        local d=dx*dx+dz*dz
        -- Air contacts are associated with a nearby Red defensive game
        -- objective; ground contacts retain the exact original site radius.
        if d<=(air and 30000^2 or 6000^2) and (not air or site.owner=="red") and (not bestDistance or d<bestDistance or (d==bestDistance and id<best)) then
            best,bestDistance=id,d
        end
    end
    return best
end
-- Unlocated game contacts remain unlocated. The only additional evidence
-- is a disturbance at a friendly observer's own site, or a reported hit on
-- our own unit. These short-lived alerts are separate from located intel.
enemyAir.localAlerts={}
function enemyAir.noteLocalAlert(point,when,now,reason)
    if not point or not finite(point.x) or not finite(point.z) or not finite(when)
        or when>now or now-when>90 then return end
    local id,best
    for key,site in pairs(territoryCapture.byId) do
        if site.owner=="red" then
            local dx,dz=point.x-site.x,point.z-site.z
            local d=dx*dx+dz*dz
            if d<=6000^2 and (not best or d<best or (d==best and key<id)) then id,best=key,d end
        end
    end
    if not id then return end
    local at=campaignOffset+math.floor(when-started)
    if at<0 then return end
    local old=enemyAir.localAlerts[id]
    if not old or at>old.at then
        enemyAir.localAlerts[id]={at=at,reason=reason}
        if now>=(enemyAir.next or 0)-30 then enemyAir.next=math.min(enemyAir.next or now,now) end
    end
end
function enemyAir.noteUnlocated(entry,now,ownPoint)
    if entry.position or not entry.type then return end
    local ok,desc=pcall(function()return entry.object:getDesc()end)
    if not ok or not desc or (desc.category~=Unit.Category.AIRPLANE and desc.category~=Unit.Category.HELICOPTER) then return end
    enemyAir.noteLocalAlert(ownPoint,entry.lastTime or now,now,"unlocated-air")
end
-- Located observations are retained independently of named campaign zones.
-- Coordinate samples are native sensor evidence, never an object census.
enemyAir.tracks={}
function enemyAir.noteTrack(entry,source,now)
    local o,p=entry.object,entry.position
    if not o or not p or type(p.x)~="number" or type(p.z)~="number" or not (math.abs(p.x)<10000000 and math.abs(p.z)<10000000) then return end
    local observed=math.min(now,entry.lastTime or now)
    if now-observed>60 then return end
    local at=campaignOffset+math.floor(observed-started)
    if at<0 then return end
    local id=o:getID()
    if type(id)~="number" or id<0 or id>=1e12 or id~=math.floor(id) then return end
    local kind="u"
    if entry.type then
        local desc=o:getDesc()
        if desc then
            if desc.category==Unit.Category.AIRPLANE or desc.category==Unit.Category.HELICOPTER then kind="a"
            elseif desc.category==Unit.Category.GROUND_UNIT then
                local attrs=desc.attributes or {}
                kind=(attrs["Air Defence"] or attrs["SAM elements"] or attrs["AAA"]) and "d" or "g"
            end
        end
    end
    local site=(kind~="u" and enemyAir.reconSite(p,kind=="a")) or 0
    if site==0 and kind=="a" then site=enemyAir.reconSite(p,false) or 0 end
    local prior=enemyAir.tracks[id]
    if prior and (prior.at>at or (prior.at==at and prior.kind~="u" and kind=="u")) then return end
    local x,z=math.floor(p.x+0.5),math.floor(p.z+0.5)
    if math.abs(x)>=10000000 or math.abs(z)>=10000000 then return end
    local changed=not prior or prior.kind~=kind or prior.site~=site or (prior.x-x)^2+(prior.z-z)^2>500^2
    enemyAir.tracks[id]={at=at,source=source,kind=kind,site=site,x=x,z=z,visible=entry.visible==true}
    if changed and now>=(enemyAir.nextTrackCheckpoint or 0) then
        enemyAir.nextTrackCheckpoint=now+30;checkpointRequested=true
    end
end
function enemyAir.trackRows(now)
    local at=campaignOffset+math.floor(now-started)
    local rows={}
    for id,row in pairs(enemyAir.tracks) do
        if at-row.at>=1800 then enemyAir.tracks[id]=nil
        else rows[#rows+1]={id=id,row=row} end
    end
    table.sort(rows,function(a,b)if a.row.at~=b.row.at then return a.row.at>b.row.at end return a.id<b.id end)
    for i=#rows,129,-1 do enemyAir.tracks[rows[i].id]=nil;rows[i]=nil end
    return rows
end
function enemyAir.trackWire()
    local wire={}
    for _,item in ipairs(enemyAir.trackRows(timer.getTime())) do
        local r=item.row
        wire[#wire+1]=table.concat({item.id,r.source,r.at,r.kind,r.visible and 1 or 0,r.site,r.x,r.z},":")
    end
    return #wire>0 and table.concat(wire,"|") or "none"
end
-- Shared site-report accumulator for native patrol and loaded surface sensors.
-- State retains observed counts, not a census. Source 000000000000 is
-- a surface-network report rather than an owned campaign airframe.
function enemyAir.aggregateRecon(aggregate,detected,source,now)
    local at=campaignOffset+math.floor(now-started)
    for _,entry in ipairs(detected or {}) do
        pcall(enemyAir.noteTrack,entry,source,now)
        pcall(function()
            local o=entry.object
            if not entry.type or not entry.position or (entry.lastTime and now-entry.lastTime>60) then return end
            local oid=o:getID()
            local desc=o:getDesc()
            if not desc then return end
            local air=desc.category==Unit.Category.AIRPLANE or desc.category==Unit.Category.HELICOPTER
            local ground=desc.category==Unit.Category.GROUND_UNIT
            if not air and not ground then return end
            local site=enemyAir.reconSite(entry.position,air)
            -- Retain reconnaissance elsewhere if no nearby defensive site.
            if not site and air then site=enemyAir.reconSite(entry.position,false) end
            if not site then return end
            local row=aggregate[site]
            if not row then row={airframe=source,seconds=at,air=0,ground=0,airDefence=0,seen={}};aggregate[site]=row end
            local prior=row.seen[oid]
            if prior and prior.at>=math.min(now,entry.lastTime or now) then return end
            local contact={source=source,air=air,at=entry.lastTime and math.min(now,entry.lastTime) or now}
            if ground then
                local group=o:getGroup()
                if group and group:isExist() then
                    contact.group=group:getName();contact.groupId=group:getID()
                end
                local attrs=desc.attributes or {}
                if contact.group and (entry.visible or finite(entry.lastTime)) and (attrs["SAM SR"] or attrs["SAM TR"]) then
                    contact.radar=true;contact.id=oid
                    contact.position={x=entry.position.x,z=entry.position.z}
                end
                contact.defence=contact.radar or attrs["Air Defence"] or attrs["SAM elements"] or attrs["AAA"]
            end
            row.seen[oid]=contact
        end)
    end
end
-- Combine positive observations from multiple scanners over a short window.
-- One partial scan must not immediately overwrite another source's contacts.
enemyAir.reconMemory={}
function enemyAir.commitRecon(aggregate,now)
    enemyAir.pictureCache=nil
    enemyAir.trackRows(now)
    local memory=enemyAir.reconMemory
    local location,total={},0
    for id,known in pairs(memory) do
        for oid,contact in pairs(known) do
            if now-contact.at>60 then known[oid]=nil
            else location[oid]=id;total=total+1 end
        end
        if not next(known) then memory[id]=nil end
    end
    local meaningful=false
    for site,row in pairs(aggregate) do
        local known=memory[site] or {}
        memory[site]=known
        for oid,contact in pairs(row.seen) do
            -- A moving contact belongs to only its currently reported area.
            local other=location[oid]
            local previous=other and memory[other] and memory[other][oid]
            if (not previous and total<512) or (previous and (contact.at>previous.at or
                    (contact.at==previous.at and site<=other))) then
                if previous then
                    memory[other][oid]=nil
                    local old=enemyAir.intel[other]
                    if site~=other and old then
                        -- Keep historical reports, but a positively relocated
                        -- aircraft must not leave a second response behind.
                        if previous.air then
                            local remains=false
                            for _,track in pairs(memory[other]) do
                                if track.air then remains=true;break end
                            end
                            if not remains then enemyAir.vacatedAir[other]=old.seconds end
                        end
                        if old.radar and old.radar.id==oid then old.radar=nil end
                        if previous.groupId and old.groundGroupId==previous.groupId then
                            old.groundGroup=nil;old.groundGroupId=nil
                        end
                    end
                else total=total+1 end
                known[oid]=contact;location[oid]=site
            end
        end
        row.seen=nil
    end
    -- Finish reconciling movement before counting any site.
    for site,row in pairs(aggregate) do
        local known=memory[site]
        local count,newest=0,nil
        for _,contact in pairs(known) do
            count=count+1
            if not newest or contact.at>newest.at or (contact.at==newest.at and
                    tostring(contact.source)<tostring(newest.source)) then newest=contact end
            if contact.air then row.air=math.min(100,row.air+1)
            else
                row.ground=math.min(100,row.ground+1)
                if contact.radar and (not row.radar or contact.at>row.radar.at or
                        (contact.at==row.radar.at and contact.id<row.radar.id)) then row.radar=contact end
                if contact.defence then
                    row.airDefence=math.min(100,row.airDefence+1)
                    local observed=campaignOffset+math.floor(contact.at-started)
                    enemyAir.localDefence[site]=math.max(enemyAir.localDefence[site] or 0,observed)
                end
                if contact.group and (not row.groupAt or contact.at>row.groupAt or
                        (contact.at==row.groupAt and contact.groupId<row.groundGroupId)) then
                    row.groundGroup=contact.group;row.groundGroupId=contact.groupId;row.groupAt=contact.at
                end
            end
        end
        if newest then
            row.seconds=math.max(0,campaignOffset+math.floor(newest.at-started))
            row.airframe=newest.source or row.airframe
        end
        row.airDefence=math.min(row.ground,row.airDefence)
        local old=enemyAir.intel[site]
        if count>0 and (not old or row.seconds>old.seconds) then
            if not old or old.air~=row.air or old.ground~=row.ground or old.airDefence~=row.airDefence
                or old.groundGroupId~=row.groundGroupId or (old.radar and old.radar.id)~=(row.radar and row.radar.id) then meaningful=true end
            enemyAir.intel[site]=row
        end
    end
    -- Publish changed knowledge promptly, but avoid constant checkpoint
    -- requests from rotating sensors observing the same contacts.
    if meaningful then enemyAir.next=math.min(enemyAir.next,now) end
    if meaningful and now>=(enemyAir.nextIntelCheckpoint or 0) then
        enemyAir.nextIntelCheckpoint=now+12
        checkpointRequested=true
    end
end
function enemyAir.reconGround(observations,now,hits)
    for _,entry in ipairs(observations or {}) do
        enemyAir.noteSamContact(nil,entry,now)
        enemyAir.noteUnlocated(entry,now,entry.observerPoint)
    end
    for _,hit in ipairs(hits or {}) do
        enemyAir.noteLocalAlert(hit.point,hit.at,now,"own-hit")
    end
    local aggregate={}
    enemyAir.aggregateRecon(aggregate,observations,"000000000000",now)
    enemyAir.commitRecon(aggregate,now)
end
-- Game-only geometric exclusion around a located native observation.
-- This is a fixed fictional campaign buffer, not a SAM's real range.
enemyAir.samHolds={}
-- Shared, temporary fictional game exclusion zones. No simulator weapon
-- range is used. Route versions change only for geometry changes/expiry.
enemyAir.gameZones={}
enemyAir.gameZoneRevision=0
function enemyAir.gameZoneRecord(id,p,now)
    local zones=enemyAir.gameZones
    local old=zones[id]
    if old and distance(old,p)<=500^2 then old.at=now;return end
    -- Bound the generic game routing workload even in dense scenarios.
    if not old then
        local count,oldest,when=0,nil,nil
        for key,o in pairs(zones) do
            count=count+1
            if not when or o.at<when then oldest,when=key,o.at end
        end
        if count>=16 then zones[oldest]=nil end
    end
    zones[id]={x=p.x,z=p.z,radius=5000,at=now}
    enemyAir.gameZoneRevision=enemyAir.gameZoneRevision+1
    enemyAir.pictureCache=nil
end
function enemyAir.gameZonePrune(now)
    for id,o in pairs(enemyAir.gameZones) do
        if now-o.at>=300 then
            enemyAir.gameZones[id]=nil
            enemyAir.gameZoneRevision=enemyAir.gameZoneRevision+1
        end
    end
end
function enemyAir.gameZonePermitted(r,id,o)
    if not r.returning and r.seadId and (r.seadId==id or (r.seadContacts and r.seadContacts[id])) then return true end
    if r.gameZonePermissions and r.gameZonePermissions[id] then return true end
    -- An explicit investigation assignment can enter its own review cell.
    -- Routine patrol, transport and strike assignments are not exemptions.
    return not r.returning and r.reconReview~=nil and r.dutyTarget~=nil
        and distance(r.dutyTarget,o)<o.radius^2
end
function enemyAir.gameRouteConflict(r,obstacles,position)
    local route=r.gameRoute
    if not route or #route<2 then return true end
    local first=2
    if position and finite(position.x) and finite(position.z) then
        -- Find the closest not-yet-completed leg. Progress never moves back
        -- on an accepted route; a retask clears the progress index.
        local best,closest
        local plan=r.escort and r.escort.lead.waypointPlan or r.waypointPlan
        local limit=plan and plan.workIndex
        if r.returning or r.dutyVerified or r.delivered or not limit then limit=#route end
        for i=math.max(2,r.gameRouteIndex or 2),limit do
            local a,b=route[i-1],route[i]
            local dx,dz=b.x-a.x,b.y-a.y
            local norm=dx*dx+dz*dz
            local t=norm>0 and math.max(0,math.min(1,((position.x-a.x)*dx+(position.z-a.y)*dz)/norm)) or 0
            local d=distance(position,{x=a.x+dx*t,z=a.y+dz*t})
            if not closest or d<closest then best,closest=i,d end
        end
        first=best or first
        -- Orbit/duty paths revisit coordinates. Only advance when close to
        -- the planned line, and never skip the objective before verification.
        if closest and closest<1000^2 then r.gameRouteIndex=first
        else first=math.max(2,r.gameRouteIndex or 2) end
    end
    for i=first,#route do
        local a,b=route[i-1],route[i]
        local from=i==first and position or {x=a.x,z=a.y}
        if not enemyAir.gameSegmentClear(from,{x=b.x,z=b.y},obstacles,i==first) then return true end
    end
    return false
end
function enemyAir.refreshGameZones(r,now)
    if r.escort then
        local lead=r.escort.lead
        r.gameRoute=lead.gameRoute
        r.gameRouteIndex=lead.gameRouteIndex
    end
    if r.retiring then return end
    local revision=enemyAir.gameZoneRevision
    if r.gameZoneRevision==revision and now<(r.nextGameZoneReview or 0) then return end
    local changed=r.gameZoneRevision~=revision
    r.gameZoneRevision=revision;r.nextGameZoneReview=now+30
    local blocked,lookup={},{}
    for id,o in pairs(enemyAir.gameZones) do
        if now-o.at<300 and not enemyAir.gameZonePermitted(r,id,o) then
            blocked[#blocked+1]=o;lookup[id]=o
        end
    end
    r.samObstacles=lookup
    if #blocked==0 then r.samDirty=nil;return end
    -- Existing accepted routes are checked, not rewritten just because an
    -- unrelated intelligence update occurred.
    local position
    if enemyAir.unit then
        local ok,p=pcall(function()local u=enemyAir.unit(r);return u and u:getPoint() end)
        if ok then position=p end
    end
    if enemyAir.gameRouteConflict(r,blocked,position) then
        if changed or not r.samDirty then r.nextReturnCheck=now end
        r.samDirty=true
    else r.samDirty=nil end
end
function enemyAir.samHoldActive(site,now,review)
    local key=review and ("review:"..review) or site
    return key~=nil and (enemyAir.samHolds[key] or 0)>now
end
function enemyAir.holdSamObjective(r,now)
    local key=r.reconReview and ("review:"..r.reconReview) or r.reconSite or r.strikeSite or r.qrf or r.delivery or r.capSite
    if key then enemyAir.samHolds[key]=now+300 end
end
function enemyAir.noteSamContact(r,entry,now)
    if (r and r.retiring) or not entry.type or not entry.object then return false end
    if not entry.visible and (not finite(entry.lastTime) or entry.lastTime>now or now-entry.lastTime>60) then return false end
    local ok,desc=pcall(function()return entry.object:getDesc()end)
    if not ok or not desc or desc.category~=Unit.Category.GROUND_UNIT then return false end
    local attrs=desc.attributes or {}
    if not (attrs["SAM elements"] or attrs["SAM"] or (attrs["Air Defence"] and not attrs["AAA"])) then return false end
    if r then r.samSeenAt=now end
    local p=entry.position
    if not p or not finite(p.x) or not finite(p.z) then return true end
    local good,id=pcall(function()return entry.object:getID()end)
    if not good or type(id)~="number" then return true end
    enemyAir.gameZoneRecord(id,p,now)
    if not r then return true end
    if enemyAir.gameZonePermitted(r,id,enemyAir.gameZones[id]) then return true end
    r.samObstacles=r.samObstacles or {}
    local count=0
    for key,o in pairs(r.samObstacles) do
        if now-o.at>=300 then r.samObstacles[key]=nil else count=count+1 end
    end
    local previous=r.samObstacles[id]
    if not previous and count>=8 then return true end
    if not previous or distance(previous,p)>500^2 then
        r.samObstacles[id]={x=p.x,z=p.z,radius=5000,at=now}
        if not r.samDirty then r.nextReturnCheck=now end
        r.samDirty=true
    else previous.at=now end
    return true
end
function enemyAir.reconScan(now)
    if now<enemyAir.nextRecon then return end
    enemyAir.nextRecon=now+5
    enemyAir.gameZonePrune(now)
    for key,untilAt in pairs(enemyAir.samHolds) do if now>=untilAt then enemyAir.samHolds[key]=nil end end
    local aggregate={}
    for id,r in pairs(enemyAir.flights) do
        local ok,err=pcall(function()
            local u=enemyAir.unit(r)
            if not u or not u:inAir() or (enemyAir.states[id]~="p" and enemyAir.states[id]~="r" and enemyAir.states[id]~="q" and enemyAir.states[id]~="f" and enemyAir.states[id]~="t") then return end
            local detected=Fleet.intel.detect(u,coalition.side.BLUE)
            if not detected then return end
            if r.reconSite and not r.returning then
                local site=r.reconReview and r.dutyTarget or territoryCapture.byId[r.reconSite]
                local point=u:getPoint()
                if site and point and distance(point,site)<=6000^2 then
                    if r.dutyTracked then r.dutyVerified=true;r.dutyVerifiedAt=r.dutyVerifiedAt or now end
                    if r.reconReview then enemyAir.reviewVisits[r.reconReview]=now
                    else
                        enemyAir.reconObservedVisit[r.reconSite]=now
                        enemyAir.reconVisits[r.reconSite]=now
                    end
                end
            end
            for _,entry in ipairs(detected) do
                enemyAir.noteSamContact(r,entry,now)
                pcall(Fleet.intel.note,coalition.side.RED,entry,now,u:getName())
                enemyAir.noteUnlocated(entry,now,u:getPoint())
                r.observedContact=true
            end
            enemyAir.aggregateRecon(aggregate,detected,id,now)
        end)
        if not ok and now>=(enemyAir.reconWarning or 0) then
            enemyAir.reconWarning=now+60;warn("Red reconnaissance: "..tostring(err))
        end
    end
    enemyAir.commitRecon(aggregate,now)
    for _,r in pairs(enemyAir.flights) do enemyAir.refreshGameZones(r,now) end
end
