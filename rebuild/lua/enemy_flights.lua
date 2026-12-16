-- Native DCS flights; prepaid and verified aircraft can conduct local CAP.
local enemyAir={manifest={},states={},relocated={},flights={},cooldown={},next=0,serial=0,synced=false,quarantine={},pendingSpawn={},modelRetry={},
    requests={},grants={},assignments={},lastSortie={},reconVisits={},requestStarted={},requestSerial=0,profiles=__RED_LOADOUT_PROFILES__,reconTargets={},reconCursor=0,qrfQueue={},qrfServed={},qrfCooldown={},strikeServed={},strikeCooldown={},
    drones={['RQ-1A Predator']=true,['MQ-9 Reaper']=true,['WingLoong-I']=true}}
-- __RED_PATROL_TASKS__
-- __RED_RECON_TASKS__
-- __RED_UPGRADE_TASKS__
-- __RED_DELIVERY_TASKS__
-- __RED_COUNTER_TASKS__
function StasiDebug.startupStatus()
    if not ready then return "restore" end
    if enemyAir.startupPublished then return "ready" end
    if depot.blocked then return "warehouse_error" end
    if not depot.ready then return "warehouse" end
    if not enemyAir.synced or not enemyAir.startupAirfields then return "enemy" end
    if not enemyAir.startupSecondary then return "secondary" end
    return "slots"
end
function StasiDebug.startupReport(challenge)
    local stage=StasiDebug.startupStatus()
    local session=ready and debugSession or boot
    if type(challenge)=="string" and #challenge<=64 and challenge:match("^%x+$") then
        -- a_do_script can execute successfully yet discard its return value.
        -- Commander relays this session/challenge-bound acknowledgement.
        log("startup report "..session.." "..stage.." "..challenge)
    end
    return session.."|"..stage
end
function enemyAir.publishStartup()
    if enemyAir.startupPublished then return end
    enemyAir.startupPublished=true;depot.startupPublished=true
    checkpointRequested=true
    -- Only the server hook announces READY, after spectator enforcement.
    log("startup native verified "..debugSession)
end
-- Run startup before normal fleet reconciliation, deliveries or enemy sorties.
-- Never claim an early player aircraft in the ownership ledger.
function enemyAir.startupTick(b,now)
    enemyAir.startupFast=false
    if depot.blocked or not depot.ready or not enemyAir.synced then return false end
    local players=roster(b)
    if next(players) or now<pauseSyncUntil then return false end
    if not enemyAir.startupAirfields then
        territoryCapture.startupAttempts=territoryCapture.startupAttempts or {}
        local total,verified,pending,required=0,0,0,0
        for _,s in ipairs(territoryMap.sites) do
            if s.kind=="airbase" and s.openingOwner=="red" then
                total=total+1
                if territoryCapture.nativeReady[s.id] then verified=verified+1
                elseif not territoryCapture.startupAttempts[s.id] then pending=pending+1
                elseif s.owner=="blue" then required=required+1 end
            end
        end
        if verified==total or (verified%8==0 and enemyAir.startupReported~=verified) then
            enemyAir.startupReported=verified
            log("startup airfields "..debugSession.." "..verified.."/"..total)
        end
        if pending>0 or required>0 then
            -- Give every base its first attempt before retrying failures.
            enemyAir.startupFast=territoryCapture.syncNative(now,true)==true
            return false
        end
        -- Unverified hostile bases cannot be used by the native flight
        -- or capture systems; retry them during gameplay. A friendly
        -- airfield and its warehouse must still be verified before READY.
        log("startup airfields final "..debugSession.." "..verified.."/"..total.." verified; "..(total-verified).." hostile deferred")
        enemyAir.startupAirfields=true
    end
    -- Do not wait for the periodic HQ ammo refresh to restore a newly
    -- verified captured airfield. Retry at the normal startup cadence.
    local function secondaryPending()
        for id in pairs(territoryCapture.captured) do
            local site=territoryCapture.byId[id]
            if site and site.kind=="airbase" then
                local entry=depot.secondary[id]
                if not entry or not entry.ready or entry.warned then return true end
            end
        end
        return false
    end
    if secondaryPending() then
        if now<(enemyAir.startupSecondaryRetry or 0) then return false end
        enemyAir.startupSecondaryRetry=now+2
        depot.syncSecondary(now)
        if secondaryPending() then return false end
    end
    enemyAir.startupSecondary=true
    -- publish performs exact native readback; an exception prevents readiness.
    local stock=Fleet.counts(fleet)
    publish(b,stock,true)
    enemyAir.publishStartup()
    return true
end
function enemyAir.supports(model)
    for _,p in pairs(enemyAir.profiles) do if p.model==model then return true end end
    return false
end
enemyAir.sortieResults={}
function enemyAir.recordOutcome(r,state)
    if not r or r.outcomeRecorded then return end
    r.outcomeRecorded=true
    enemyAir.counterFlightOutcome(r,state)
    local job=r.delivery and "delivery" or r.recon and "recon" or r.strikeSite and "strike" or r.qrf and "qrf" or "cap"
    local k=r.id..":"..job
    local v=enemyAir.sortieResults[k] or {0,0,0,0,0,0,0}
    local i=state=="l" and 2 or state=="h" and 3 or (r.retryDeparture or r.earlyReturn) and 4 or 1
    v[i]=v[i]+1
    if r.observedContact then v[5]=v[5]+1 end
    if r.dutyTracked then
        v[7]=v[7]+1
        if r.dutyVerified then v[6]=v[6]+1 end
    end
    enemyAir.sortieResults[k]=v;checkpointRequested=true
end
-- A native game milestone is not evidence of damage or victory.
-- CAP/QRF: arrival at the assigned game station; recon and delivery
-- use their separate controller/receipt checks.
function enemyAir.observeDuty(r,u)
    if not r.dutyTracked or r.dutyVerified or r.returning or r.recon or r.delivery or r.strikeSite then return end
    local p=u:getPoint()
    if p and r.dutyTarget and distance(p,r.dutyTarget)<=6000^2 then
        r.dutyVerified=true
    end
end
function enemyAir.outcomeWire()
    local parts={}
    for k,v in pairs(enemyAir.sortieResults) do parts[#parts+1]=k..":"..table.concat(v,":") end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function enemyAir.snapshot()
    if not enemyAir.synced then return "pending" end
    local parts={}
    for id,state in pairs(enemyAir.states) do
        local base=enemyAir.relocated[id]
        parts[#parts+1]=id..":"..state..(base and ":"..base or "")
    end
    for id,base in pairs(enemyAir.relocated) do
        if not enemyAir.states[id] then parts[#parts+1]=id..":a:"..base end
    end
    table.sort(parts)
    local requests={}
    for id,nonce in pairs(enemyAir.requests) do requests[#requests+1]=id..":"..nonce end
    table.sort(requests)
    return (#parts>0 and table.concat(parts,"|") or "none").."~"..(#requests>0 and table.concat(requests,"|") or "none").."~"..enemyAir.reconWire().."~"..enemyAir.upgradeWire().."~"..enemyAir.counterWire().."~"..enemyAir.outcomeWire().."~"..enemyAir.trackWire()
end
function StasiDebug.enemyAircraft(session,wire)
    if not ready or terminal or session~=debugSession or type(wire)~="string" or #wire>=131072 then return "unavailable" end
    local incoming,grants,targets,qrf,upgrades,counter={},{},{},{},{},{}
    local reviews={}
    local _,separators=wire:gsub("~","")
    if separators==7 then
        local body,tail=wire:match("^(.*)~([^~]+)$")
        if not body then return "invalid" end
        wire=body
        if tail~="none" then
            for record in tail:gmatch("[^|]+") do
                local x,z,at,kind=record:match("^(%-?%d+):(%-?%d+):(%d+):([gdu])$")
                x,z,at=tonumber(x),tonumber(z),tonumber(at)
                if not x or not z or not at or math.abs(x)>=10000000 or math.abs(z)>=10000000 or at>=1000000000 or #reviews>=16 then return "invalid" end
                reviews[#reviews+1]={x=x,z=z,at=at,kind=kind,site=0}
            end
        end
    end
    local advanced,defence=0,{}
    local split=wire:find("~",1,true)
    if split then
        local tail=wire:sub(split+1)
        wire=wire:sub(1,split-1)
        local extra=tail:find("~",1,true)
        if extra then
            local targetWire=tail:sub(extra+1);tail=tail:sub(1,extra-1)
            local last=targetWire:find("~",1,true)
            if last then
                local qrfWire=targetWire:sub(last+1);targetWire=targetWire:sub(1,last-1)
                local more=qrfWire:find("~",1,true)
                if more then
                    local upgradeWire=qrfWire:sub(more+1);qrfWire=qrfWire:sub(1,more-1)
                    local extraCounter=upgradeWire:find("~",1,true)
                    if extraCounter then
                        local counterWire=upgradeWire:sub(extraCounter+1);upgradeWire=upgradeWire:sub(1,extraCounter-1)
                        local policySplit=counterWire:find("~",1,true)
                        if policySplit then
                            local policy=counterWire:sub(policySplit+1);counterWire=counterWire:sub(1,policySplit-1)
                            local value,known=policy:match("^(%d+):([^~]+)$")
                            advanced=tonumber(value)
                            if not advanced or advanced>100 then return "invalid" end
                            if known~="none" then
                                for record in known:gmatch("[^|]+") do
                                    local raw,stamp=record:match("^(%d+):(%d+)$")
                                    local id,at=tonumber(raw),tonumber(stamp)
                                    if not id or not territoryCapture.byId[id] or not at or at>=1000000000 or defence[id] then return "invalid" end
                                    defence[id]=at
                                end
                            end
                        end
                        if counterWire=="none" then counterWire="" end
                        for token in counterWire:gmatch("[^|]+") do
                            local id,raw,status,suffix=token:match("^(%d+):(%d+):([ps])(.*)$")
                            local expansion=suffix and suffix:sub(1,2)==":e"
                            if expansion then suffix=suffix:sub(3) end
                            local site=raw and territoryCapture.byId[tonumber(raw)]
                            if not id or #id>9 or not site or site.kind=="airbase" or site.openingOwner=="blue" or counter[id]
                                or (expansion and site.openingOwner~="neutral") or (suffix~="" and suffix~=":h" and suffix~=":g")
                                or (status=="s" and suffix~="") then return "invalid" end
                            counter[id]={site=site.id,status=status,expansion=expansion,hold=suffix==":h",ground=suffix==":g"}
                        end
                    end
                    if upgradeWire=="none" then upgradeWire="" end
                    for token in upgradeWire:gmatch("[^|]+") do
                        local raw,status=token:match("^(%d+):([ap])$")
                        local id=tonumber(raw)
                        if not id or not garrison.sites[id] or upgrades[id] then return "invalid" end
                        upgrades[id]=status
                    end
                end
                if qrfWire=="none" then qrfWire="" end
                local seen={}
                for token in qrfWire:gmatch("[^|]+") do
                    local raw,stamp=token:match("^(%d+):(%d+)$")
                    local sustained=false
                    if not raw then raw,stamp=token:match("^(%d+):(%d+):s$");sustained=true end
                    local id,at=tonumber(raw),tonumber(stamp)
                    local site=id and territoryCapture.byId[id]
                    if not site or site.openingOwner=="blue" or not at or at>=1000000000 or seen[id] or #qrf>=201 then return "invalid" end
                    seen[id]=true;qrf[#qrf+1]={site=id,at=at,sustained=sustained}
                end
            end
            if targetWire=="none" then targetWire="" end
            for token in targetWire:gmatch("[^|]+") do
                local id=tonumber(token)
                if not id or not territoryCapture.byId[id] or #targets>=201 then return "invalid" end
                targets[#targets+1]=id
            end
        end
        if tail=="none" then tail="" end
        for row in tail:gmatch("[^|]+") do
            local id,nonce,profile=row:match("^(%d+):(%d+):([%w_]+)$")
            if not id or grants[id] or not enemyAir.profiles[profile] then return "invalid" end
            grants[id]={nonce=nonce,profile=profile}
        end
    end
    if wire~="none" then
        if wire:sub(1,1)=="|" or wire:sub(-1)=="|" or wire:find("||",1,true) then return "invalid" end
        for row in wire:gmatch("[^|]+") do
            local id,baseId,model,state=row:match("^(%d+):(%d+):([%w _/%-%.]+):([afprqtlhx])$")
            local site=baseId and territoryCapture.byId[tonumber(baseId)]
            if not id or incoming[id] or #id>12 or #model>80 or not site or site.kind~="airbase" or site.openingOwner~="red" then return "invalid" end
            local prior=enemyAir.manifest[id]
            if prior and (prior.model~=model or (prior.base~=tonumber(baseId) and enemyAir.relocated[id]~=tonumber(baseId))) then return "invalid" end
            incoming[id]={id=id,base=tonumber(baseId),model=model,status=state}
        end
    end
    for id in pairs(enemyAir.manifest) do if not incoming[id] then return "invalid" end end
    for id,r in pairs(incoming) do
        if (r.status=="l" or r.status=="h") and not enemyAir.states[id] then enemyAir.states[id]=r.status end
    end
    for id,g in pairs(grants) do
        if not incoming[id] or enemyAir.profiles[g.profile].model~=incoming[id].model then return "invalid" end
    end
    for id in pairs(enemyAir.upgrades) do if not upgrades[id] then return "invalid" end end
    for id,r in pairs(enemyAir.counterRequests) do if not counter[id] or counter[id].site~=r.site or counter[id].expansion~=r.expansion then return "invalid" end end
    enemyAir.counterRequests=counter
    for id,r in pairs(counter) do if r.status=="s" then enemyAir.counterSpent[id]=true end end
    enemyAir.upgrades=upgrades
    for id,status in pairs(upgrades) do
        if status=="a" and not enemyAir.upgradeApplied[id] then enemyAir.installUpgrade(id,true) end
    end
    -- Wake the bounded dispatcher when new stock or a new paid grant arrives.
    for id,row in pairs(incoming) do
        if not enemyAir.manifest[id] or enemyAir.manifest[id].base~=row.base then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    for id,grant in pairs(grants) do
        local old=enemyAir.grants[id]
        if not old or old.nonce~=grant.nonce then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    enemyAir.hostDefence=defence;enemyAir.advancedPercent=advanced;enemyAir.hostReviews=reviews
    enemyAir.manifest=incoming;enemyAir.grants=grants;enemyAir.reconTargets=targets;enemyAir.qrfQueue=qrf;enemyAir.synced=true
    return "accepted"
end
function enemyAir.change(id,state)
    if enemyAir.states[id]==state then return end
    enemyAir.states[id]=state;checkpointRequested=true
    log("red airframe "..id.." "..(state or "available"))
end
function enemyAir.home(r)
    local base=r.returnBase or r.base
    local site=territoryCapture.byId[base]
    if not site or site.owner~="red" or not territoryCapture.nativeReady[base] then return nil end
    local b=territoryCapture.resolveAirbase(site)
    if b and b:getCoalition()==coalition.side.RED then return b end
end
-- An uncertain airframe is never respawned. Only its own role capacity is
-- reserved while a native object may still exist; other roles keep operating.
function enemyAir.hold(id,record,reason)
    if record then enemyAir.quarantine[id]=record end
    enemyAir.change(id,"h")
    warn("Red airframe held "..id.." "..tostring(reason))
    local detail=tostring(reason):gsub("[%c]"," "):sub(1,240)
    log("red hold reason "..debugSession.." "..id.." "..detail)
end
function enemyAir.memberList(r)
    return r.members or {r}
end
function enemyAir.memberSize(r)
    return r.memberCount or #enemyAir.memberList(r)
end
function enemyAir.quarantineCount()
    local combat,recon,delivery=0,0,0
    for _,r in pairs(enemyAir.quarantine) do
        local ok,present=pcall(function()
            local g=Group.getByName(r.group)
            local u=Unit.getByName(r.name)
            return (g and g:isExist()) or (u and u:isExist())
        end)
        if not ok or present then
            if r.delivery then delivery=delivery+1 elseif r.recon then recon=recon+1 else combat=combat+1 end
        end
    end
    for _,r in pairs(enemyAir.pendingSpawn or {}) do
        if r.delivery then delivery=delivery+enemyAir.memberSize(r)
        elseif r.recon then recon=recon+enemyAir.memberSize(r)
        else combat=combat+enemyAir.memberSize(r) end
    end
    return combat,recon,delivery
end
function enemyAir.finish(id,state,now)
    local record=enemyAir.flights[id]
    if not record then return end
    enemyAir.flights[id]=nil
    for _,member in ipairs(enemyAir.memberList(record)) do
        local outcome=member.dead and "l" or state
        local item={}
        for k,v in pairs(record) do item[k]=v end
        item.id=member.id;item.name=member.name;item.model=member.model
        item.unitId=member.unitId;item.members={member};item.memberCount=1
        item.outcomeRecorded=nil
        if member.id~=record.id then item.counterId=nil end
        enemyAir.recordOutcome(item,outcome)
        enemyAir.cooldown[member.id]=now+300
        if outcome=="h" then enemyAir.hold(member.id,item,"formation outcome unverified")
        else enemyAir.change(member.id,outcome) end
        if outcome==nil and record.returnBase and record.returnBase~=member.base then
            local site=territoryCapture.byId[record.returnBase]
            if site and site.owner=="red" then
                enemyAir.relocated[member.id]=record.returnBase
                checkpointRequested=true
            else enemyAir.change(member.id,"h") end
        end
    end
end
function enemyAir.refreshMembers(r)
    local allDead=true
    for _,member in ipairs(enemyAir.memberList(r)) do
        if not member.dead then
            local u=Unit.getByName(member.name)
            if u and u:isExist() and u:getID()==member.unitId and u:getLife()<=0 then member.dead=true end
            if not member.dead then allDead=false end
        end
    end
    return allDead
end
function enemyAir.unit(r)
    local first,airborne
    for _,member in ipairs(enemyAir.memberList(r)) do
        if not member.dead then
            local u=Unit.getByName(member.name)
            if u and u:isExist() and (not member.unitId or u:getID()==member.unitId) and u:getLife()>0 then
                first=first or u
                if u:inAir() then airborne=u;break end
            end
        end
    end
    return airborne or first
end
function enemyAir.groupOnField(r,b)
    local count=0
    local bp=b and b:getPoint()
    for _,member in ipairs(enemyAir.memberList(r)) do
        if not member.dead then
            local u=Unit.getByName(member.name)
            if not u or not u:isExist() or u:getLife()<=0 or u:inAir() then return false end
            local p=u:getPoint()
            if not p or not Fleet.aircraft.stationary(u,2)
                or not (Fleet.aircraft.onField(b,p) or (r.touchAtHome and bp and distance(bp,p)<6000^2)) then return false end
            count=count+1
        end
    end
    return count>0
end
enemyAir.departureFloor={}
enemyAir.departureDefault=1
function enemyAir.departure(b,info,id,speed,x,z,task)
    -- Do not fall back to a mid-air spawn: park or use the runway, otherwise wait.
    local floor=math.min(enemyAir.departureFloor[id] or enemyAir.departureDefault,2)
    return Fleet.aircraft.departure(b,info,floor,speed,x,z,task,enemyAir.pendingSpawn)
end
function enemyAir.retireGround(r,u,now,nextMode)
    local g=u:getGroup()
    if not g or not g:isExist() or g:getName()~=r.group then return false end
    r.retiring=true;r.retireAt=now;r.retryDeparture=nextMode
    r.retireUnit=u:getName();r.retireUnitId=u:getID()
    local ok,err=Fleet.aircraft.retire(r.group,r.retireUnit,r.model,coalition.side.RED,r.retireUnitId,g:getID(),true)
    if not ok then r.retiring=nil;enemyAir.finish(r.id,"h",now);warn("Red formation retirement failed "..tostring(err)) end
    return true
end
function enemyAir.returnField(r,p,preferNearest)
    if not preferNearest then
        local home=enemyAir.home(r)
        if home then return home,r.returnBase or r.base end
    end
    local best,bestId,bestDistance
    for id,site in pairs(territoryCapture.byId) do
        if site.kind=="airbase" and site.owner=="red" and territoryCapture.nativeReady[id] then
            local b=territoryCapture.resolveAirbase(site)
            if b and b:getCoalition()==coalition.side.RED then
                local d=distance(p,b:getPoint())
                if not bestDistance or d<bestDistance or (d==bestDistance and id<bestId) then
                    best,bestId,bestDistance=b,id,d
                end
            end
        end
    end
    return best,bestId
end
function enemyAir.checkReturn(r,u,now,mutate)
    if not mutate or now<(r.nextReturnCheck or 0) then return false end
    r.nextReturnCheck=now+15
    local home=enemyAir.home(r)
    if r.returning and home then return false end
    local ok,fuel=pcall(u.getFuel,u)
    local low=ok and finite(fuel) and fuel<=0.20
    local empty=false
    if not r.delivery and not r.recon and (r.expectedMissiles or r.expectedBombs) and now-(r.airborneSince or now)>=30 then
        local ammo=u:getAmmo()
        if type(ammo)=="table" then
            empty=true
            for _,entry in pairs(ammo) do
                if entry.desc and (entry.desc.category==Weapon.Category.MISSILE or entry.desc.category==Weapon.Category.BOMB)
                    and (entry.count or 0)>0 then empty=false;break end
            end
        end
    end
    local heldOperation=r.counterId and not r.delivered and enemyAir.counterBlocked(enemyAir.counterRequests[r.counterId],now)
    if home and not low and not empty and not heldOperation then return false end
    local p=u:getPoint()
    if not p then return false end
    local b,id=enemyAir.returnField(r,p,low or not home)
    if not b then return false end
    local g=u:getGroup()
    local controller=g and g:getController()
    if not controller then return false end
    local info=spec(r.model)
    local h=b:getPoint()
    local plan=enemyAir.planWaypoints(info,"returning","routine",p,h,h,r.recon)
    if not plan then return false end
    local roe={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
    local hold={id="ComboTask",params={tasks={roe}}}
    local route=enemyAir.returnRoute(p,h,b:getID(),plan,hold)
    if controller:setTask({id="Mission",params={route={points=route}}})==false then return false end
    r.returning=true;r.returnBase=id;r.returnAt=now;r.waypointPlan=plan
    enemyAir.logWaypointPlan(r.id,plan)
    r.touchAtHome=nil;r.landedAtHome=nil
    log("Red return assigned "..r.id.." base "..id.." reason "..(not home and "home unavailable" or low and "low fuel" or heldOperation and "operation held" or "stores exhausted"))
    return true
end
function enemyAir.observe(now,mutate)
    for id,r in pairs(enemyAir.flights) do
        if enemyAir.refreshMembers(r) then
            enemyAir.finish(id,"l",now)
        elseif r.retiring then
            local outcome=Fleet.aircraft.retirement(r,r.group,r.retireUnit or r.name,now)
            if outcome=="gone" then
                if r.retryDeparture then
                    for _,member in ipairs(enemyAir.memberList(r)) do
                        enemyAir.departureFloor[member.id]=r.retryDeparture
                        enemyAir.cooldown[member.id]=now+30
                    end
                    log("Red ground departure recovered "..id.." retry mode "..r.retryDeparture)
                else
                    for _,member in ipairs(enemyAir.memberList(r)) do enemyAir.departureFloor[member.id]=nil end
                    log("Red formation landed and recovered "..id)
                end
                enemyAir.finish(id,nil,now)
                return false
            elseif outcome=="timeout" then enemyAir.finish(id,"h",now) end
        else
            local u=enemyAir.unit(r)
            if not u then
                r.missing=r.missing or now
                if now-r.missing>=10 then enemyAir.finish(id,"h",now) end
            else
                r.missing=nil
                if r.delivery and enemyAir.deliveryObserve(r,u,now,mutate) then return true end
                if u:inAir() then
                    if not r.airborneSince then
                        r.airborneSince=now
                        log("Red formation airborne "..id.." "..r.model.." aircraft="..enemyAir.memberSize(r))
                    end
                    r.airborne=true;r.stopped=nil;r.departureStopped=nil;r.touchAtHome=nil;r.landedAtHome=nil
                    enemyAir.observeDuty(r,u)
                    if enemyAir.checkReturn(r,u,now,mutate) then return true end
                else
                    local b=enemyAir.home(r)
                    local allHome=b and enemyAir.groupOnField(r,b)
                    if r.airborne then
                        if allHome then
                            if not r.stopped then
                                r.stopped=now
                                local age=math.floor(now-(r.airborneSince or now))
                                log("Red formation recovered on field "..id.." aircraft="..enemyAir.memberSize(r))
                                if age<120 and not r.delivery then r.earlyReturn=true;warn("Red early return "..id.." after "..age.."s") end
                            end
                            local delay=r.landedAtHome and 15 or 30
                            if mutate and now-r.stopped>=delay and enemyAir.retireGround(r,u,now) then return true end
                        else r.stopped=nil end
                    elseif allHome and (r.departure=="parking" or r.departure=="runway") then
                        r.departureStopped=r.departureStopped or now
                        if mutate and now-r.departureStopped>=180 then
                            local nextMode=r.departure=="parking" and 2 or nil
                            if enemyAir.retireGround(r,u,now,nextMode) then return true end
                        end
                    else r.departureStopped=nil end
                end
                if now-(r.returnAt or r.started)>=(r.returning and 3600 or (r.recon or r.delivery) and 10800 or (r.qrf or r.strikeSite) and 3600 or 1800) then
                    enemyAir.finish(id,"h",now)
                end
            end
        end
    end
    return false
end
-- DCS registers native aircraft/controllers asynchronously. Do not read
-- their ammunition or call controllers in the same tick as addGroup.
function enemyAir.beginSpawn(r,record,data,category,now)
    record.id=r.id;record.base=r.base;record.model=r.model
    record.started=now;record.checkAt=now+10;record.deadline=now+40
    record.memberCount=record.memberCount or #enemyAir.memberList(record)
    if record.waypointPlan then enemyAir.logWaypointPlan(r.id,record.waypointPlan) end
    enemyAir.pendingSpawn[r.id]=record
    for _,member in ipairs(enemyAir.memberList(record)) do enemyAir.change(member.id,"f") end
    log("Red BEFORE addGroup "..r.id.." "..r.model.." "..record.group.." aircraft="..record.memberCount)
    local u=data.units[1]
    log("red spawn details "..debugSession.." "..r.id.." base="..r.base.." departure="..tostring(record.departure).." stand="..tostring(u.parking).." aircraft="..#data.units.." expected missiles="..(record.expectedMissiles or 0).." bombs="..(record.expectedBombs or 0))
    local ok,g=Fleet.aircraft.spawn(country.id.CJTF_RED,category,data)
    record.addAccepted=ok and g~=nil
    log("Red AFTER addGroup "..r.id.." returned="..tostring(record.addAccepted))
    if not ok or not g then
        record.addError="addGroup: "..tostring(g);record.lastError=record.addError
        warn("Red native launch returned uncertain "..r.id.." "..record.lastError)
    end
    return true
end
function enemyAir.verifySpawn(r)
    local selected
    for _,member in ipairs(enemyAir.memberList(r)) do
        if not member.dead then
            local u,why,absent,g=Fleet.aircraft.lookup(r.group,member.name,member.model,coalition.side.RED)
            if not absent then r.everPresent=true end
            if not u then return nil,why,absent end
            if not g:getController() then return nil,"controller not ready" end
            local ammo=u:getAmmo()
            if type(ammo)~="table" then
                if ammo==nil and not r.expectedMissiles and not r.expectedBombs then r.ammoUnavailable=true
                else return nil,"ammunition not ready" end
            else
                local missiles,bombs,other=0,0,0
                for _,entry in pairs(ammo) do
                    local count=entry.count or 0
                    if entry.desc and entry.desc.category==Weapon.Category.MISSILE then missiles=missiles+count
                    elseif entry.desc and Weapon.Category.BOMB and entry.desc.category==Weapon.Category.BOMB then bombs=bombs+count
                    elseif not entry.desc or entry.desc.category~=Weapon.Category.SHELL then other=other+count end
                end
                if missiles~=(r.expectedMissiles or 0) or bombs~=(r.expectedBombs or 0) or other~=0 then
                    return nil,"payload mismatch missiles="..missiles.." bombs="..bombs.." other="..other
                end
            end
            member.unitId=u:getID()
            selected=selected or u
        end
    end
    if not selected then return nil,"all formation members lost",false end
    return selected
end
function enemyAir.observeSpawn(now,mutate)
    if not mutate then return false end
    for id,r in pairs(enemyAir.pendingSpawn) do
        if now>=r.checkAt then
            r.checkAt=now+2
            if enemyAir.refreshMembers(r) then
                enemyAir.pendingSpawn[id]=nil;enemyAir.flights[id]=r
                enemyAir.finish(id,"l",now);return true
            end
            local ok,u,why,absent=pcall(enemyAir.verifySpawn,r)
            if ok and absent then
                r.absentSince=r.absentSince or now;r.absentChecks=(r.absentChecks or 0)+1
            else r.absentSince=nil;r.absentChecks=0 end
            if ok and u then
                r.unitId=u:getID()
                if u:inAir() then r.airborneSince=r.airborneSince or now end
                enemyAir.pendingSpawn[id]=nil;enemyAir.flights[id]=r
                if r.reconReview then enemyAir.reviewVisits[r.reconReview]=now
                elseif r.reconSite then enemyAir.reconVisits[r.reconSite]=now end
                if r.strikeSite then
                    enemyAir.strikeServed[r.strikeSite]=r.strikeAt
                    enemyAir.strikeCooldown[r.strikeSite]=now+600
                    enemyAir.lastGroundRole=enemyAir.lastGroundRole or {}
                    enemyAir.lastGroundRole[enemyAir.modelRole(r.model)]=now
                end
                if r.qrf then enemyAir.recordQrf(r.qrf,r.qrfAt,now,r.memberCount) end
                log("Red native formation verified "..id.." "..r.model.." aircraft="..r.memberCount.." "..r.group)
                return true
            end
            local detail=ok and tostring(why) or tostring(u)
            if detail~=r.lastError then log("red spawn verification "..debugSession.." "..id.." "..detail:gsub("[%c]"," "):sub(1,240)) end
            r.lastError=detail
            if now>=r.deadline then
                local floor=enemyAir.departureFloor[id] or enemyAir.departureDefault
                local nextMode=(r.departure=="parking" and floor==1) and 2 or nil
                if nextMode and r.addAccepted and not r.everPresent and ok and absent
                    and r.absentSince and now-r.absentSince>=20 and (r.absentChecks or 0)>=3 then
                    enemyAir.pendingSpawn[id]=nil
                    for _,member in ipairs(enemyAir.memberList(r)) do enemyAir.change(member.id,nil);enemyAir.cooldown[member.id]=now+10 end
                    enemyAir.departureFloor[id]=nextMode
                    log("Red parking spawn absent; retry by runway "..id)
                    checkpointRequested=true;return true
                end
                local clean,err=pcall(function()
                    local g=Group.getByName(r.group)
                    if g and g:isExist() then
                        for _,member in ipairs(enemyAir.memberList(r)) do
                            local unit=Unit.getByName(member.name)
                            if not member.dead and (not unit or not unit:isExist() or unit:getTypeName()~=member.model
                                or unit:getCoalition()~=coalition.side.RED or not unit:getGroup() or unit:getGroup():getName()~=r.group) then
                                error("formation identity incomplete")
                            end
                        end
                        g:destroy()
                    end
                end)
                if not clean then warn("Red formation cleanup "..id.." "..tostring(err)) end
                enemyAir.pendingSpawn[id]=nil;enemyAir.flights[id]=r
                enemyAir.finish(id,"h",now);return true
            end
        end
    end
    return false
end
function enemyAir.launch(r,now,grant,reconTarget,qrf,strikeTarget)
    local b=enemyAir.home(r)
    if not b then return false end
    local info=spec(r.model)
    if not info or (info.mode~="plane" and info.mode~="large") then return false end
    local p=b:getPoint()
    local x,z=p.x+8000,p.z+8000
    if qrf then
        local site=territoryCapture.byId[qrf.site]
        if not site or site.owner~="red" or not grant then return false end
        x,z=site.x,site.z
    end
    if strikeTarget then x,z=strikeTarget.site.x,strikeTarget.site.z end
    if reconTarget then x,z=reconTarget.x,reconTarget.z end
    local profile=grant and enemyAir.profiles[grant.profile]
    if grant and (not profile or profile.model~=r.model or enemyAir.requests[r.id]~=grant.nonce) then return false end
    if profile and profile.role~="fighter" and not strikeTarget then return false end
    local role=reconTarget and "recon" or qrf and "qrf" or strikeTarget and
        (profile and profile.role=="bomber" and "bomber" or "strike") or "cap"
    local target={x=x,z=z}
    local plan=enemyAir.planWaypoints(info,role,enemyAir.routeUrgency(qrf,now),p,target,p)
    if not plan then return false end
    local altitude,speed=plan.altitude,plan.station
    local takeoffTask,patrolTask,landingTask=enemyAir.patrolTasks(grant~=nil,x,z,altitude,speed)
    if strikeTarget then takeoffTask,patrolTask,landingTask=enemyAir.strikeTasks(strikeTarget.groupId) end
    if reconTarget then
        local hold={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
        takeoffTask={id="ComboTask",params={tasks={hold}}}
        patrolTask={id="ComboTask",params={tasks={hold,{number=2,enabled=true,auto=false,id="ControlledTask",params={
            task={id="Orbit",params={pattern="Circle",point={x=x,y=z},altitude=altitude,speed=speed}},
            stopCondition={duration=600}}}}}}
        landingTask=takeoffTask
    end
    local selected={{id=r.id,row=r,grant=grant}}
    local leadJob=enemyAir.assignments[r.id]
    local waitingForFormation=false
    local earliestRequest=now
    if grant and not reconTarget and leadJob then
        local candidates={}
        for id,job in pairs(enemyAir.assignments) do
            local other=enemyAir.manifest[id]
            local otherGrant=enemyAir.grants[id]
            if id~=r.id and enemyAir.requests[id] and other
                and other.model==r.model and other.base==r.base
                and enemyAir.sameAssignment(job,leadJob) and enemyAir.readyAircraft(other,now) then
                earliestRequest=math.min(earliestRequest,enemyAir.requestStarted[id] or now)
                if otherGrant and otherGrant.nonce==enemyAir.requests[id] then
                    if otherGrant.profile==grant.profile then candidates[#candidates+1]={id=id,row=other,grant=otherGrant} end
                else waitingForFormation=true end
            end
        end
        table.sort(candidates,function(a,b)return tonumber(a.id)<tonumber(b.id)end)
        for _,candidate in ipairs(candidates) do
            if #selected>=4 then break end
            selected[#selected+1]=candidate
        end
        if waitingForFormation and #selected<4 and now-earliestRequest<45 then return false end
    end
    if grant and not reconTarget and #selected==1 and not waitingForFormation then
        -- A fresh reserve purchase may be followed by its squadron mates on
        -- the next procurement cycle. Hold a lone aircraft briefly instead
        -- of immediately dispatching another singleton.
        local started=enemyAir.requestStarted[r.id] or now
        local matchingReserve=false
        for id,other in pairs(enemyAir.manifest) do
            if id~=r.id and not enemyAir.requests[id] and other.model==r.model and other.base==r.base
                and enemyAir.readyAircraft(other,now) then matchingReserve=true;break end
        end
        if not matchingReserve and now-started<90 then return false end
    end
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    local stand,departure,mode=enemyAir.departure(b,info,r.id,plan.speed,x,z,takeoffTask)
    if not stand then return false end
    local stands={{stand=stand,departure=departure}}
    if mode=="parking" and #selected>1 then
        local blocks={{x=stand.x,z=stand.z,rad=info.rad}}
        for i=2,#selected do
            local nextStand=Parking.choose(rows(b),blocks,info.mode,info.rad,clear)
            if not nextStand then break end
            stands[#stands+1]={stand=nextStand,departure=departure}
            blocks[#blocks+1]={x=nextStand.x,z=nextStand.z,rad=info.rad}
        end
    end
    while #selected>#stands do selected[#selected]=nil end
    local route=enemyAir.sortieRoute(departure,target,p,b:getID(),plan,takeoffTask,patrolTask,landingTask)
    local pylons={}
    if grant then for _,index in ipairs(profile.pylons) do pylons[index]={CLSID=profile.clsid} end end
    local units,members={},{}
    for i,entry in ipairs(selected) do
        local unitName=i==1 and name or (name.."-"..i)
        units[#units+1]={name=unitName,type=entry.row.model,skill="High",
            parking=stands[i].stand.id,
            x=stands[i].stand.x,y=stands[i].stand.z,alt=stands[i].stand.y,alt_type="BARO",
            speed=stands[i].departure.speed,heading=stands[i].stand.heading,
            callsign=100+((enemyAir.serial*4+i)%900),onboard_num=string.format("%03d",(enemyAir.serial*4+i)%999+1),
            payload={pylons=pylons,fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=0}}
        members[#members+1]={id=entry.id,name=unitName,model=entry.row.model,base=entry.row.base}
    end
    local data={name=groupName,task=profile and (profile.role=="bomber" and "Pinpoint Strike" or profile.role=="strike" and "CAS" or "CAP") or "Nothing",
        lateActivation=false,uncontrolled=false,route={points=route},units=units}
    local record={name=name,group=groupName,departure=mode,departurePoint=stand,waypointPlan=plan,
        members=members,memberCount=#members,dutyTracked=not strikeTarget,dutyTarget=target,
        recon=reconTarget~=nil,reconSite=reconTarget and reconTarget.id,reconReview=reconTarget and reconTarget.review,
        qrf=qrf and qrf.site,qrfAt=qrf and qrf.at,capSite=not (reconTarget or qrf or strikeTarget) and r.base or nil,
        strikeSite=strikeTarget and strikeTarget.site.id,strikeAt=strikeTarget and strikeTarget.seconds,
        operationId=strikeTarget and strikeTarget.operationId,cleanRecon=reconTarget~=nil and grant==nil,
        expectedMissiles=profile and profile.category=="missile" and profile.count or nil,
        expectedBombs=profile and profile.category=="bomb" and profile.count or nil}
    for _,entry in ipairs(selected) do
        enemyAir.requests[entry.id]=nil;enemyAir.assignments[entry.id]=nil
        enemyAir.requestStarted[entry.id]=nil;enemyAir.grants[entry.id]=nil
    end
    checkpointRequested=true
    log("Red formation assembled "..r.id.." size="..#members.." role="..role.." base="..r.base)
    return enemyAir.beginSpawn(r,record,data,Group.Category.AIRPLANE,now)
end
-- Combine verified host memory with newer native positive air reports.
-- This does not query Blue ground truth or wait for the next autosave.
function enemyAir.qrfCandidates(now)
    local at=campaignOffset+math.floor(now-started)
    local result,seen={},{}
    local fresh={}
    for id,row in pairs(enemyAir.intel) do
        local site=territoryCapture.byId[id]
        if site and site.owner=="red" and row.air>0 and at>=row.seconds and at-row.seconds<900 then
            fresh[#fresh+1]={site=id,at=row.seconds,air=row.air}
        end
    end
    -- A Red-owned sector alert is enough for a game patrol; no bogus
    -- hostile coordinates or located intelligence record is created.
    for id,alert in pairs(enemyAir.localAlerts or {}) do
        local site=territoryCapture.byId[id]
        if at-alert.at>=900 or not site or site.owner~="red" then enemyAir.localAlerts[id]=nil
        elseif at>=alert.at then
            local found=false
            for _,r in ipairs(fresh) do
                if r.site==id then r.at=math.max(r.at,alert.at);r.alert=alert.reason;found=true;break end
            end
            if not found then fresh[#fresh+1]={site=id,at=alert.at,air=0,alert=alert.reason} end
        end
    end
    table.sort(fresh,function(a,b)
        if a.air~=b.air then return a.air>b.air end
        if a.at~=b.at then return a.at>b.at end
        return a.site<b.site
    end)
    -- Retain the host's regional round-robin ordering. New native reports
    -- can enter directly until the host has incorporated them.
    for _,request in ipairs(enemyAir.qrfQueue) do
        if at>=request.at and at-request.at<900 then
            local site=territoryCapture.byId[request.site]
            if site and site.owner=="red" then
                local row=enemyAir.intel[request.site]
                local stamp=row and row.air>0 and row.seconds or request.at
                local alert=(enemyAir.localAlerts or {})[request.site]
                local new={site=request.site,at=math.max(request.at,stamp,alert and alert.at or 0),sustained=request.sustained,alert=alert and alert.reason}
                result[#result+1]=new;seen[request.site]=true
            end
        end
    end
    for _,request in ipairs(fresh) do
        if not seen[request.site] then result[#result+1]=request;seen[request.site]=true end
    end
    return result
end
-- Quiet campaign: three combat slots; active game reports permit bounded extra sorties.
function enemyAir.regionKey(id)
    local site=territoryCapture.byId[id]
    if not site then return nil end
    if not enemyAir.regionOrigin then
        local x,z=site.x,site.z
        for _,other in pairs(territoryCapture.byId) do x=math.min(x,other.x);z=math.min(z,other.z) end
        enemyAir.regionOrigin={x=x,z=z}
    end
    return math.floor((site.x-enemyAir.regionOrigin.x)/100000)..":"..math.floor((site.z-enemyAir.regionOrigin.z)/100000)
end
function enemyAir.combatLimit(now)
    -- No strategic sortie ceiling. Native work remains serialized by the tick.
    return math.huge
end
-- QRF responses can contain any number of separately paid airframes.
-- Cooldowns age evidence and avoid replaying a stale alert; they are not
-- aircraft-count or formation-size ceilings.
function enemyAir.recordQrf(site,at,now,quantity)
    enemyAir.qrfWaves=enemyAir.qrfWaves or {}
    local wave=enemyAir.qrfWaves[site]
    if not wave or now>=wave.untilAt then wave={count=0,untilAt=now+600};enemyAir.qrfWaves[site]=wave end
    wave.count=wave.count+(quantity or 1)
    enemyAir.qrfServed[site]=math.max(enemyAir.qrfServed[site] or -1,at)
    enemyAir.qrfCooldown[site]=wave.untilAt
end
function enemyAir.pickQrf(now,skip,wanted)
    local at=campaignOffset+math.floor(now-started)
    local occupied,regions,reserved={},{},{}
    local function reserve(id,pending)
        if not id then return end
        occupied[id]=(occupied[id] or 0)+1
        if pending then reserved[id]=(reserved[id] or 0)+1 end
        local cell=enemyAir.regionKey(id)
        if cell then regions[cell]=true end
    end
    for _,flight in pairs(enemyAir.flights) do
        if not flight.returning and not flight.retiring then reserve(flight.qrf) end
    end
    for _,flight in pairs(enemyAir.pendingSpawn) do reserve(flight.qrf,true) end
    for id,job in pairs(enemyAir.assignments) do
        if id~=skip and enemyAir.requests[id] and job.kind=="qrf" then reserve(job.site,true) end
    end
    local second,regional
    for _,request in ipairs(enemyAir.qrfCandidates(now)) do
        local id=request.site
        local site=territoryCapture.byId[id]
        local wave=(enemyAir.qrfWaves or {})[id]
        local count=occupied[id] or 0
        local first=(enemyAir.qrfServed[id] or -1)<request.at and now>=(enemyAir.qrfCooldown[id] or 0)
        local follow=wave and now<wave.untilAt
        if (not wanted or id==wanted) and site and site.owner=="red"
            and at>=request.at and at-request.at<900 and (first or follow) then
            if wanted then return request end
            if count==0 and not regions[enemyAir.regionKey(id)] then return request end
            if count==0 and request.sustained and not regional then regional=request end
            if not second then second=request end
        end
    end
    return regional or second
end
-- Reuse a spare airborne game patrol rather than launching another aircraft.
-- One CAP remains on its original assignment; only a verified controller is retasked.
function enemyAir.retaskQrf(now)
    local request=enemyAir.pickQrf(now)
    if not request or now<(enemyAir.nextRetask or 0) then return false end
    enemyAir.nextRetask=now+30
    local site=territoryCapture.byId[request.site]
    local count,best,bestDistance=0,nil,nil
    for id,r in pairs(enemyAir.flights) do
        if enemyAir.states[id]=="p" and not r.retiring and not r.returning then
            local u=enemyAir.unit(r)
            if u and u:inAir() then count=count+1 end
            local fuel=u and u:getFuel()
            if u and u:inAir() and finite(fuel) and fuel>0.35 then
                local armed=false
                for _,entry in pairs(u:getAmmo() or {}) do
                    if entry.desc and entry.desc.category==Weapon.Category.MISSILE and (entry.count or 0)>0 then armed=true end
                end
                local p=u:getPoint()
                local home=enemyAir.home(r)
                if armed and p and home then
                    local d=distance(p,site)
                    if not bestDistance or d<bestDistance or (d==bestDistance and tonumber(id)<tonumber(best.id)) then
                        best,bestDistance=r,d
                    end
                end
            end
        end
    end
    if count<1 or not best then return false end
    -- If only one fighter is actually available, an own-site alert may
    -- temporarily redirect it. Resume ordinary CAP as soon as reserves allow.
    if count==1 and (not request.alert or enemyAir.pickAircraft("fighter",now,request.site,nil,request)) then return false end
    local u=enemyAir.unit(best)
    local home=enemyAir.home(best)
    local g=u and u:getGroup()
    local controller=g and g:getController()
    if not controller or not home then return false end
    local p,h=u:getPoint(),home:getPoint()
    local plan=enemyAir.planWaypoints(spec(best.model),"qrf",enemyAir.routeUrgency(request,now),p,site,h)
    if not plan then return false end
    local start,patrol,finish=enemyAir.patrolTasks(true,site.x,site.z,plan.altitude,plan.station)
    local departure=enemyAir.routePoint(p,p.y,plan.speed,start)
    local route=enemyAir.sortieRoute(departure,site,h,home:getID(),plan,start,patrol,finish)
    if controller:setTask({id="Mission",params={route={points=route}}})==false then return false end
    best.qrf=request.site;best.qrfAt=request.at;best.capSite=nil;best.waypointPlan=plan
    best.dutyTracked=true;best.dutyTarget={x=site.x,z=site.z};best.dutyVerified=nil
    enemyAir.logWaypointPlan(best.id,plan)
    enemyAir.recordQrf(request.site,request.at,now)
    enemyAir.change(best.id,"q")
    log("Red airborne patrol reassigned "..best.id.." site "..request.site)
    return true
end
-- Report native presence separately from the durable operations ledger.
function enemyAir.reportPresence(now)
    if now<(enemyAir.nextPresence or 0) then return end
    enemyAir.nextPresence=now+10
    local pending,verified,airborne,missing=0,0,0,0
    local at=campaignOffset+math.floor(now-started)
    local function job(r)
        if r.delivery then return "delivery",r.delivery end
        if r.reconSite then return "recon",r.reconSite end
        if r.strikeSite then return "strike",r.strikeSite end
        if r.qrf then return "qrf",r.qrf end
        return "cap",r.capSite or r.base or 0
    end
    local function report(id,phase,age,fuel,kind,site,plan)
        local suffix=plan and (" "..plan.role.." "..plan.urgency.." "..math.floor(plan.altitude).." "..math.floor(plan.speed).." "..math.floor(plan.station)) or ""
        log("red live flight "..debugSession.." "..id.." "..phase.." "..at.." "..age.." "..fuel.." "..kind.." "..site..suffix)
    end
    for id,r in pairs(enemyAir.pendingSpawn) do
        pending=pending+1
        local kind,site=job(r);report(id,"registering",0,-1,kind,site,r.waypointPlan)
    end
    for id,assignment in pairs(enemyAir.assignments) do
        if enemyAir.requests[id] then report(id,"planned",0,-1,assignment.kind,assignment.site) end
    end
    for _,r in pairs(enemyAir.flights) do
        local ok,present,inAir=pcall(function()
            local u=enemyAir.unit(r)
            if not u or u:getLife()<=0 then return false,false end
            return true,u:inAir()
        end)
        if ok and present then
            verified=verified+1
            if inAir then airborne=airborne+1 end
            local phase=inAir and (r.returning and "returning" or "airborne") or r.retiring and "retiring" or r.airborne and "landed" or "departing"
            local fuel=-1
            local read,value=pcall(function()return enemyAir.unit(r):getFuel()end)
            if read and finite(value) then fuel=math.max(0,math.min(200,math.floor(value*100+0.5))) end
            local age=r.airborneSince and math.max(0,math.floor(now-r.airborneSince)) or 0
            local kind,site=job(r);report(r.id,phase,age,fuel,kind,site,r.waypointPlan)
        else missing=missing+1 end
    end
    for id,alert in pairs(enemyAir.localAlerts or {}) do
        if at>=alert.at and at-alert.at<900 and territoryCapture.byId[id] and territoryCapture.byId[id].owner=="red" then
            log("red sector alert "..debugSession.." "..id.." "..alert.at.." "..alert.reason)
        end
    end
    enemyAir.reportCounterPlans(now,at)
    enemyAir.reportObjectives(at)
    log("red presence "..debugSession.." "..(campaignOffset+math.floor(now-started)).." "..pending.." "..verified.." "..airborne.." "..missing)
end
function enemyAir.strikeTarget(now,skip,wanted)
    local at=campaignOffset+math.floor(now-started)
    local assigned={}
    for _,flight in pairs(enemyAir.flights) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    for _,flight in pairs(enemyAir.pendingSpawn) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    for id,job in pairs(enemyAir.assignments) do
        if id~=skip and enemyAir.requests[id] and job.kind=="strike" then assigned[job.site]=true end
    end
    local best
    local operation,request=enemyAir.counterObjective()
    local support=request and enemyAir.counterStage(operation,request,now,skip)=="needs-support"
    for id,row in pairs(enemyAir.intel) do
        local site=territoryCapture.byId[id]
        if (not wanted or id==wanted) and (not request or request.site~=id or support) and site and site.owner=="blue" and not assigned[id] and row.groundGroup and at>=row.seconds and at-row.seconds<900
            and (enemyAir.strikeServed[id] or -1)<row.seconds and now>=(enemyAir.strikeCooldown[id] or 0)
            and (row.airDefence or 0)==0 and not enemyAir.hasDefence(id,at) and (row.air or 0)<3 then
            local ok,valid=pcall(function()
                local g=Group.getByName(row.groundGroup)
                return g and g:isExist() and g:getID()==row.groundGroupId and g:getCoalition()==coalition.side.BLUE
            end)
            local score=math.min(8,row.ground or 0)*5+(900-(at-row.seconds))/90
                - (row.airDefence or 0)*12-(row.air or 0)*6
            local joint=support and request.site==id
            if joint then score=score+100 end
            if ok and valid and (not best or score>best.score or (score==best.score and id<best.site.id)) then
                best={site=site,groupId=row.groundGroupId,seconds=row.seconds,score=score,operationId=joint and operation or nil}
            end
        end
    end
    return best
end
function enemyAir.modelRole(model)
    for _,p in pairs(enemyAir.profiles) do if p.model==model then return p.role end end
end
-- Session-local job reservations. The paid loadout handshake remains
-- unchanged; jobs are chosen before sending the request, not at its reply.
function enemyAir.readyAircraft(r,now)
    return r and (r.status=="a" or r.status=="f" or r.status=="p" or r.status=="r" or r.status=="q")
        and (not enemyAir.relocated[r.id] or enemyAir.relocated[r.id]==r.base)
        and not enemyAir.states[r.id] and not enemyAir.pendingSpawn[r.id]
        and now>=(enemyAir.cooldown[r.id] or 0) and now>=(enemyAir.modelRetry[r.model] or 0)
        and enemyAir.home(r)~=nil
end
function enemyAir.coverage(skip,nativeOnly)
    local caps,strikes,bases=0,0,{}
    local function flight(r)
        if r.returning or r.retiring then return end
        local quantity=enemyAir.memberSize(r)
        if r.strikeSite then strikes=strikes+quantity
        elseif not r.qrf and not r.recon and not r.delivery then
            caps=caps+quantity;bases[r.capSite or r.base]=true
        end
    end
    for _,r in pairs(enemyAir.flights) do flight(r) end
    for _,r in pairs(enemyAir.pendingSpawn) do flight(r) end
    for id,job in pairs(enemyAir.assignments) do
        if not nativeOnly and id~=skip and enemyAir.requests[id] then
            if job.kind=="cap" then caps=caps+1;bases[job.site]=true
            elseif job.kind=="strike" then strikes=strikes+1 end
        end
    end
    return caps,strikes,bases
end
function enemyAir.pickAircraft(role,now,site,capBases,response,location)
    local best,bestRank,bestAge,bestPreference
    local advanced={["MiG-29A"]=true,["MiG-29S"]=true,["Su-27"]=true,["J-11A"]=true}
    local wantAdvanced=response and response.sustained and
        ((tonumber(response.site)+(enemyAir.requestSerial or 0)*37)%100)<(enemyAir.advancedPercent or 0)
    local dest=location or (site and territoryCapture.byId[site])
    local capRegions={}
    for base in pairs(capBases or {}) do
        local cell=enemyAir.regionKey(base)
        if cell then capRegions[cell]=true end
    end
    for id,r in pairs(enemyAir.manifest) do
        local kind=enemyAir.drones[r.model] and "recon" or enemyAir.modelRole(r.model)
        if (kind==role or role=="ground" and (kind=="strike" or kind=="bomber"))
            and not enemyAir.requests[id] and enemyAir.readyAircraft(r,now) then
            local base=territoryCapture.byId[r.base]
            local rank=dest and base and distance(dest,base) or 0
            if not dest and capBases then
                local cell=enemyAir.regionKey(r.base)
                rank=capBases[r.base] and 2 or cell and capRegions[cell] and 1 or 0
            end
            local age=enemyAir.lastSortie[id] or -1
            local preference=role=="fighter" and ((advanced[r.model]==true)==(wantAdvanced==true)) and 0 or role=="fighter" and 1 or 0
            if not best or preference<bestPreference or (preference==bestPreference and (rank<bestRank or (rank==bestRank and (age<bestAge or (age==bestAge and tonumber(id)<tonumber(best.id)))))) then
                best,bestRank,bestAge,bestPreference=r,rank,age,preference
            end
        end
    end
    return best
end
function enemyAir.planRequest(now,extraOnly)
    return enemyAir.chooseCombatObjective(now,extraOnly)
end
function enemyAir.sameAssignment(a,b)
    return a and b and a.kind==b.kind and a.site==b.site and a.operationId==b.operationId
end
function enemyAir.queueFormation(row,job,now)
    if not row or not job then return 0 end
    local role=enemyAir.modelRole(row.model)
    if role~="fighter" and role~="strike" and role~="bomber" then return 1 end
    local count=0
    for id,assigned in pairs(enemyAir.assignments) do
        local other=enemyAir.manifest[id]
        if enemyAir.requests[id] and other and other.model==row.model and other.base==row.base
            and enemyAir.sameAssignment(assigned,job) then count=count+1 end
    end
    if count>=4 then return count end
    local candidates={}
    for id,other in pairs(enemyAir.manifest) do
        if id~=row.id and not enemyAir.requests[id] and other.model==row.model and other.base==row.base
            and enemyAir.readyAircraft(other,now) then candidates[#candidates+1]=other end
    end
    table.sort(candidates,function(a,b)return tonumber(a.id)<tonumber(b.id)end)
    for _,other in ipairs(candidates) do
        if count>=4 then break end
        enemyAir.requestSerial=enemyAir.requestSerial+1
        enemyAir.requests[other.id]=tostring(enemyAir.requestSerial)
        enemyAir.requestStarted[other.id]=now
        enemyAir.assignments[other.id]={kind=job.kind,site=job.site,operationId=job.operationId}
        count=count+1
    end
    if count>1 then
        checkpointRequested=true
        log("Red formation requests queued "..row.id.." size="..count.." role="..role.." base="..row.base)
    end
    return count
end
function enemyAir.releaseRequest(id,now)
    enemyAir.requests[id]=nil;enemyAir.assignments[id]=nil;enemyAir.requestStarted[id]=nil
    enemyAir.grants[id]=nil;checkpointRequested=true
    enemyAir.cooldown[id]=math.max(enemyAir.cooldown[id] or 0,now+120)
    log("red sortie request released "..id)
end
function enemyAir.reconstructJob(row,now)
    local role=enemyAir.modelRole(row.model)
    if role=="fighter" then
        local caps=enemyAir.coverage(row.id)
        local qrf=caps>0 and enemyAir.pickQrf(now,row.id)
        return qrf and {kind="qrf",site=qrf.site} or {kind="cap",site=row.base}
    elseif role=="strike" or role=="bomber" then
        local _,strikes=enemyAir.coverage(row.id)
        local target=strikes==0 and enemyAir.strikeTarget(now,row.id)
        if target then return {kind="strike",site=target.site.id,operationId=target.operationId} end
    end
end
function enemyAir.tryRecon(now)
    return enemyAir.chooseReconObjective(now)
end
function enemyAir.poll(players,now,mutate)
    if not enemyAir.synced then return false end
    enemyAir.reportPresence(now)
    local ok,busy=pcall(function()
        if enemyAir.observeSpawn(now,mutate) then return true end
        enemyAir.reconScan(now)
        if enemyAir.observe(now,mutate) then return true end
        if not mutate or not enemyAir.startupPublished then return false end
        if enemyAir.retaskQrf(now) then return true end
        if now<enemyAir.next then return false end
        enemyAir.next=now+15
        local ids={}
        for id in pairs(enemyAir.requests) do ids[#ids+1]=id end
        table.sort(ids,function(a,b)return tonumber(a)<tonumber(b)end)
        local pending=0
        for _,id in ipairs(ids) do
            local row=enemyAir.manifest[id]
            local age=now-(enemyAir.requestStarted[id] or now)
            local limit=enemyAir.grants[id] and 300 or 180
            if not enemyAir.readyAircraft(row,now) or age>=limit then
                enemyAir.releaseRequest(id,now)
            else
                local job=enemyAir.assignments[id] or enemyAir.reconstructJob(row,now)
                if job then enemyAir.assignments[id]=job;pending=pending+1
                else enemyAir.releaseRequest(id,now) end
            end
        end
        -- Update an unlaunched spare patrol if a new game report arrives.
        -- Keep at least one CAP assignment and preserve its paid loadout.
        local caps=enemyAir.coverage()
        if caps==0 then
            -- A queued fighter already has the right kind of paid request.
            -- Restore the baseline game patrol without another purchase.
            for _,id in ipairs(ids) do
                local job=enemyAir.assignments[id]
                local row=enemyAir.manifest[id]
                if job and job.kind=="qrf" and row and enemyAir.requests[id] then
                    enemyAir.assignments[id]={kind="cap",site=row.base}
                    caps=1
                    log("Red planned response restored baseline patrol "..id)
                    break
                end
            end
        end
        if caps>=2 then
            local qrf=enemyAir.pickQrf(now)
            if qrf then
                local site=territoryCapture.byId[qrf.site]
                local best,bestDistance
                for _,id in ipairs(ids) do
                    local job=enemyAir.assignments[id]
                    local row=enemyAir.manifest[id]
                    local base=row and territoryCapture.byId[row.base]
                    if job and job.kind=="cap" and enemyAir.requests[id] and base then
                        local d=distance(base,site)
                        if not best or d<bestDistance then best,bestDistance=id,d end
                    end
                end
                if best then
                    enemyAir.assignments[best]={kind="qrf",site=qrf.site}
                    log("Red planned patrol reassigned "..best.." site "..qrf.site)
                end
            end
        end
        -- Build compatible paid requests into a flight before processing grants.
        -- This prevents the first payment response from launching a singleton.
        local lead,leadJob
        for _,id in ipairs(ids) do
            local row,job=enemyAir.manifest[id],enemyAir.assignments[id]
            if row and job and enemyAir.requests[id] then lead,leadJob=row,job;break end
        end
        if not lead and pending==0 then
            local row,job=enemyAir.planRequest(now,false)
            if row then
                enemyAir.requestSerial=enemyAir.requestSerial+1
                enemyAir.requests[row.id]=tostring(enemyAir.requestSerial)
                enemyAir.requestStarted[row.id]=now
                enemyAir.assignments[row.id]=job
                lead,leadJob=row,job
                checkpointRequested=true
            end
        end
        if lead then
            enemyAir.queueFormation(lead,leadJob,now)
            ids={}
            for id in pairs(enemyAir.requests) do ids[#ids+1]=id end
            table.sort(ids,function(a,b)return tonumber(a)<tonumber(b)end)
        end
        -- All active and future groups are driven by resources and objectives,
        -- not a fixed count of concurrent combat or reconnaissance aircraft.
        local queue=enemyAir.paidQueue(ids,now)
        enemyAir.objectiveNote("queue",queue)
        for _,entry in ipairs(queue) do
            local id=entry.id
            local job=enemyAir.assignments[id]
            local row=enemyAir.manifest[id]
            local grant=enemyAir.grants[id]
            if job and enemyAir.requests[id] then
                local qrf,target
                if job.kind=="qrf" then
                    qrf=enemyAir.pickQrf(now,id,job.site)
                    if not qrf then
                        job={kind="cap",site=row.base};enemyAir.assignments[id]=job
                        entry.kind="cap";entry.site=row.base;entry.reason="reserve-coverage";entry.score=30
                    end
                elseif job.kind=="strike" then
                    target=enemyAir.strikeTarget(now,id,job.site)
                    if not target then enemyAir.releaseRequest(id,now);job=nil;entry.status="released" end
                end
                if job and grant and enemyAir.requests[id]==grant.nonce then
                    if enemyAir.launch(row,now,grant,nil,qrf,target) then
                        entry.status="selected";enemyAir.objectiveNote("queue",queue);return true
                    end
                    entry.status="forming-or-native-unavailable"
                end
            end
        end
        enemyAir.objectiveNote("queue",queue)
        if enemyAir.tryRecon(now) then return true end
        return false
    end)
    if not ok then
        if now>=(enemyAir.nextWarning or 0) then warn("Red flight poll: "..tostring(busy));enemyAir.nextWarning=now+60 end
        -- The tick may have attempted a native mutation before an exception.
        -- Do not permit a second native mutation this tick; retry other frames later.
        enemyAir.next=math.max(enemyAir.next,now+30)
        return true
    end
    return busy
end
world.addEventHandler({onEvent=function(_,e)
    local death=e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_UNIT_LOST
    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH
    local landed=e.id==E.S_EVENT_LAND
    local birth=E.S_EVENT_BIRTH and e.id==E.S_EVENT_BIRTH
    local takeoff=(E.S_EVENT_TAKEOFF and e.id==E.S_EVENT_TAKEOFF) or (E.S_EVENT_RUNWAY_TAKEOFF and e.id==E.S_EVENT_RUNWAY_TAKEOFF)
    if not e.initiator or not (death or touch or landed or birth or takeoff) then return end
    local ok,name,id=pcall(function()return e.initiator:getName(),e.initiator:getID()end)
    if not ok then return end
    local function inspect(records)
        for _,r in pairs(records) do
            for _,member in ipairs(enemyAir.memberList(r)) do
                if member.name==name and (not member.unitId or member.unitId==id) then
                    local matched,identity=pcall(function()
                        return e.initiator:getTypeName()==member.model and e.initiator:getCoalition()==coalition.side.RED
                    end)
                    if matched and identity then
                        member.everPresent=true
                        if death then member.dead=true end
                        if takeoff then member.airborneSince=member.airborneSince or timer.getTime() end
                        local allDead=true
                        for _,other in ipairs(enemyAir.memberList(r)) do if not other.dead then allDead=false;break end end
                        r.dead=allDead
                    end
                end
            end
        end
    end
    inspect(enemyAir.pendingSpawn)
    if birth then return end
    for _,r in pairs(enemyAir.flights) do
        for _,member in ipairs(enemyAir.memberList(r)) do
            if member.name==name and member.unitId==id and not r.retiring then
                if death then member.dead=true
                elseif takeoff then
                    r.airborne=true;r.airborneSince=r.airborneSince or timer.getTime()
                    log("Red formation takeoff event "..r.id.." member="..member.id)
                else
                    local same,home=pcall(function()
                        local b=enemyAir.home(r)
                        return b and e.place and e.place:getID()==b:getID()
                    end)
                    if same and home then
                        r.airborne=true;r.touchAtHome=true
                        if landed then
                            r.landedAtHome=true
                            log("Red formation landing event "..r.id.." member="..member.id)
                        end
                    end
                end
            end
        end
    end
end})

