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
function enemyAir.reconScan(now)
    if now<enemyAir.nextRecon then return end
    enemyAir.nextRecon=now+30
    local at=campaignOffset+math.floor(now-started)
    local aggregate={}
    for id,r in pairs(enemyAir.flights) do
        local ok,err=pcall(function()
            local u=enemyAir.unit(r)
            if not u or not u:inAir() or (enemyAir.states[id]~="p" and enemyAir.states[id]~="r" and enemyAir.states[id]~="q") then return end
            local detected=Fleet.intel.detect(u,coalition.side.BLUE)
            if not detected then return end
            for _,entry in ipairs(detected) do pcall(Fleet.intel.note,coalition.side.RED,entry,now) end
            Fleet.intel.summary(coalition.side.RED,now)
            local seen={}
            for _,entry in pairs(detected or {}) do
                -- DCS supplies positive detections; require visible and range
                -- known before reading a position. Never report unseen units.
                local o=entry.object
                if entry.visible==true and entry.distance==true and o and o:isExist()
                    and o:getCategory()==Object.Category.UNIT and o:getCoalition()==coalition.side.BLUE then
                    local oid=o:getID()
                    if not seen[oid] then
                        seen[oid]=true
                        local point=o:getPoint()
                        local desc=o:getDesc()
                        local site=point and enemyAir.reconSite(point)
                        if site and desc then
                            local row=aggregate[site]
                            if not row then row={airframe=id,seconds=at,air=0,ground=0,airDefence=0,seen={}};aggregate[site]=row end
                            if not row.seen[oid] then
                                row.seen[oid]=true
                                if desc.category==Unit.Category.AIRPLANE or desc.category==Unit.Category.HELICOPTER then
                                    row.air=math.min(100,row.air+1);r.observedContact=true
                                elseif desc.category==Unit.Category.GROUND_UNIT then
                                    row.ground=math.min(100,row.ground+1);r.observedContact=true
                                    -- Retain a positively observed virtual group identity only
                                    -- in this mission. Never persist a native group ID.
                                    local group=o:getGroup()
                                    if group and group:isExist() and not row.groundGroup then
                                        row.groundGroup=group:getName();row.groundGroupId=group:getID()
                                    end
                                    local attrs=desc.attributes or {}
                                    if entry.type==true and (attrs["Air Defence"] or attrs["SAM elements"] or attrs["AAA"]) then
                                        row.airDefence=math.min(row.ground,row.airDefence+1)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end)
        if not ok and now>=(enemyAir.reconWarning or 0) then
            enemyAir.reconWarning=now+60;warn("Red reconnaissance: "..tostring(err))
        end
    end
    for site,row in pairs(aggregate) do
        if row.air+row.ground>0 then
            row.seen=nil
            local old=enemyAir.intel[site]
            if not old or at>old.seconds then
                enemyAir.intel[site]=row
                -- Normal periodic checkpoint persists this; no checkpoint
                -- storm merely because a patrol sees the same contact.
            end
        end
    end
end
