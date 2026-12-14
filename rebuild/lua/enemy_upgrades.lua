-- Paid game garrison equipment substitutions, never additional/resurrected slots.
enemyAir.upgrades={}
enemyAir.upgradeApplied={}
enemyAir.upgradeWarned={}
function enemyAir.upgradeWire()
    local parts={}
    for id in pairs(enemyAir.upgradeApplied) do parts[#parts+1]=tostring(id) end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.installUpgrade(id,restoring,delivered)
    local r=garrison.sites[id]
    if not r or r.site.owner~="red" then return false end
    if enemyAir.upgradeApplied[id] then return true end
    if r.phase~="dormant" and not (delivered and r.phase=="active") then return false end
    local units={}
    local replacements={["BTR-80"]="BMP-2",["Ural-375"]="BTR-80"}
    for i,kind in ipairs(r.units) do
        local upgraded=replacements[kind] or kind
        local ok,desc=pcall(Unit.getDescByName,upgraded)
        if not ok or not desc or desc.category~=Unit.Category.GROUND_UNIT then
            if not enemyAir.upgradeWarned[id] then warn("Red upgrade model unavailable "..id);enemyAir.upgradeWarned[id]=true end
            if restoring then r.phase="review" end
            return false
        end
        units[i]=upgraded
    end
    -- Active native groups keep their existing verified unit identities.
    -- The new profile applies at the next normal dynamic load; no live swap.
    -- Copy the profile: opening sites share template tables.
    r.units=units
    enemyAir.upgradeApplied[id]=true
    if not restoring then checkpointRequested=true;log("red defence upgrade installed "..id) end
    return true
end
function enemyAir.upgradePoll(players)
    if not enemyAir.synced then return end
    for id,status in pairs(enemyAir.upgrades) do
        local r=garrison.sites[id]
        local delivering=false
        for _,flight in pairs(enemyAir.flights) do if flight.delivery==id then delivering=true;break end end
        if status=="p" and not delivering and not enemyAir.upgradeApplied[id] and r and r.phase=="dormant" and r.site.owner=="red" then
            local safe=true
            for _,p in pairs(players) do
                if p.point and distance(p.point,r.site)<50000^2 then safe=false;break end
            end
            if safe then
                for _,site in pairs(territoryCapture.byId) do
                    if site.owner=="blue" and distance(site,r.site)<50000^2 then safe=false;break end
                end
            end
            if safe and garrison.remaining(r)==#r.units and enemyAir.installUpgrade(id,false) then return end
        end
    end
end
