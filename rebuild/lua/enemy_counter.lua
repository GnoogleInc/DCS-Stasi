-- Native DCS counterattack groups: finite paid scenario units, no free respawn.
enemyAir.counterRequests={}
enemyAir.counterSpent={}
enemyAir.counterGroups={}
function enemyAir.counterWire()
    local parts={}
    for id in pairs(enemyAir.counterSpent) do parts[#parts+1]=id end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.counterGroupCount()
    local n=0
    for id,r in pairs(enemyAir.counterGroups) do
        local g=Group.getByName(r.name)
        if g and g:isExist() then n=n+1
        elseif not r.uncertain then enemyAir.counterGroups[id]=nil
        else n=n+1 end
    end
    return n
end
function enemyAir.counterLand(f,now)
    local id=f.counterId
    local req=enemyAir.counterRequests[id]
    local site=req and garrison.sites[req.site]
    if not req or req.status~="p" or enemyAir.counterSpent[id] or not site or site.site.owner~="blue" or enemyAir.counterGroupCount()>=4 then return false end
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
    enemyAir.counterGroups[id]={site=req.site,name=name,uncertain=true}
    local pos=placed[2]
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,Group.Category.GROUND,{
        name=name,task="Ground Nothing",visible=true,hidden=false,units=units,
        route={points={{x=pos.x,y=pos.z,alt=pos.y,alt_type="BARO",speed=0,type="Turning Point",action="Off Road",task={id="ComboTask",params={tasks={}}}}}}})
    if ok and g and g:isExist() and g:getName()==name then
        enemyAir.counterGroups[id].uncertain=false
        log("red counterattack team deployed "..id.." site "..req.site)
    else warn("red counterattack team unverified "..id) end
    return true
end
function enemyAir.counterCapturePoll(players,now,mutate)
    if not enemyAir.synced or not next(players) then return false end
    if now<(enemyAir.counterNextCheck or 0) then return false end
    enemyAir.counterNextCheck=now+5
    enemyAir.counterGroupCount()
    local ok,blue=pcall(territoryCapture.ground,BLUE)
    if not ok then return false end
    for id,r in pairs(enemyAir.counterGroups) do
        local site=territoryCapture.byId[r.site]
        local g=Group.getByName(r.name)
        local present=false
        if site and site.owner=="blue" and site.openingOwner=="red" and site.kind~="airbase" and g and g:isExist() and not r.uncertain then
            for _,u in pairs(g:getUnits() or {}) do
                if u:isExist() and u:getLife()>0 and u:getCoalition()==coalition.side.RED and not u:inAir() and garrison.inside(site,u:getPoint()) then present=true;break end
            end
            for _,p in ipairs(blue) do if garrison.inside(site,p) then present=false;break end end
        end
        if present then
            r.hold=r.hold or now
            if mutate and now-r.hold>=territoryCapture.holdSeconds then
                site.owner="red";territoryCapture.captured[site.id]=nil
                territoryCapture.hold[site.id]=nil;r.hold=nil;checkpointRequested=true
                if site.marked then pcall(territoryMap.mark,site) end
                log("territory recaptured "..debugSession.." "..site.id.." "..site.name)
                pcall(trigger.action.outTextForCoalition,BLUE,"Site recaptured by Red: "..site.name,15)
                return true
            end
        else r.hold=nil end
    end
    return false
end
