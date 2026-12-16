-- Game intelligence: positive native sensor observations only.
-- No coalition player roster or global object census is used by this module.
enemyAir.intel={}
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
-- Shared site-report accumulator for native patrol and loaded surface sensors.
-- State retains observed counts, not a census. Source 000000000000 is
-- a surface-network report rather than an owned campaign airframe.
function enemyAir.aggregateRecon(aggregate,detected,source,now)
    local at=campaignOffset+math.floor(now-started)
    for _,entry in ipairs(detected or {}) do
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
            if row.seen[oid] then return end
            local contact={air=air,at=entry.lastTime and math.min(now,entry.lastTime) or now}
            if ground then
                local group=o:getGroup()
                if group and group:isExist() then
                    contact.group=group:getName();contact.groupId=group:getID()
                end
                local attrs=desc.attributes or {}
                contact.defence=attrs["Air Defence"] or attrs["SAM elements"] or attrs["AAA"]
            end
            row.seen[oid]=contact
        end)
    end
end
-- Combine positive observations from multiple scanners over a short window.
-- One partial scan must not immediately overwrite another source's contacts.
enemyAir.reconMemory={}
function enemyAir.commitRecon(aggregate,now)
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
            if (not previous and total<512) or (previous and contact.at>=previous.at) then
                if previous then memory[other][oid]=nil else total=total+1 end
                known[oid]=contact;location[oid]=site
            end
        end
        row.seen=nil
        local count=0
        for _,contact in pairs(known) do
            count=count+1
            if contact.air then row.air=math.min(100,row.air+1)
            else
                row.ground=math.min(100,row.ground+1)
                if contact.defence then
                    row.airDefence=math.min(100,row.airDefence+1)
                    local observed=campaignOffset+math.floor(contact.at-started)
                    enemyAir.localDefence[site]=math.max(enemyAir.localDefence[site] or 0,observed)
                end
                if contact.group and not row.groundGroup then row.groundGroup=contact.group;row.groundGroupId=contact.groupId end
            end
        end
        row.airDefence=math.min(row.ground,row.airDefence)
        local old=enemyAir.intel[site]
        if count>0 and (not old or row.seconds>old.seconds) then
            if not old or old.air~=row.air or old.ground~=row.ground or old.airDefence~=row.airDefence then meaningful=true end
            enemyAir.intel[site]=row
        end
    end
    -- Publish changed knowledge promptly, but avoid constant checkpoint
    -- requests from rotating sensors observing the same contacts.
    if meaningful and now>=(enemyAir.nextIntelCheckpoint or 0) then
        enemyAir.nextIntelCheckpoint=now+30
        checkpointRequested=true
    end
end
function enemyAir.reconGround(observations,now)
    local aggregate={}
    enemyAir.aggregateRecon(aggregate,observations,"000000000000",now)
    enemyAir.commitRecon(aggregate,now)
end
function enemyAir.reconScan(now)
    if now<enemyAir.nextRecon then return end
    enemyAir.nextRecon=now+30
    local aggregate={}
    for id,r in pairs(enemyAir.flights) do
        local ok,err=pcall(function()
            local u=enemyAir.unit(r)
            if not u or not u:inAir() or (enemyAir.states[id]~="p" and enemyAir.states[id]~="r" and enemyAir.states[id]~="q" and enemyAir.states[id]~="f") or r.delivery then return end
            local detected=Fleet.intel.detect(u,coalition.side.BLUE)
            if not detected then return end
            if r.reconSite then
                local site=territoryCapture.byId[r.reconSite]
                local point=u:getPoint()
                if site and point and distance(point,site)<=6000^2 then
                    enemyAir.reconObservedVisit[r.reconSite]=now
                end
            end
            for _,entry in ipairs(detected) do
                pcall(Fleet.intel.note,coalition.side.RED,entry,now,u:getName())
                r.observedContact=true
            end
            enemyAir.aggregateRecon(aggregate,detected,id,now)
        end)
        if not ok and now>=(enemyAir.reconWarning or 0) then
            enemyAir.reconWarning=now+60;warn("Red reconnaissance: "..tostring(err))
        end
    end
    enemyAir.commitRecon(aggregate,now)
end
