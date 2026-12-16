-- Native DCS counterattack groups: finite paid scenario units, no free respawn.
enemyAir.counterRequests={}
enemyAir.counterSpent={}
enemyAir.counterResults={}
enemyAir.counterGroups={}
enemyAir.counterHolds={}
function enemyAir.counterTarget(req,site)
    return site.owner=="neutral" or (not req.expansion and site.owner=="blue")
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
