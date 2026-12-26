-- Native mission assignments only. The sensor record supplies the group
-- identity and reported location. No map census or synthetic damage.
function enemyAir.seadTarget(now,skip,wanted,radar)
    local plan=enemyAir.currentPlan(now)
    if plan and plan.mode=="recover" then return nil end
    local occupied,paid={},{}
    local at=campaignOffset+math.floor(now-started)
    for _,op in ipairs(enemyAir.counterObjectives()) do paid[op.request.site]=true end
    for _,list in ipairs({enemyAir.flights,enemyAir.pendingSpawn}) do
        for _,f in pairs(list) do if f.strikeSite then occupied[f.strikeSite]=true end end
    end
    for id,job in pairs(enemyAir.assignments) do
        if id~=skip and enemyAir.requests[id] and (job.kind=="sead" or job.kind=="strike") then occupied[job.site]=true end
    end
    local best
    for id,row in pairs(enemyAir.intel) do
        local contact=row.radar
        local site=territoryCapture.byId[id]
        if contact and site and site.owner~="red" and (site.owner=="blue" or paid[id])
            and (not wanted or wanted==id) and (not radar or radar==contact.id)
            and point(contact.position) and now>=contact.at and now-contact.at<=120 and not occupied[id]
            and at>=(Fleet.services.state.sead[id] or 0)
            and now>=(enemyAir.strikeCooldown[id] or 0) and not enemyAir.samHoldActive(id,now)
            and (enemyAir.strikeServed[id] or -1)<row.seconds then
            local ok,valid=pcall(function()
                local g=Group.getByName(contact.group)
                if not g or not g:isExist() or g:getID()~=contact.groupId or g:getCoalition()~=BLUE then return false end
                for _,u in pairs(g:getUnits() or {}) do
                    if u:isExist() and u:getID()==contact.id and u:getLife()>0 then return true end
                end
            end)
            local score=enemyAir.rateObjective({kind="sead",site=id,score=78},now).score
            if ok and valid and (not best or score>best.score or (score==best.score and id<best.site.id)) then
                -- Only positively observed members of this same DCS group
                -- share the assignment. Other reported game zones still apply.
                local members={}
                for oid,observed in pairs(enemyAir.reconMemory[id] or {}) do
                    if observed.groupId==contact.groupId and observed.group==contact.group and now-observed.at<=60 then
                        members[oid]=true
                    end
                end
                best={site=site,score=score,position=contact.position,groupId=contact.groupId,seadContacts=members,
                    seconds=row.seconds,seadId=contact.id}
            end
        end
    end
    return best
end

-- Escort links are native group references, valid only in this mission.
-- Return the entire formation through the ordinary recovery controller.
local function airborne(r)
    if r.dead or r.retiring or r.returning or r.samDirty or r.escortFinished or r.onGroundAfterFlight then return nil end
    local u=enemyAir.unit(r)
    if u and u:inAir() and u:getLife()>0 and not u:getPlayerName() and u:getCoalition()==coalition.side.RED then
        local g=u:getGroup()
        if g and g:isExist() and g:getName()==r.group then return u,g end
    end
end
function enemyAir.retireEscort(now)
    for _,r in pairs(enemyAir.flights) do
        local link=r.escort
        if link then
            local target=enemyAir.flights[link.lead.id]
            local valid=target==link.lead and not target.delivered and not target.dutyVerified
            if valid then
                local lead,g=airborne(target)
                valid=g and g:getID()==link.group
                local u=enemyAir.unit(r)
                if valid and u and distance(u:getPoint(),lead:getPoint())<=3000^2 then r.dutyVerified=true end
            end
            if not valid or now>=link.expires or r.samDirty or r.returning then
                for _,member in pairs(link.members) do
                    member.escort=nil
                    if not member.returning then member.escortFinished=true;member.nextReturnCheck=now end
                end
                log("Red escort released "..r.id.." lead "..link.lead.id)
            end
        end
    end
    return false
end
function enemyAir.assignEscort(now)
    if now<(enemyAir.nextEscort or 0) then return false end
    enemyAir.nextEscort=now+15
    local lead,leadGroup,position,priority
    for _,r in pairs(enemyAir.flights) do
        if (r.strikeSite or r.delivery) and not r.hadEscort and not r.delivered and not r.dutyVerified
            and not r.samDiverted and not r.seadId then
            local u,g=airborne(r)
            local site=r.strikeSite or r.delivery
            local s=enemyAir.picture(now).site(site)
            local score=(s.paid and 30 or 0)+(s.focus and 15 or 0)+math.min(12,s.air*3)
            if u and (not lead or score>priority or (score==priority and
                (r.started<lead.started or (r.started==lead.started and r.id<lead.id)))) then
                lead,leadGroup,position,priority=r,g,u:getPoint(),score
            end
        end
    end
    if not lead then return false end
    local seen,available={},{}
    for _,r in pairs(enemyAir.flights) do
        local key=r.formation or r
        if enemyAir.states[r.id]=="p" and not r.escort and not seen[key] then
            seen[key]=true
            local members,group,range={},nil,nil
            local good=not r.formation or r.formation.remaining==0
            for _,member in pairs(r.formation and r.formation.members or {r}) do
                if not member.dead then
                    local u,g=airborne(member)
                    if not u or member.samDiverted or member.escort or enemyAir.states[member.id]~="p"
                        or enemyAir.flights[member.id]~=member or not enemyAir.home(member)
                        or (group and group:getID()~=g:getID()) or (u:getFuel() or 0)<=0.35 then good=false;break end
                    local armed=false
                    for _,item in pairs(u:getAmmo() or {}) do
                        if item.desc and item.desc.category==Weapon.Category.MISSILE and item.count>0 then armed=true;break end
                    end
                    if not armed then good=false;break end
                    group=g
                    range=math.min(range or math.huge,distance(position,u:getPoint()))
                    members[#members+1]=member
                end
            end
            if good and group and #members==#(group:getUnits() or {}) then
                available[#available+1]={members=members,group=group,range=range}
            end
        end
    end
    if #available<2 then return false end
    table.sort(available,function(a,b)
        if a.range~=b.range then return a.range<b.range end
        return a.group:getID()<b.group:getID()
    end)
    local pick=available[1]
    if pick.range>80000^2 then return false end
    local ctl=pick.group:getController()
    if not ctl then return false end
    local link={lead=lead,group=leadGroup:getID(),site=lead.delivery or lead.strikeSite,members=pick.members,expires=now+1200}
    local task={id="Escort",params={groupId=link.group,pos={x=-400,y=300,z=400},
        lastWptIndexFlag=false,engagementDistMax=15000,targetTypes={"Air"}}}
    if ctl:setTask(task)==false then return false end
    lead.hadEscort=true
    for _,member in ipairs(pick.members) do
        member.escort=link;member.wasEscort=true;member.escortSite=link.site;member.capSite=nil
        member.dutyVerified=nil;member.dutyTarget=nil;member.gameRoute=lead.gameRoute
        member.gameRouteIndex=lead.gameRouteIndex;member.nextGameZoneReview=now
    end
    log("Red escort assigned "..pick.group:getName().." lead "..lead.group)
    return true
end
