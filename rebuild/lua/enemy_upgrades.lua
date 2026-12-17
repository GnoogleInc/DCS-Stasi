-- Paid replacement slots are appended, never resurrecting a historical casualty.
enemyAir.upgrades={}
enemyAir.upgradeApplied={}
enemyAir.upgradeSources={}
enemyAir.upgradeConfirmed={}
function enemyAir.upgradeWire()
    local parts={}
    for id,count in pairs(enemyAir.upgradeApplied) do
        if count>0 then parts[#parts+1]=tostring(id)..":"..count end
    end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.installUpgrade(id,restoring,delivered)
    local r=garrison.sites[id]
    local sources=enemyAir.upgradeSources[id]
    if not r or not sources or (not restoring and r.site.owner~="red") then return false end
    local applied=enemyAir.upgradeApplied[id] or 0
    local target=restoring and enemyAir.upgradeConfirmed[id] or #sources
    if applied>=target then return true end
    if r.phase~="dormant" and r.phase~="cleared" then return false end
    local units={}
    for i,kind in ipairs(r.units) do units[i]=kind end
    for i=applied+1,target do
        local source=sources[i]
        if not units[source] or not garrison.lost[id..":"..source] then return false end
        units[#units+1]=units[source]
    end
    r.units=units
    r.rosterSources={}
    for i=1,target do r.rosterSources[i]=sources[i] end
    enemyAir.upgradeApplied[id]=target
    if r.site.owner=="red" and garrison.remaining(r)>0 then r.phase="dormant" end
    if not restoring then checkpointRequested=true;log("red paid replacement installed "..id) end
    return true
end
function enemyAir.upgradePoll(players)
    if not enemyAir.synced then return end
    for id,status in pairs(enemyAir.upgrades) do
        local r=garrison.sites[id]
        local delivering=false
        for _,flight in pairs(enemyAir.flights) do if flight.delivery==id then delivering=true;break end end
        if status=="p" and not delivering and (enemyAir.upgradeApplied[id] or 0)<#enemyAir.upgradeSources[id] and r and (r.phase=="dormant" or r.phase=="cleared") and r.site.owner=="red" then
            local safe=true
            for _,p in pairs(players) do
                if p.point and distance(p.point,r.site)<50000^2 then safe=false;break end
            end
            if safe then
                for _,site in pairs(territoryCapture.byId) do
                    if site.owner=="blue" and distance(site,r.site)<50000^2 then safe=false;break end
                end
            end
            if safe and enemyAir.installUpgrade(id,false) then return end
        end
    end
end
