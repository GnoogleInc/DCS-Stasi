-- Free site services follow the live deployment, not paid defender slots.
-- Never edit garrison.expected, the loss wire or the Red purchase ledger.
garrison.ammo={model=__RED_MODEL__,range=__RED_RANGE__,groups={},sites={},cursor=0,nextCheck=0,serial=0}

function garrison.ammoPlan(site,targets,trucks)
    local state=garrison.ammo
    local range2=state.range^2
    local gaps={}
    for _,p in ipairs(targets) do
        local covered=false
        for _,q in ipairs(trucks) do if distance(p,q)<=range2 then covered=true;break end end
        if not covered then gaps[#gaps+1]=p end
    end
    if #gaps==0 then return {},0 end
    local desc=Unit.getDescByName(state.model)
    if not desc or desc.category~=Unit.Category.GROUND_UNIT then return {},#gaps end
    local fields=garrison.sceneAirfields(site)
    if not fields then return {},#gaps end
    local rad=footprint(desc,10)
    local plan,failed,checks={},0,0
    local function usable(p)
        for _,q in ipairs(plan) do if distance(p,q)<(2*rad+4)^2 then return false end end
        checks=checks+1
        return garrison.sceneClear(site,p,rad,fields)
    end
    -- A bounded batch keeps large airfields from stalling the mission tick.
    while #gaps>0 and #plan<12 and checks<96 do
        local anchor=gaps[1]
        local best,score=nil,0
        for _,scale in ipairs({0.2,0.4,0.6,0.8,0.97,0.14}) do
            for j=0,15 do
                local angle=j*math.pi/8
                local p={x=anchor.x+state.range*scale*math.cos(angle),z=anchor.z+state.range*scale*math.sin(angle)}
                local n=0
                for _,q in ipairs(gaps) do if distance(p,q)<=range2 then n=n+1 end end
                if n>score and usable(p) then best,score=p,n end
                if score==#gaps or checks>=96 then break end
            end
            if score==#gaps or checks>=96 then break end
        end
        if best then
            plan[#plan+1]=best
            for i=#gaps,1,-1 do if distance(gaps[i],best)<=range2 then table.remove(gaps,i) end end
        else
            failed=failed+1;table.remove(gaps,1)
        end
    end
    return plan,failed+#gaps
end

-- Keep casualty delays local to the truck that was lost. A newly loaded
-- layer of defenders elsewhere on the same airfield can still get support.
function garrison.ammoLosses(row,batch,live,now)
    for name,p in pairs(batch.positions or {}) do
        if not live[name] then row.losses[#row.losses+1]={point=p,untilTime=now+300} end
    end
    batch.positions=live
end

function garrison.ammoService(site,points,now)
    local state=garrison.ammo
    local row=state.sites[site.id]
    local targets,trucks={},{}
    if site.owner=="red" then
        for _,p in ipairs(points) do
            if garrison.inside(site,p) then
                local list=p.redModel==state.model and trucks or targets
                list[#list+1]=p
            end
        end
    end
    if not row and #targets==0 then return false end
    row=row or {groups={},losses={},retry=0}
    state.sites[site.id]=row
    for name,batch in pairs(row.groups) do
        local group=Group.getByName(name)
        if not group or not group:isExist() then
            if now<batch.settle then return false end
            if not batch.retiring then garrison.ammoLosses(row,batch,{},now) end
            row.groups[name]=nil;state.groups[name]=nil
        else
            if batch.id and batch.id~=group:getID() then error("Red ammo group identity changed") end
            batch.id=group:getID()
            local count,needed,live=0,false,{}
            for _,u in pairs(group:getUnits() or {}) do
                if u:isExist() and u:getLife()>0 then
                    if not batch.names[u:getName()] or u:getTypeName()~=state.model or u:getCoalition()~=coalition.side.RED or u:getPlayerName() then
                        error("Unverified Red ammunition truck")
                    end
                    local p=u:getPoint()
                    count=count+1;live[u:getName()]=p
                    if garrison.inside(site,p) then
                        trucks[#trucks+1]=p
                        for _,target in ipairs(targets) do
                            if distance(p,target)<=state.range^2 then needed=true;break end
                        end
                    end
                end
            end
            if count<batch.count and now<batch.settle then return false end
            if not batch.retiring then garrison.ammoLosses(row,batch,live,now) end
            batch.count=count
            if not needed or batch.retiring then
                if batch.retiring and now<batch.settle then return false end
                batch.retiring=true;batch.settle=now+10
                group:destroy()
                return true
            end
        end
    end
    if #targets==0 then state.sites[site.id]=nil;return false end
    if now<row.retry then return false end
    for i=#row.losses,1,-1 do
        local loss=row.losses[i]
        if now>=loss.untilTime then table.remove(row.losses,i)
        else
            for j=#targets,1,-1 do
                if distance(targets[j],loss.point)<=state.range^2 then table.remove(targets,j) end
            end
        end
    end
    local plan,gaps=garrison.ammoPlan(site,targets,trucks)
    if #plan==0 then
        if gaps>0 then
            row.retry=now+30
            warn("Red ammo site "..site.id.." uncovered="..gaps.." awaiting clear terrain or model")
            return false,true
        end
        return false
    end
    state.serial=state.serial+1
    local name="Stasi Red Ammo "..site.id.." "..state.serial
    local batch={names={},count=#plan,settle=now+12}
    local units={}
    for i,p in ipairs(plan) do
        local unit=name.." "..i
        units[i]={name=unit,type=state.model,x=p.x,y=p.z,heading=0,skill="Excellent",playerCanDrive=false}
        batch.names[unit]=true
    end
    -- Even a failed addGroup can leave live handles. Look up this exact
    -- group before retrying, and never charge or replace its parent group.
    row.groups[name]=batch;state.groups[name]=true
    local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,plan[1])
    if ok and g then log("Red ammo site "..site.id.." added="..#plan.." remaining="..gaps)
    else row.retry=now+30;warn("Red ammo pending verification "..name) end
    return true
end

function garrison.ammoTick(capture,now,mutate)
    local state=garrison.ammo
    if not mutate or now<state.nextCheck then return false end
    state.nextCheck=now+5
    local sites=territoryMap.sites
    local points=capture.redPoints
    if not points or now-capture.redAt>1 then
        local ok,result=pcall(capture.ground,coalition.side.RED)
        if not ok then warn("Red ammo census unavailable");return false end
        points=result
    end
    for i=1,#sites do
        state.cursor=state.cursor%#sites+1
        local site=sites[state.cursor]
        if site.owner=="red" or state.sites[site.id] then
            local ok,changed,worked=pcall(garrison.ammoService,site,points,now)
            if not ok then warn("Red ammo site "..site.id.." "..tostring(changed));return true end
            if changed or worked then state.nextCheck=now+1;return changed end
        end
    end
    return false
end
