-- Game intelligence: positive native sensor observations only.
-- No coalition player roster or global object census is used by this module.
enemyAir.intel={}
enemyAir.nextRecon=0
function enemyAir.reconWire()
    local parts={}
    for site,row in pairs(enemyAir.intel) do
        parts[#parts+1]=table.concat({site,row.airframe,row.seconds,row.air,row.ground,row.airDefence},":")
    end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.reconSite(point)
    local best,bestDistance
    for id,site in pairs(territoryCapture.byId) do
        local dx,dz=point.x-site.x,point.z-site.z
        local d=dx*dx+dz*dz
        if d<=6000^2 and (not bestDistance or d<bestDistance or (d==bestDistance and id<best)) then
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
            local site=enemyAir.reconSite(entry.position)
            if not site or not desc then return end
            local air=desc.category==Unit.Category.AIRPLANE or desc.category==Unit.Category.HELICOPTER
            local ground=desc.category==Unit.Category.GROUND_UNIT
            if not air and not ground then return end
            local row=aggregate[site]
            if not row then row={airframe=source,seconds=at,air=0,ground=0,airDefence=0,seen={}};aggregate[site]=row end
            if row.seen[oid] then return end
            row.seen[oid]=true
            if air then row.air=math.min(100,row.air+1)
            else
                row.ground=math.min(100,row.ground+1)
                local group=o:getGroup()
                if group and group:isExist() and not row.groundGroup then
                    row.groundGroup=group:getName();row.groundGroupId=group:getID()
                end
                local attrs=desc.attributes or {}
                if attrs["Air Defence"] or attrs["SAM elements"] or attrs["AAA"] then
                    row.airDefence=math.min(row.ground,row.airDefence+1)
                end
            end
        end)
    end
end
function enemyAir.commitRecon(aggregate)
    for site,row in pairs(aggregate) do
        if row.air+row.ground>0 then
            row.seen=nil
            local old=enemyAir.intel[site]
            if not old or row.seconds>old.seconds then enemyAir.intel[site]=row end
        end
    end
end
function enemyAir.reconGround(observations,now)
    local aggregate={}
    enemyAir.aggregateRecon(aggregate,observations,"000000000000",now)
    enemyAir.commitRecon(aggregate)
end
function enemyAir.reconScan(now)
    if now<enemyAir.nextRecon then return end
    enemyAir.nextRecon=now+30
    local aggregate={}
    for id,r in pairs(enemyAir.flights) do
        local ok,err=pcall(function()
            local u=enemyAir.unit(r)
            if not u or not u:inAir() or (enemyAir.states[id]~="p" and enemyAir.states[id]~="r" and enemyAir.states[id]~="q") then return end
            local detected=Fleet.intel.detect(u,coalition.side.BLUE)
            if not detected then return end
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
    enemyAir.commitRecon(aggregate)
end
