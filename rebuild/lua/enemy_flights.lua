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
    if not base() then return "hq" end
    if not depot.ready then return "warehouse" end
    if not StasiDebug.playerBudgetReady then return "budget" end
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
    if depot.blocked or not depot.ready or not StasiDebug.playerBudgetReady or not enemyAir.synced then return false end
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
    local job=r.seadId and "sead" or r.wasEscort and "escort" or r.delivery and "delivery" or r.awacs and "awacs" or r.recon and "recon" or r.strikeSite and "strike" or r.qrf and "qrf" or "cap"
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
    if not r.dutyTracked or r.dutyVerified or r.returning or (r.recon and not r.awacs) or r.delivery or r.strikeSite then return end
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
    for id,nonce in pairs(enemyAir.requests) do
        local job=enemyAir.assignments[id]
        requests[#requests+1]=id..":"..nonce..(job and job.kind=="sead" and ":s" or "")
    end
    table.sort(requests)
    return (#parts>0 and table.concat(parts,"|") or "none").."~"..(#requests>0 and table.concat(requests,"|") or "none").."~"..enemyAir.reconWire().."~"..enemyAir.upgradeWire().."~"..enemyAir.counterWire().."~"..enemyAir.outcomeWire().."~"..enemyAir.trackWire()
end
-- An expired plan stops influencing the mission if host updates are interrupted.
function enemyAir.currentPlan(now)
    local p=enemyAir.commander
    if p and campaignOffset+math.floor(now-started)<p.expires then return p end
end
function enemyAir.readPlan(wire)
    if not wire:find("~P:",1,true) then return wire,nil end
    local body,site,prediction,probe,avoid,mode,expires=wire:match("^(.+)~P:(%d+):(%d+):(%d+):(%d+):(%a+):(%d+)$")
    if not body or body:find("~P:",1,true) then return nil end
    if not ({defend=true,expand=true,observe=true,reclaim=true,recover=true})[mode] then return nil end
    local plan={mode=mode,expires=tonumber(expires)}
    if plan.expires>1000001800 then return nil end
    for key,value in pairs({site=site,prediction=prediction,probe=probe,avoid=avoid}) do
        local id=tonumber(value)
        if id~=0 and not territoryCapture.byId[id] then return nil end
        plan[key]=id
    end
    return body,plan
end
function StasiDebug.enemyAircraft(session,wire)
    if not ready or terminal or session~=debugSession or type(wire)~="string" or #wire>=131072 then return "unavailable" end
    local plan
    wire,plan=enemyAir.readPlan(wire)
    if not wire then return "invalid" end
    local incoming,grants,targets,qrf,upgrades,counter={},{},{},{},{},{}
    local replacementSources,replacementConfirmed={},{}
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
                            local support
                            if suffix and suffix:find(":a:",1,true) then
                                local before,n,stamp,returned=suffix:match("^(.-):a:([12]):(%d+):([01])$")
                                if not before or status~="p" or tonumber(stamp)<tonumber(id) or #stamp>9 then return "invalid" end
                                support={attempts=tonumber(n),finished=tonumber(stamp),returned=returned=="1"}
                                suffix=before
                            end
                            local expansion=suffix and suffix:sub(1,2)==":e"
                            if expansion then suffix=suffix:sub(3) end
                            local site=raw and territoryCapture.byId[tonumber(raw)]
                            if not id or #id>9 or not site or (expansion and site.kind=="airbase") or site.openingOwner=="blue" or counter[id]
                                or (expansion and site.openingOwner~="neutral") or (suffix~="" and suffix~=":h" and suffix~=":g")
                                or (status=="s" and suffix~="") then return "invalid" end
                            counter[id]={site=site.id,status=status,support=support,expansion=expansion,hold=suffix==":h",ground=suffix==":g"}
                        end
                    end
                    if upgradeWire=="none" then upgradeWire="" end
                    for token in upgradeWire:gmatch("[^|]+") do
                        local raw,confirmed,sourceWire=token:match("^(%d+):(%d+):([%d,]+)$")
                        local id=tonumber(raw);confirmed=tonumber(confirmed)
                        if not id or not garrison.sites[id] or upgrades[id] then return "invalid" end
                        local sources={}
                        for n in sourceWire:gmatch("%d+") do sources[#sources+1]=tonumber(n) end
                        if confirmed>#sources or confirmed<#sources-1 then return "invalid" end
                        upgrades[id]=confirmed==#sources and "a" or "p"
                        replacementSources[id]=sources;replacementConfirmed[id]=confirmed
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
                    if not site or site.openingOwner=="blue" or not at or at>=1000000000 or seen[id] or #qrf>=8 then return "invalid" end
                    seen[id]=true;qrf[#qrf+1]={site=id,at=at,sustained=sustained}
                end
            end
            if targetWire=="none" then targetWire="" end
            for token in targetWire:gmatch("[^|]+") do
                local id=tonumber(token)
                if not id or not territoryCapture.byId[id] or #targets>=13 then return "invalid" end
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
    for id,req in pairs(counter) do
        if req.status=="p" and not enemyAir.counterRequests[id] then
            enemyAir.nextDelivery=0;enemyAir.next=0
        end
    end
    enemyAir.counterRequests=counter
    for id,r in pairs(counter) do
        if r.status=="s" then enemyAir.counterSpent[id]=true end
        if r.support and not enemyAir.counterSupport[id] then enemyAir.counterSupport[id]=r.support end
    end
    enemyAir.upgrades=upgrades
    enemyAir.upgradeSources=replacementSources
    enemyAir.upgradeConfirmed=replacementConfirmed
    for id,count in pairs(replacementConfirmed) do
        if count>(enemyAir.upgradeApplied[id] or 0) and not enemyAir.installUpgrade(id,true) then return "invalid" end
    end
    -- Wake the bounded dispatcher when new stock or a new paid grant arrives.
    for id,row in pairs(incoming) do
        if not enemyAir.manifest[id] or enemyAir.manifest[id].base~=row.base then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    for id,grant in pairs(grants) do
        local old=enemyAir.grants[id]
        if not old or old.nonce~=grant.nonce then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    enemyAir.pictureCache=nil
    enemyAir.commander=plan
    enemyAir.hostDefence=defence;enemyAir.advancedPercent=advanced;enemyAir.hostReviews=reviews
    enemyAir.manifest=incoming;enemyAir.grants=grants;enemyAir.reconTargets=targets;enemyAir.qrfQueue=qrf;enemyAir.synced=true
    return "accepted"
end
function enemyAir.change(id,state)
    if enemyAir.states[id]==state then return end
    if state=="l" and Fleet and Fleet.services then Fleet.services.redLoss() end
    enemyAir.states[id]=state;checkpointRequested=true
    log("red airframe "..id.." "..(state or "available"))
end
function enemyAir.home(r)
    local base=r.returnBase or r.base
    if Fleet and Fleet.services and Fleet.services.closed(base,"r") then return nil end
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
function enemyAir.quarantineCount()
    local combat,recon,delivery=0,0,0
    for id,r in pairs(enemyAir.quarantine) do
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
        if r.delivery then delivery=delivery+1 elseif r.recon then recon=recon+1 else combat=combat+1 end
    end
    return combat,recon,delivery
end
function enemyAir.finish(id,state,now)
    local record=enemyAir.flights[id]
    if record and state=="l" then
        local site=record.qrf or record.capSite
        if site then enemyAir.qrfLosses[site]=now+900 end
    end
    if enemyAir.opening.id==id then
        if enemyAir.opening.cruise~="fired" then enemyAir.opening.cruise="unconfirmed" end
        enemyAir.opening.id=nil
    end
    enemyAir.recordOutcome(record,state)
    enemyAir.flights[id]=nil;enemyAir.cooldown[id]=now+300
    if state=="h" then enemyAir.hold(id,record,"flight outcome unverified")
    else enemyAir.change(id,state) end
end
function enemyAir.unit(r)
    local u=Unit.getByName(r.name)
    if u and u:isExist() and u:getID()==r.unitId then return u end
end
-- All new Red sorties originate on the ground. Previous native registration
-- failures are investigated through a bounded warehouse authorization and retry.
enemyAir.departureFloor={}
enemyAir.departureDefault=1
function enemyAir.departure(b,info,id,speed,x,z,task)
    return Fleet.aircraft.departure(b,info,enemyAir.departureFloor[id] or enemyAir.departureDefault,speed,x,z,task,enemyAir.pendingSpawn)
end
-- Destroy only a known, live native instance. Confirm disappearance on later
-- ticks before releasing ownership; do not regard a destroy call as a receipt.
function enemyAir.retireFormation(r,g,now,nextMode)
    local formation=r.formation
    if formation.remaining and formation.remaining>0 then return false end
    local members={}
    for _,u in pairs(g:getUnits() or {}) do
        if u:isExist() and u:getLife()>0 then
            local f=formation.members[u:getName()]
            if not f or enemyAir.flights[f.id]~=f or f.retiring or f.dead or f.unitId~=u:getID()
                or u:getTypeName()~=f.model or u:getCoalition()~=coalition.side.RED or u:getPlayerName()
                or not Fleet.aircraft.stationary(u,2) then return false end
            local b=enemyAir.home(f)
            local p=u:getPoint()
            if not b or not p or not (Fleet.aircraft.onField(b,p) or f.touchAtHome and distance(b:getPoint(),p)<6000^2) then return false end
            if f.airborne then
                if not f.stopped or now-f.stopped<(f.landedAtHome and 15 or 30) then return false end
            elseif not f.departureStopped or now-f.departureStopped<180 then return false end
            members[#members+1]=f
        end
    end
    if #members==0 then return false end
    for _,f in ipairs(members) do
        f.retiring=true;f.retireAt=now
        f.retryDeparture=not f.airborne and (f.departure=="parking" and 2 or 1) or nil
    end
    local ok,err=pcall(function()g:destroy()end)
    if not ok then
        for _,f in ipairs(members) do f.retiring=nil;enemyAir.finish(f.id,"h",now) end
        warn("Red formation retirement failed "..tostring(err))
    end
    return true
end
function enemyAir.retireGround(r,u,now,nextMode)
    local g=u:getGroup()
    if not g or not g:isExist() or g:getName()~=r.group then return false end
    if r.formation then return enemyAir.retireFormation(r,g,now,nextMode) end
    r.retiring=true;r.retireAt=now;r.retryDeparture=nextMode
    local ok,err=Fleet.aircraft.retire(r.group,r.name,r.model,coalition.side.RED,r.unitId,g:getID(),true)
    if not ok then r.retiring=nil;enemyAir.finish(r.id,"h",now);warn("Red retirement failed "..tostring(err)) end
    return true
end
-- Return through DCS's native flight task. The purchased identity and fleet
-- accounting stay unchanged until a stationary landing is actually recovered.
function enemyAir.recoveryRoute(r,p,home,low,hold,now)
    local info=spec(r.model)
    local zones=enemyAir.routeZones(now,{returning=true})
    local function try(b)
        return enemyAir.gameReturnDiversion(p,b:getPoint(),b:getID(),info,r.recon and not r.awacs,hold,zones)
    end
    if home and not low then
        local route,plan=try(home)
        if route then return home,r.returnBase or r.base,route,plan end
    end
    local candidates={}
    for id,site in pairs(territoryCapture.byId) do
        if site.kind=="airbase" and site.owner=="red" and territoryCapture.nativeReady[id]
            and (low or not home or id~=(r.returnBase or r.base))
            and not (Fleet and Fleet.services and Fleet.services.closed(id,"r")) then
            local b=territoryCapture.resolveAirbase(site)
            if b and b:getCoalition()==coalition.side.RED then
                candidates[#candidates+1]={base=b,id=id,d=math.sqrt(distance(p,b:getPoint()))}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.d~=b.d then return a.d<b.d end
        return a.id<b.id
    end)
    local best,route,plan
    for i=1,math.min(#candidates,6) do
        local c=candidates[i]
        if plan and c.d>=plan.length then break end
        local path,proposal=try(c.base)
        if path and (not plan or proposal.length<plan.length) then
            best,route,plan=c,path,proposal
        end
    end
    if best then return best.base,best.id,route,plan end
    -- Preserve the existing native landing task if every approach is blocked.
    -- Only a fuel emergency or loss of home permits a last-resort landing.
    if (low or not home) and candidates[1] then
        local c=candidates[1]
        route,plan=enemyAir.gameReturnDiversion(p,c.base:getPoint(),c.base:getID(),info,r.recon and not r.awacs,hold,{})
        if route then
            log("Red emergency recovery "..r.id.." no clear approach to available fields")
            return c.base,c.id,route,plan
        end
    end
end
function enemyAir.tryGameDiversion(r,u,home,now)
    if not r.samDirty then return "clear" end
    local target=r.dutyTarget or r.dest
    local p=u:getPoint()
    if not target or not p or not r.missionTasks or not r.waypointPlan then return "blocked" end
    local obstacles=enemyAir.routeZones(now,r)
    if #obstacles==0 then r.samDirty=nil;return "clear" end
    -- A completed ground delivery must not be issued a second time.
    if r.delivered then return "completed" end
    local route,plan=enemyAir.gameDiversionRoute(p,target,home:getPoint(),home:getID(),spec(r.model),
        r.waypointPlan,r.missionTasks,obstacles,r.samDiverted or r.waypointPlan.detour)
    if not route then
        if plan=="clear" then r.samDirty=nil;r.returnReason=nil end
        return plan
    end
    local group=u:getGroup()
    local controller=group and group:getController()
    if not controller or controller:setTask({id="Mission",params={route={points=route}}})==false then return "pending" end
    r.samDirty=nil;r.samDiverted=true;r.returnReason="sam-diverted";r.waypointPlan=plan;r.gameRoute=route;r.gameRouteIndex=nil
    enemyAir.logWaypointPlan(r.id,plan)
    return "diverted"
end
function enemyAir.checkReturn(r,u,now,mutate)
    if not mutate or (r.formation and r.formation.remaining>0) or now<(r.nextReturnCheck or 0) then return false end
    r.nextReturnCheck=now+15
    local home=enemyAir.home(r)
    if r.returning and home then
        if not r.samDirty then return false end
        local p=u:getPoint()
        local hold=r.gameReturnTask
        if not p or not hold then return false end
        local b,id,route,plan=enemyAir.recoveryRoute(r,p,home,false,hold,now)
        if not route then return false end
        local controller=u:getGroup():getController()
        if not controller or controller:setTask({id="Mission",params={route={points=route}}})==false then return false end
        if id~=(r.returnBase or r.base) then r.touchAtHome=nil;r.landedAtHome=nil end
        r.returnBase=id;r.gameRoute=route;r.gameRouteIndex=nil;r.waypointPlan=plan;r.samDirty=nil
        enemyAir.logWaypointPlan(r.id,plan)
        log("Red return route revalidated "..r.id)
        return true
    end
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
    local samAvoidance,completedDelivery=false,false
    local unsafe=r.qrf and enemyAir.unsafeResponse(r.qrf,now)
    local recall=unsafe
    if r.qrf and not recall then
        local latest=r.qrfAt or 0
        for _,report in ipairs(enemyAir.qrfCandidates(now)) do
            if report.site==r.qrf then latest=math.max(latest,report.at) end
        end
        recall=campaignOffset+math.floor(now-started)-latest>=600
    end
    if home and not recall and not low and not empty and not heldOperation and not r.escortFinished and not (r.escort and r.samDirty) then
        if not r.returning and r.samDirty then
            local status=enemyAir.tryGameDiversion(r,u,home,now)
            if status=="diverted" then return true end
            if status=="completed" then completedDelivery=true
            elseif status=="blocked" then samAvoidance=true
            else return false end
        else return false end
    end
    local p=u:getPoint()
    if not p then return false end
    local g=u:getGroup()
    local controller=g and g:getController()
    if not controller then return false end
    local roe={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
    local hold={id="ComboTask",params={tasks={roe}}}
    local b,id,route,plan=enemyAir.recoveryRoute(r,p,home,low,hold,now)
    if not b then return false end
    if controller:setTask({id="Mission",params={route={points=route}}})==false then return false end
    local escortReturn=r.escort~=nil or r.escortFinished
    r.escort=nil;r.escortFinished=nil
    r.returning=true;r.returnBase=id;r.returnAt=now;r.waypointPlan=plan;r.gameRoute=route;r.gameRouteIndex=nil;r.gameReturnTask=hold
    if recall then
        r.earlyReturn=true;r.returnReason=unsafe and "response-unsafe" or "alert-expired"
    elseif samAvoidance then
        r.earlyReturn=not r.delivered;r.returnReason="sam-avoidance"
        enemyAir.holdSamObjective(r,now)
    elseif completedDelivery then r.returnReason="sam-return-diverted"
    else r.returnReason=nil end
    r.samDirty=nil
    enemyAir.logWaypointPlan(r.id,plan)
    r.touchAtHome=nil;r.landedAtHome=nil
    log("Red return assigned "..r.id.." base "..id.." reason "..(samAvoidance and "detected air defence" or completedDelivery and "delivery complete, detected air defence" or not home and "home unavailable" or low and "low fuel" or heldOperation and "operation held" or recall and "response expired or unsafe" or escortReturn and "escort released" or "stores exhausted"))
    return true
end
function enemyAir.syncFormationRoute(r)
    if not r.formation then return end
    for _,other in pairs(r.formation.members) do
        if other~=r and not other.dead and not other.retiring then
            for _,key in ipairs({"returning","returnBase","returnAt","escort","escortFinished","waypointPlan","gameRoute","gameReturnTask",
                "returnReason","samDiverted","samDirty","earlyReturn"}) do other[key]=r[key] end
            other.gameRouteIndex=nil;other.gameZoneRevision=nil
            other.touchAtHome=nil;other.landedAtHome=nil
        end
    end
end
function enemyAir.observe(now,mutate)
    for id,r in pairs(enemyAir.flights) do
        if r.dead then enemyAir.finish(id,"l",now)
        elseif r.retiring then
            local outcome=Fleet.aircraft.retirement(r,r.group,r.name,now)
            if outcome=="gone" then
                if r.returnBase and r.returnBase~=r.base and not r.retryDeparture then
                    local site=territoryCapture.byId[r.returnBase]
                    if not site or site.owner~="red" then
                        enemyAir.finish(id,"h",now)
                        return false
                    end
                    enemyAir.relocated[id]=r.returnBase
                    checkpointRequested=true
                    log("Red diverted aircraft recovered "..id.." base "..r.returnBase)
                end
                enemyAir.finish(id,nil,now)
                if r.retryDeparture then
                    enemyAir.departureFloor[id]=r.retryDeparture
                    enemyAir.cooldown[id]=now+30
                    log("Red blocked departure recovered "..id.." next mode "..r.retryDeparture)
                else
                    enemyAir.departureFloor[id]=nil
                    log("Red landed and recovered "..id)
                end
            elseif outcome=="timeout" then enemyAir.finish(id,"h",now) end
        else
            local u=enemyAir.unit(r)
            if not u then
                r.missing=r.missing or now
                if now-r.missing>=10 then enemyAir.finish(id,"h",now) end
            elseif u:getLife()<=0 then enemyAir.finish(id,"l",now)
            else
                r.missing=nil
                if r.delivery and enemyAir.deliveryObserve(r,u,now,mutate) then return true end
                if u:inAir() then
                    if not r.airborneSince then
                        r.airborneSince=now
                        log("Red airborne "..id.." "..r.model)
                    end
                    r.airborne=true;r.onGroundAfterFlight=nil;r.stopped=nil;r.departureStopped=nil;r.touchAtHome=nil;r.landedAtHome=nil
                    enemyAir.observeDuty(r,u)
                    if enemyAir.checkReturn(r,u,now,mutate) then enemyAir.syncFormationRoute(r);return true end
                else
                    local b=enemyAir.home(r)
                    local p=u:getPoint()
                    local home=b and p and (Fleet.aircraft.onField(b,p) or r.touchAtHome and distance(b:getPoint(),p)<6000^2)
                    local slow=Fleet.aircraft.stationary(u,2)
                    if r.airborne then
                        r.onGroundAfterFlight=true
                        -- Native taxiing is preferred. After a home touchdown,
                        -- recover an aircraft that cannot get to a parking stand,
                        -- but never remove it during a moving landing roll.
                        if home and slow and (not r.delivery or r.returning or distance(p,r.dest)>250^2) then
                            if not r.stopped then
                                r.stopped=now
                                local age=math.floor(now-(r.airborneSince or now))
                                log("Red stationary after return "..id.." airborne interval "..age.."s")
                                if age<120 and not r.delivery then r.earlyReturn=true;warn("Red early return "..id.." "..r.model.." after "..age.."s") end
                            end
                            local delay=r.landedAtHome and 15 or 30
                            if mutate and now-r.stopped>=delay and enemyAir.retireGround(r,u,now) then return true end
                        else r.stopped=nil end
                    elseif home and slow and (r.departure=="parking" or r.departure=="runway") then
                        r.departureStopped=r.departureStopped or now
                        if mutate and now-r.departureStopped>=180 then
                            local nextMode=r.departure=="parking" and 2 or 1
                            if enemyAir.retireGround(r,u,now,nextMode) then return true end
                        end
                    else r.departureStopped=nil end
                end
                if now-(r.returnAt or r.started)>=(r.returning and 3600 or (r.recon or r.delivery) and 10800 or (r.qrf or r.strikeSite) and 3600 or 1800) then enemyAir.finish(id,"h",now) end
            end
        end
    end
    return false
end
-- DCS registers native aircraft/controllers asynchronously. Do not read
-- their ammunition or call controllers in the same tick as addGroup.
-- The preparation step deliberately zeros every native aircraft warehouse.
-- Temporarily authorize only the already-owned Red airframe being registered.
function enemyAir.reserveNativeAircraft(r,record,quantity)
    local b=enemyAir.home(r)
    if not b then return false end
    for _,pending in pairs(enemyAir.pendingSpawn) do
        if pending.airfieldId==b:getID() then return false end
    end
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse(),"native warehouse unavailable")
        local before=w:getItemCount(r.model)
        assert(type(before)=="number" and before>=0,"native aircraft stock unavailable")
        record.airfieldId=b:getID()
        local needed=quantity or 1
        if before<needed then
            record.nativeCredit=needed-before;record.creditBefore=before;record.creditTarget=needed
            w:setItem(r.model,needed)
            assert(w:getItemCount(r.model)==needed,"native aircraft credit not verified")
        end
    end)
    if not ok then
        warn("Red native warehouse authorization "..r.id.." "..tostring(err))
        enemyAir.releaseNativeAircraft(record)
    end
    return ok
end
function enemyAir.releaseNativeAircraft(record)
    if not record.nativeCredit then return end
    local credited=record.nativeCredit;record.nativeCredit=nil
    local ok,err=pcall(function()
        -- Never touch a field that has changed ownership.
        local b=enemyAir.home(record)
        if not b or b:getID()~=record.airfieldId then return end
        local w=assert(b:getWarehouse())
        local current=w:getItemCount(record.model)
        if current<=record.creditTarget and current>record.creditBefore then
            local target=math.max(record.creditBefore,current-credited)
            w:setItem(record.model,target)
            assert(w:getItemCount(record.model)==target,"native aircraft credit cleanup not verified")
        end
    end)
    if not ok then warn("Red native warehouse cleanup "..record.id.." "..tostring(err)) end
end
function enemyAir.clearPaidRequest(id,registered)
    if enemyAir.opening.id==id and not registered then
        enemyAir.opening.cruise="unavailable";enemyAir.opening.id=nil
    end
    enemyAir.requests[id]=nil
    enemyAir.assignments[id]=nil
    enemyAir.requestStarted[id]=nil
    enemyAir.grants[id]=nil
    checkpointRequested=true
end
function enemyAir.beginSpawn(r,record,data,category,now,peer,peerRecord)
    if enemyAir.pendingSpawn[r.id] or (enemyAir.flights or {})[r.id] or (enemyAir.quarantine or {})[r.id] then return false end
    if peer and (peer.id==r.id or peer.model~=r.model or peer.base~=r.base or enemyAir.pendingSpawn[peer.id]
        or (enemyAir.flights or {})[peer.id] or (enemyAir.quarantine or {})[peer.id]) then return false end
    local function prepare(row,rec)
        rec.id=row.id;rec.base=row.base;rec.model=row.model;rec.gameRoute=data.route and data.route.points
        rec.started=now;rec.checkAt=now+10;rec.deadline=now+40
    end
    prepare(r,record)
    local credit=record
    if peer then
        prepare(peer,peerRecord)
        credit={id=r.id,base=r.base,model=r.model}
    end
    if not enemyAir.reserveNativeAircraft(r,credit,peer and 2 or 1) then return false end
    record.airfieldId=credit.airfieldId
    if peer then
        local formation={members={[record.name]=record,[peerRecord.name]=peerRecord},credit=credit,remaining=2}
        record.formation=formation;peerRecord.formation=formation;peerRecord.airfieldId=credit.airfieldId
        enemyAir.pendingSpawn[peer.id]=peerRecord
    end
    if record.waypointPlan then enemyAir.logWaypointPlan(r.id,record.waypointPlan) end
    enemyAir.pendingSpawn[r.id]=record
    log("Red BEFORE addGroup "..r.id.." "..r.model.." "..record.group)
    local u=data.units[1]
    log("red spawn details "..debugSession.." "..r.id.." base="..r.base.." departure="..tostring(record.departure).." stand="..tostring(u.parking).." callsign="..tostring(u.callsign).." alt_type="..tostring(u.alt_type).." expected missiles="..(record.expectedMissiles or 0).." bombs="..(record.expectedBombs or 0))
    local ok,g=Fleet.aircraft.spawn(country.id.CJTF_RED,category,data)
    for _,rec in ipairs(peer and {record,peerRecord} or {record}) do
        rec.addAccepted=ok and g~=nil
        if not ok or not g then
            rec.addError="addGroup: "..tostring(g);rec.lastError=rec.addError
            warn("Red native launch returned uncertain "..rec.id.." "..rec.lastError)
        end
    end
    log("Red AFTER addGroup "..r.id.." returned="..tostring(record.addAccepted))
    return true
end
function enemyAir.releaseRegistration(r)
    if not r.formation then enemyAir.releaseNativeAircraft(r);return end
    local f=r.formation
    if r.registrationReleased then return end
    r.registrationReleased=true;f.remaining=f.remaining-1
    if f.remaining==0 then enemyAir.releaseNativeAircraft(f.credit) end
end
function enemyAir.verifySpawn(r)
    local u,why,absent,g=Fleet.aircraft.lookup(r.group,r.name,r.model,coalition.side.RED)
    if not absent then r.everPresent=true end
    if not u then return nil,why,absent end
    local controller=g:getController()
    if not controller then return nil,"controller not ready" end
    local ammo=u:getAmmo()
    if type(ammo)~="table" then
        -- DCS reports no ammunition table at all for an airframe that carries
        -- no weapons (recon UAVs and transport helicopters). A clean sortie
        -- bought no stores, so there is nothing to read back and nothing to
        -- double-credit. A paid loadout still requires an exact readback.
        if ammo==nil and not r.expectedMissiles and not r.expectedBombs then
            r.ammoUnavailable=true
            return u
        end
        return nil,"ammunition not ready"
    end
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
    -- Route already contains weapon-hold and patrol tasks. Do not overwrite
    -- the current waypoint's ROE after the aircraft begins moving.
    return u
end
function enemyAir.observeSpawn(now,mutate)
    if not mutate then return false end
    for id,r in pairs(enemyAir.pendingSpawn) do
        if now>=r.checkAt then
            r.checkAt=now+2
            if r.dead then
                enemyAir.releaseRegistration(r)
                enemyAir.clearPaidRequest(id)
                enemyAir.pendingSpawn[id]=nil
                enemyAir.recordOutcome(r,"l")
                enemyAir.change(id,"l")
                return true
            end
            local ok,u,why,absent=pcall(enemyAir.verifySpawn,r)
            if ok and absent then
                r.absentSince=r.absentSince or now
                r.absentChecks=(r.absentChecks or 0)+1
            else
                r.absentSince=nil;r.absentChecks=0
            end
            if ok and u then
                r.unitId=u:getID();r.airborne=u:inAir()
                if r.airborne then r.airborneSince=r.airborneSince or now end
                if r.ammoUnavailable then log("Red clean sortie registered without ammo readback "..id) end
                enemyAir.releaseRegistration(r)
                enemyAir.clearPaidRequest(id,true)
                enemyAir.pendingSpawn[id]=nil
                enemyAir.flights[id]=r;enemyAir.lastSortie[id]=now
                if r.reconReview then enemyAir.reviewVisits[r.reconReview]=now
                elseif r.reconSite then enemyAir.reconVisits[r.reconSite]=now end
                if enemyAir.opening.id==id then enemyAir.opening.cruise=r.airborne and "airborne" or "departing" end
                if r.strikeSite then
                    enemyAir.strikeServed[r.strikeSite]=r.strikeAt
                    enemyAir.strikeCooldown[r.strikeSite]=now+600
                    if r.seadId then Fleet.services.state.sead[r.strikeSite]=campaignOffset+math.floor(now-started)+600 end
                    enemyAir.lastGroundRole=enemyAir.lastGroundRole or {}
                    enemyAir.lastGroundRole[enemyAir.modelRole(r.model)]=now
                end
                if r.qrf then
                    enemyAir.recordQrf(r.qrf,r.qrfAt,now)
                end
                enemyAir.change(id,r.delivery and "t" or r.recon and "r" or r.qrf and "q" or (not r.strikeSite and r.expectedMissiles) and "p" or "f")
                log("Red native flight verified "..id.." "..r.model.." "..r.group)
                return true
            end
            local detail=ok and tostring(why) or tostring(u)
            if detail~=r.lastError then
                log("red spawn verification "..debugSession.." "..id.." "..detail:gsub("[%c]"," "):sub(1,240))
            end
            r.lastError=detail
            if now>=r.deadline then
                -- Only definitive absence permits another ground attempt.
                -- Keep the same paid request through a parking-to-runway retry.
                enemyAir.releaseRegistration(r)
                if not r.formation and r.addAccepted and not r.everPresent and ok and absent
                    and r.absentSince and now-r.absentSince>=20 and (r.absentChecks or 0)>=3 then
                    enemyAir.pendingSpawn[id]=nil
                    if r.departure=="parking" then
                        enemyAir.departureFloor[id]=2
                        if enemyAir.requests[id] then enemyAir.requestStarted[id]=now end
                        log("Red parking registration absent; queued runway departure "..id)
                    else
                        enemyAir.departureFloor[id]=nil
                        enemyAir.clearPaidRequest(id)
                        enemyAir.cooldown[id]=now+300
                        warn("Red runway registration absent; ground departure paused "..id)
                    end
                    checkpointRequested=true
                    return true
                end
                enemyAir.clearPaidRequest(id)
                -- Destroy only the verified identity we created; do not
                -- manufacture a replacement or refund an uncertain launch.
                local clean,err=pcall(function()
                    local g=Group.getByName(r.group)
                    local unit=Unit.getByName(r.name)
                    if not r.formation and g and g:isExist() and unit and unit:isExist() and unit:getTypeName()==r.model and unit:getCoalition()==coalition.side.RED then
                        local ug=unit:getGroup()
                        if ug and ug:getName()==r.group then g:destroy() end
                    end
                end)
                if not clean then warn("Red launch cleanup "..id.." "..tostring(err)) end
                enemyAir.pendingSpawn[id]=nil
                enemyAir.modelRetry[r.model]=now+600
                enemyAir.recordOutcome(r,"h")
                enemyAir.hold(id,r,r.addError and (r.addError.."; "..r.lastError) or r.lastError)
                return true
            end
        end
    end
    return false
end
-- Only a spare game patrol may leave its normal station for the plan.
-- Forward cover stays over a Red site and never creates a Blue track.
function enemyAir.guardStation(now,home)
    local plan=enemyAir.currentPlan(now)
    if not plan or plan.mode=="recover" then return nil end
    local caps,_,covered=enemyAir.coverage(nil,true)
    if caps==0 then return nil end
    local function eligible(s)
        return s and s.owner=="red" and not covered[s.id] and distance(home,s)<=100000^2
            and not enemyAir.unsafeResponse(s.id,now)
    end
    if plan.mode=="defend" then
        local site=territoryCapture.byId[plan.site]
        if eligible(site) then return site end
    end
    local predicted=territoryCapture.byId[plan.prediction]
    if eligible(predicted) then return predicted end
    if plan.mode~="expand" and plan.mode~="reclaim" then return nil end
    local target=territoryCapture.byId[plan.site]
    if not target then return nil end
    local funded=false
    for id,req in pairs(enemyAir.counterRequests) do
        if req.site==plan.site and req.status=="p" and not enemyAir.counterSpent[id] then funded=true;break end
    end
    if not funded then return nil end
    local best,range
    for _,site in pairs(territoryCapture.byId) do
        local d=distance(site,target)
        if d<=50000^2 and eligible(site) and (not best or d<range or (d==range and site.id<best.id)) then
            best,range=site,d
        end
    end
    return best
end
function enemyAir.launch(r,now,grant,reconTarget,qrf,strikeTarget,peer,peerGrant)
    if enemyAir.serviceHold(r) then return false end
    local awacs=r.model=="A-50"
    if awacs and (grant or qrf or strikeTarget or reconTarget) then return false end
    local b=enemyAir.home(r)
    if not b then return false end
    if enemyAir.samHoldActive(qrf and qrf.site or strikeTarget and strikeTarget.site.id or reconTarget and reconTarget.id or r.base,now,reconTarget and reconTarget.review) then return false end
    local info=spec(r.model)
    if not info or (info.mode~="plane" and info.mode~="large") then return false end
    local p=b:getPoint()
    local x,z=p.x+8000,p.z+8000
    local guard=grant and not (qrf or strikeTarget or awacs or reconTarget) and enemyAir.guardStation(now,p)
    if guard then x,z=guard.x,guard.z end
    if qrf then
        local site=territoryCapture.byId[qrf.site]
        if not site or site.owner~="red" or not grant then return false end
        x,z=site.x,site.z
    end
    if strikeTarget then
        local aim=strikeTarget.position or strikeTarget.site
        x,z=aim.x,aim.z
    end
    if reconTarget then
        x,z=reconTarget.x,reconTarget.z
    end
    local profile=grant and enemyAir.profiles[grant.profile]
    if grant and (not profile or profile.model~=r.model or enemyAir.requests[r.id]~=grant.nonce) then return false end
    if profile and profile.role~="fighter" and not strikeTarget then return false end
    if (profile and profile.sead or false)~=(strikeTarget and strikeTarget.seadId~=nil or false) then return false end
    local role=awacs and "awacs" or reconTarget and "recon" or qrf and "qrf" or strikeTarget and
        (profile and profile.role=="bomber" and "bomber" or "strike") or "cap"
    -- Give the native bomber task a work waypoint near its own field.
    -- The game controller decides release and flight to the map objective.
    if strikeTarget and strikeTarget.opening then
        local scale=math.min(0.25,15000/math.max(1,math.sqrt(distance(p,strikeTarget.site))))
        x,z=p.x+(x-p.x)*scale,p.z+(z-p.z)*scale
    end
    local target={x=x,z=z}
    local stand,departure,mode=enemyAir.departure(b,info,r.id,0,x,z,nil)
    if not stand then return false end
    local assignment={dutyTarget=target,reconReview=reconTarget and reconTarget.review,
        seadId=strikeTarget and strikeTarget.seadId,seadContacts=strikeTarget and strikeTarget.seadContacts}
    local objective=qrf and qrf.site or strikeTarget and strikeTarget.site.id or reconTarget and reconTarget.id
    local plan=enemyAir.planWaypoints(info,role,enemyAir.operationUrgency(objective,now,qrf),stand,target,p,false,
        {now=now,assignment=assignment})
    if not plan then return false end
    local altitude,speed=plan.altitude,plan.station
    local takeoffTask,patrolTask,landingTask=enemyAir.patrolTasks(grant~=nil,x,z,altitude,speed)
    if strikeTarget and strikeTarget.opening then
        takeoffTask,patrolTask,landingTask=enemyAir.openingTasks(strikeTarget.site)
    elseif strikeTarget then
        takeoffTask,patrolTask,landingTask=enemyAir.strikeTasks(strikeTarget.groupId)
    end
    if reconTarget or awacs then
        local hold={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
        takeoffTask={id="ComboTask",params={tasks={hold}}}
        patrolTask={id="ComboTask",params={tasks={hold,{number=2,enabled=true,auto=false,id="ControlledTask",params={
            task={id="Orbit",params={pattern="Circle",point={x=x,y=z},altitude=altitude,speed=speed}},
            stopCondition={duration=600}}}}}}
        landingTask=takeoffTask
        if awacs then
            -- Native DCS en-route service, not a synthetic contact feed.
            local service={number=2,enabled=true,auto=false,id="AWACS",params={}}
            takeoffTask={id="ComboTask",params={tasks={hold,service}}}
            patrolTask.params.tasks[2].number=3
            table.insert(patrolTask.params.tasks,2,service)
        end
    end
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    departure.task=takeoffTask
    local route=enemyAir.sortieRoute(departure,target,p,b:getID(),plan,takeoffTask,patrolTask,landingTask)
    local pylons={}
    if grant then
        for index,clsid in pairs(profile.payload) do pylons[index]={CLSID=clsid} end
    end
    local data={name=groupName,x=stand.x,y=stand.z,task=awacs and "AWACS" or profile and profile.sead and "SEAD" or profile and (profile.role=="bomber" and "Pinpoint Strike" or profile.role=="strike" and "CAS" or "CAP") or "Nothing",lateActivation=false,uncontrolled=false,route={points=route},
        units={{name=name,type=r.model,skill="Excellent",parking=stand.id,x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=departure.speed,heading=stand.heading,
        callsign=100+enemyAir.serial%900,onboard_num=string.format("%03d",enemyAir.serial%999+1),
        payload={pylons=pylons,fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=grant and 100 or 0}}}}
    local record={name=name,group=groupName,departure=mode,departurePoint=stand,waypointPlan=plan,
        missionTasks={start=takeoffTask,work=patrolTask,finish=landingTask},
        loadout=grant and grant.profile or nil,dutyTracked=not strikeTarget,dutyTarget=target,awacs=awacs,recon=awacs or reconTarget~=nil,reconSite=reconTarget and reconTarget.id,reconReview=reconTarget and reconTarget.review,
        qrf=qrf and qrf.site,qrfAt=qrf and qrf.at,capSite=not (awacs or reconTarget or qrf or strikeTarget) and (guard and guard.id or r.base) or nil,
        seadId=strikeTarget and strikeTarget.seadId,seadContacts=strikeTarget and strikeTarget.seadContacts,
        strikeSite=strikeTarget and strikeTarget.site.id,strikeAt=strikeTarget and strikeTarget.seconds,
        operationId=strikeTarget and strikeTarget.operationId,cleanRecon=(awacs or reconTarget~=nil) and grant==nil,
        expectedMissiles=profile and profile.category=="missile" and profile.count or nil,
        expectedBombs=profile and profile.category=="bomb" and profile.count or nil}
    if peer then
        -- Pair only compatible paid aircraft with two separate verified stands.
        -- Never create a second aircraft on a runway fallback.
        if mode~="parking" or role~="cap" or peer.model~=r.model or peer.base~=r.base
            or not peerGrant or peerGrant.nonce~=enemyAir.requests[peer.id] then return false end
        local profile2=enemyAir.profiles[peerGrant.profile]
        if not profile2 or profile2.model~=peer.model or profile2.role~="fighter" then return false end
        local second=Parking.choose(rows(b),{{x=stand.x,z=stand.z,rad=info.rad}},info.mode,info.rad,clear,{[stand.id]=true})
        if not second then return false end
        local secondName=name.."-WING-"..peer.id
        local secondPylons={}
        for index,clsid in pairs(profile2.payload) do secondPylons[index]={CLSID=clsid} end
        data.units[2]={name=secondName,type=peer.model,skill="Excellent",parking=second.id,x=second.x,y=second.z,
            alt=second.y,alt_type="BARO",speed=0,heading=second.heading or stand.heading,callsign=data.units[1].callsign,
            onboard_num=string.format("%03d",(enemyAir.serial+1)%999+1),
            payload={pylons=secondPylons,fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=100}}
        local secondRecord={}
        for k,v in pairs(record) do secondRecord[k]=v end
        secondRecord.name=secondName;secondRecord.departurePoint=second;secondRecord.loadout=peerGrant.profile
        secondRecord.expectedMissiles=profile2.category=="missile" and profile2.count or nil
        secondRecord.expectedBombs=profile2.category=="bomb" and profile2.count or nil
        return enemyAir.beginSpawn(r,record,data,Group.Category.AIRPLANE,now,peer,secondRecord)
    end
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
        if site and site.owner=="red" and row.air>0 and row.seconds>(enemyAir.vacatedAir[id] or -1)
            and at>=row.seconds and at-row.seconds<300 then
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
        if at>=request.at and at-request.at<300 and request.at>(enemyAir.vacatedAir[request.site] or -1) then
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
    local plan=enemyAir.currentPlan(now)
    if plan then
        -- Stable ordering keeps regional rotation within each priority.
        local ordered={}
        for _,request in ipairs(result) do
            local id=request.site
            local priority=1
            if id==plan.site and plan.mode=="defend" then priority=0
            elseif id==plan.probe and not request.sustained and not request.alert then priority=2 end
            ordered[#ordered+1]={value=request,priority=priority,index=#ordered+1}
        end
        table.sort(ordered,function(a,b)
            if a.priority~=b.priority then return a.priority<b.priority end
            return a.index<b.index
        end)
        for i,row in ipairs(ordered) do result[i]=row.value end
    end
    return result
end
-- Regional coverage is derived from active and reserved assignments.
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
-- A single native controller can own two aircraft. Remember the alert
-- across nearby markers so a quick recovery cannot retrigger the same wave.
function enemyAir.recordQrf(site,at,now)
    local origin=territoryCapture.byId[site]
    for id,s in pairs(territoryCapture.byId) do
        if distance(s,origin)<80000^2 then
            enemyAir.qrfServed[id]=math.max(enemyAir.qrfServed[id] or -1,at)
            enemyAir.qrfCooldown[id]=now+600
        end
    end
end
-- Share the response across nearby map markers, including across grid edges.
-- Count paid requests, registering aircraft and returning groups exactly once.
enemyAir.qrfLimit=4
enemyAir.qrfLosses={}
function enemyAir.unsafeResponse(id,now)
    local plan=enemyAir.currentPlan(now)
    local site=territoryCapture.byId[id]
    local report=enemyAir.intel[id]
    local at=campaignOffset+math.floor(now-started)
    if not site or site.owner~="red" or enemyAir.hasDefence(id,at)
        or report and (report.airDefence or 0)>0 and at-report.seconds<900
        or enemyAir.samHoldActive(id,now) or plan and (plan.avoid==id or plan.mode=="recover" and plan.site==id) then return true end
    for _,zone in pairs(enemyAir.gameZones) do
        if now-zone.at<300 and distance(site,zone)<(zone.radius+30000)^2 then return true end
    end
    for key,expiry in pairs(enemyAir.qrfLosses) do
        local other=territoryCapture.byId[key]
        if expiry>now and other and distance(site,other)<60000^2 then return true end
    end
    return false
end
function enemyAir.pickQrf(now,skip,wanted)
    local at=campaignOffset+math.floor(now-started)
    local occupied,total={},0
    local function reserve(id)
        if not id then return end
        total=total+1
        occupied[id]=(occupied[id] or 0)+1
    end
    for _,r in pairs(enemyAir.flights) do reserve(r.qrf) end
    for _,r in pairs(enemyAir.pendingSpawn) do reserve(r.qrf) end
    for id,job in pairs(enemyAir.assignments) do
        if id~=skip and enemyAir.requests[id] and not enemyAir.pendingSpawn[id] and job.kind=="qrf" then reserve(job.site) end
    end
    if total>=enemyAir.qrfLimit then return end
    for _,request in ipairs(enemyAir.qrfCandidates(now)) do
        local id=request.site
        local site=territoryCapture.byId[id]
        if (not wanted or id==wanted) and at>=request.at and at-request.at<300 and not enemyAir.unsafeResponse(id,now) then
            local covered=false
            for key in pairs(occupied) do
                local other=territoryCapture.byId[key]
                if other and (enemyAir.regionKey(key)==enemyAir.regionKey(id) or distance(site,other)<80000^2) then covered=true;break end
            end
            if not covered and (enemyAir.qrfServed[id] or -1)<request.at and now>=(enemyAir.qrfCooldown[id] or 0) then
                request.room=math.min(enemyAir.qrfLimit-total,2)
                return request
            end
        end
    end
end
-- Reuse a spare airborne game patrol rather than launching another aircraft.
-- One CAP remains on its original assignment; only a verified controller is retasked.
function enemyAir.retaskQrf(now)
    if now<(enemyAir.nextRetask or 0) then return false end
    local request=enemyAir.pickQrf(now)
    if not request then return false end
    enemyAir.nextRetask=now+30
    local site=territoryCapture.byId[request.site]
    local count,best,bestDistance,bestMembers=0,nil,nil,nil
    local seen={}
    -- pickQrf counted all active and reserved slots, including other sites.
    local room=request.room
    for id,r in pairs(enemyAir.flights) do
        local key=r.formation or r
        if enemyAir.states[id]=="p" and not r.escort and not r.escortFinished and not seen[key] then
            seen[key]=true
            local members,usable={},true
            for _,f in pairs(r.formation and r.formation.members or {[r.name]=r}) do
                if not f.dead then
                    local u=enemyAir.flights[f.id]==f and enemyAir.unit(f)
                    local active=u and u:inAir() and not f.retiring and not f.returning and not f.samDirty and not f.samDiverted
                        and enemyAir.states[f.id]=="p" and enemyAir.home(f)~=nil
                    local fuel=active and u:getFuel()
                    local armed=false
                    if active and finite(fuel) and fuel>0.35 then
                        for _,entry in pairs(u:getAmmo() or {}) do
                            if entry.desc and entry.desc.category==Weapon.Category.MISSILE and (entry.count or 0)>0 then armed=true end
                        end
                    end
                    if not active or not armed then usable=false end
                    if active then members[#members+1]=f end
                end
            end
            if #members>0 then count=count+1 end
            if usable and #members>0 and #members<=room and not (r.formation and r.formation.remaining>0) then
                table.sort(members,function(a,b)return tonumber(a.id)<tonumber(b.id)end)
                local lead=members[1];local p=enemyAir.unit(lead):getPoint()
                local d=p and distance(p,site)
                if d and d<=200000^2 and (not bestDistance or d<bestDistance or d==bestDistance and tonumber(lead.id)<tonumber(best.id)) then
                    best,bestDistance,bestMembers=lead,d,members
                end
            end
        end
    end
    if count<1 or not best then
        enemyAir.objectiveNote("reuse",{{kind="qrf",site=request.site,score=0,status="no-ready-aircraft",reason="no-reusable-flight"}})
        return false
    end
    if count==1 then
        enemyAir.objectiveNote("reuse",{{kind="qrf",site=request.site,score=0,status="deferred",reason="retain-baseline-patrol"}})
        return false
    end
    local u=enemyAir.unit(best)
    local home=enemyAir.home(best)
    local g=u and u:getGroup()
    local controller=g and g:getController()
    if not controller or not home then return false end
    local p,h=u:getPoint(),home:getPoint()
    local plan=enemyAir.planWaypoints(spec(best.model),"qrf",enemyAir.routeUrgency(request,now),p,site,h,false,{now=now})
    if not plan then return false end
    local start,patrol,finish=enemyAir.patrolTasks(true,site.x,site.z,plan.altitude,plan.station)
    local departure=enemyAir.routePoint(p,p.y,plan.speed,start)
    local route=enemyAir.sortieRoute(departure,site,h,home:getID(),plan,start,patrol,finish)
    if controller:setTask({id="Mission",params={route={points=route}}})==false then return false end
    for _,member in ipairs(bestMembers) do
        member.qrf=request.site;member.qrfAt=request.at;member.capSite=nil;member.waypointPlan=plan;member.gameRoute=route;member.gameRouteIndex=nil
        member.gameZoneRevision=nil;member.gameZonePermissions=nil;member.samDiverted=nil
        member.dutyTracked=true;member.dutyTarget={x=site.x,z=site.z};member.dutyVerified=nil
        member.missionTasks={start=start,work=patrol,finish=finish}
        enemyAir.logWaypointPlan(member.id,plan)
        enemyAir.recordQrf(request.site,request.at,now)
        enemyAir.change(member.id,"q")
    end
    enemyAir.objectiveNote("reuse",{{kind="qrf",site=request.site,score=80,status="selected",reason="reuse-native-flight"}})
    log("Red airborne patrol reassigned "..best.id.." site "..request.site.." members "..#bestMembers)
    return true
end
-- DCS mission points use y for east. Live Vec3s use z for east.
function enemyAir.reportPath(r,at)
    local owner=r.escort and r.escort.lead or r
    local route=owner.gameRoute
    if not route or #route<2 or #route>128 then return end
    local u=enemyAir.unit(r)
    if not u then return end
    local p=u:getPoint()
    local function node(x,z,h,s)
        return string.format("%d:%d:%d:%d",math.floor(x),math.floor(z),math.floor(h or 0),math.floor(s or 0))
    end
    local points={node(p.x,p.z,p.y,0)}
    for _,v in ipairs(route) do points[#points+1]=node(v.x,v.y,v.alt,v.speed) end
    local work=owner.waypointPlan and owner.waypointPlan.workIndex or 0
    log("red path "..debugSession.." "..at.." "..r.id.." "..work.." "..table.concat(points,","))
end
-- Report native presence separately from the durable operations ledger.
function enemyAir.reportPresence(now)
    if now<(enemyAir.nextPresence or 0) then return end
    enemyAir.nextPresence=now+10
    local pending,verified,airborne,missing=0,0,0,0
    local at=campaignOffset+math.floor(now-started)
    local function job(r)
        if r.delivery then return "delivery",r.delivery end
        if r.awacs then return "awacs",r.base end
        if r.reconSite then return "recon",r.reconSite end
        if r.wasEscort then return "escort",r.escortSite end
        if r.seadId then return "sead",r.strikeSite end
        if r.strikeSite then return "strike",r.strikeSite end
        if r.qrf then return "qrf",r.qrf end
        return "cap",r.capSite or r.base or 0
    end
    local function report(id,phase,age,fuel,kind,site,plan,reason,record)
        if record and record.escort then plan=record.escort.lead.waypointPlan end
        local geometry=plan and plan.pointCount and (" route="..math.floor(plan.length)..","..plan.pointCount..","..(plan.detour and "detour" or "direct")) or ""
        local suffix=plan and (" "..plan.role.." "..plan.urgency.." "..math.floor(plan.altitude).." "..math.floor(plan.speed).." "..math.floor(plan.station)) or ""
        log("red live flight "..debugSession.." "..id.." "..phase.." "..at.." "..age.." "..fuel.." "..kind.." "..site..suffix..(reason and " "..reason or "")..(record and " group="..record.group.." loadout="..(record.loadout or "clean") or "")..geometry)
    end
    for id,r in pairs(enemyAir.pendingSpawn) do
        pending=pending+1
        local kind,site=job(r);report(id,"registering",0,-1,kind,site,r.waypointPlan,nil,r)
    end
    for id,assignment in pairs(enemyAir.assignments) do
        if enemyAir.requests[id] and not enemyAir.pendingSpawn[id] then report(id,"planned",0,-1,assignment.kind,assignment.site) end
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
            if phase~="landed" and phase~="retiring" then pcall(enemyAir.reportPath,r,at) end
            local kind,site=job(r);report(r.id,phase,age,fuel,kind,site,r.waypointPlan,r.returnReason or (not r.returning and r.samDirty and "sam-detected" or nil),r)
        else missing=missing+1 end
    end
    for id,alert in pairs(enemyAir.localAlerts or {}) do
        if at>=alert.at and at-alert.at<900 and territoryCapture.byId[id] and territoryCapture.byId[id].owner=="red" then
            log("red sector alert "..debugSession.." "..id.." "..alert.at.." "..alert.reason)
        end
    end
    enemyAir.reportCounterPlans(now,at)
    enemyAir.reportObjectives(at)
    local o=enemyAir.opening
    log("red presence "..debugSession.." "..(campaignOffset+math.floor(now-started)).." "..pending.." "..verified.." "..airborne.." "..missing..
        (campaignOffset==0 and (" "..table.concat({o.cruise,o.ballistic,o.cruiseCount or 0,o.ballisticCount or 0,o.cruiseAt or 0,o.ballisticAt or 0}," ")) or ""))
end
function enemyAir.strikeTarget(now,skip,wanted)
    local at=campaignOffset+math.floor(now-started)
    local assigned={}
    for _,flight in pairs(enemyAir.flights) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    for _,flight in pairs(enemyAir.pendingSpawn) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    for id,job in pairs(enemyAir.assignments) do
        if id~=skip and enemyAir.requests[id] and not enemyAir.pendingSpawn[id] and (job.kind=="strike" or job.kind=="sead") then assigned[job.site]=true end
    end
    local best
    local plan=enemyAir.currentPlan(now)
    local operations={}
    for _,op in ipairs(enemyAir.counterObjectives()) do
        operations[op.request.site]=op
    end
    for id,row in pairs(enemyAir.intel) do
        local site=territoryCapture.byId[id]
        local op=operations[id]
        local support=op and enemyAir.counterStage(op.id,op.request,now,skip)=="needs-support"
        if (not wanted or id==wanted) and (not op or support) and site and (site.owner=="blue" or support) and not assigned[id] and row.groundGroup and (not row.groupAt or now-row.groupAt<=120) and at>=row.seconds and at-row.seconds<900
            and not (enemyAir.samHoldActive and enemyAir.samHoldActive(id,now))
            and (enemyAir.strikeServed[id] or -1)<row.seconds and now>=(enemyAir.strikeCooldown[id] or 0)
            and (row.airDefence or 0)==0 and not enemyAir.hasDefence(id,at) and (row.air or 0)<3 then
            local ok,valid=pcall(function()
                local g=Group.getByName(row.groundGroup)
                return g and g:isExist() and g:getID()==row.groundGroupId and g:getCoalition()==coalition.side.BLUE
            end)
            local score=math.min(8,row.ground or 0)*5+(900-(at-row.seconds))/90
                - (row.airDefence or 0)*12-(row.air or 0)*6
            local picture=enemyAir.picture(now).site(id)
            score=score+math.floor(picture.confidence/10)+(picture.predicted and 6 or 0)-(picture.avoid and 12 or 0)
            local joint=support
            if plan and plan.site==id then score=score+20 end
            if joint then score=score+100 end
            if ok and valid and (not best or score>best.score or (score==best.score and id<best.site.id)) then
                best={site=site,groupId=row.groundGroupId,seconds=row.seconds,score=score,operationId=joint and op.id or nil}
            end
        end
    end
    return best
end
function enemyAir.modelRole(model)
    if model=="A-50" then return "awacs" end
    for _,p in pairs(enemyAir.profiles) do if p.model==model then return p.role end end
end
-- Session-local job reservations. The paid loadout handshake remains
-- unchanged; jobs are chosen before sending the request, not at its reply.
function enemyAir.serviceHold(r)
    return Fleet and Fleet.services and (Fleet.services.closed(r.base,"w") or Fleet.services.resting(enemyAir.modelRole(r.model)))
end
function enemyAir.readyAircraft(r,now)
    return r and not enemyAir.serviceHold(r) and (r.status=="a" or r.status=="f" or r.status=="p" or r.status=="r" or r.status=="q")
        and (not enemyAir.relocated[r.id] or enemyAir.relocated[r.id]==r.base)
        and not enemyAir.states[r.id] and not enemyAir.pendingSpawn[r.id]
        and not (enemyAir.flights or {})[r.id] and not (enemyAir.quarantine or {})[r.id]
        and now>=(enemyAir.cooldown[r.id] or 0) and now>=(enemyAir.modelRetry[r.model] or 0)
        and enemyAir.home(r)~=nil
end
function enemyAir.coverage(skip,nativeOnly)
    local caps,strikes,bases=0,0,{}
    local seen={}
    local function flight(r)
        if r.returning or r.retiring or r.onGroundAfterFlight then return end
        if r.strikeSite then strikes=strikes+1
        elseif not r.qrf and not r.recon and not r.delivery and not r.escort and not r.escortFinished then
            local key=r.formation or r
            if not seen[key] then caps=caps+1;seen[key]=true end
            bases[r.capSite or r.base]=true
            bases[r.base]=true
        end
    end
    for _,r in pairs(enemyAir.flights) do flight(r) end
    for _,r in pairs(enemyAir.pendingSpawn) do flight(r) end
    for id,job in pairs(enemyAir.assignments) do
        if not nativeOnly and id~=skip and enemyAir.requests[id] and not enemyAir.pendingSpawn[id] then
            if job.kind=="cap" then
                local key=job.package or job
                if not seen[key] then caps=caps+1;seen[key]=true end
                bases[job.site]=true
            elseif job.kind=="strike" or job.kind=="sead" then strikes=strikes+1 end
        end
    end
    return caps,strikes,bases
end
function enemyAir.pickAircraft(role,now,site,capBases,response,location,assignment,usable)
    local best,bestRank,bestAge,bestPreference
    local advanced={["MiG-29A"]=true,["MiG-29S"]=true,["Su-27"]=true,["J-11A"]=true}
    local wantAdvanced=(((tonumber(site) or 0)+(enemyAir.requestSerial or 0)*37)%100)<(enemyAir.advancedPercent or 0)
    local dest=location or (site and territoryCapture.byId[site])
    local capRegions={}
    for base in pairs(capBases or {}) do
        local cell=enemyAir.regionKey(base)
        if cell then capRegions[cell]=true end
    end
    for id,r in pairs(enemyAir.manifest) do
        local kind=enemyAir.drones[r.model] and "recon" or enemyAir.modelRole(r.model)
        if (kind==role or (role=="sead" and r.model=="Su-25T") or role=="ground" and (kind=="strike" or kind=="bomber"))
            and not enemyAir.requests[id] and enemyAir.readyAircraft(r,now)
            and not (capBases and capBases[r.base]) and (not usable or usable(r))
            and not (capBases and role=="fighter" and enemyAir.unsafeResponse(r.base,now))
            and not (response and distance(territoryCapture.byId[r.base],dest)>200000^2) then
            local base=territoryCapture.byId[r.base]
            local rank=dest and base and enemyAir.travelCost(base,dest,now,assignment) or 0
            if not dest and capBases then
                local cell=enemyAir.regionKey(r.base)
                rank=capBases[r.base] and 2 or cell and capRegions[cell] and 1 or 0
                local plan=enemyAir.currentPlan(now)
                if plan and cell then
                    local focus=plan.mode=="defend" and plan.site or plan.prediction
                    if focus>0 and cell==enemyAir.regionKey(focus) then rank=rank-0.75 end
                end
            end
            local age=enemyAir.lastSortie[id] or -1
            local preference=role=="fighter" and ((advanced[r.model]==true)==(wantAdvanced==true)) and 0 or role=="fighter" and 1 or 0
            if response then preference=0 end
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
function enemyAir.releaseRequest(id,now)
    local job=enemyAir.assignments[id]
    if job and job.opening then enemyAir.opening.cruise="unavailable";enemyAir.opening.id=nil end
    if job and job.peer then
        local other=enemyAir.assignments[job.peer]
        if other then other.peer=nil;other.package=nil;other.lead=nil end
    end
    enemyAir.requests[id]=nil;enemyAir.assignments[id]=nil;enemyAir.requestStarted[id]=nil
    enemyAir.grants[id]=nil;checkpointRequested=true
    enemyAir.cooldown[id]=math.max(enemyAir.cooldown[id] or 0,now+120)
    log("red sortie request released "..id)
end
function enemyAir.reserveJob(row,job,now)
    local function request(r,assignment)
        enemyAir.requestSerial=enemyAir.requestSerial+1
        enemyAir.requests[r.id]=tostring(enemyAir.requestSerial)
        enemyAir.requestStarted[r.id]=now;enemyAir.assignments[r.id]=assignment
        checkpointRequested=true
    end
    request(row,job)
    if job.kind~="cap" then return end
    local peer
    for id,other in pairs(enemyAir.manifest) do
        if id~=row.id and other.model==row.model and other.base==row.base and not enemyAir.requests[id]
            and enemyAir.readyAircraft(other,now) then
            if not peer or (enemyAir.lastSortie[id] or -1)<(enemyAir.lastSortie[peer.id] or -1)
                or (enemyAir.lastSortie[id] or -1)==(enemyAir.lastSortie[peer.id] or -1) and tonumber(id)<tonumber(peer.id) then peer=other end
        end
    end
    if peer then
        job.peer=peer.id;job.lead=true;job.package="patrol-"..enemyAir.requests[row.id]
        request(peer,{kind="cap",site=job.site,peer=row.id,lead=false,package=job.package})
    end
end
function enemyAir.detachPair(job)
    if not job.peer then return end
    local other=enemyAir.assignments[job.peer]
    if other then other.peer=nil;other.package=nil;other.lead=nil end
    job.peer=nil;job.package=nil;job.lead=nil
end
function enemyAir.reconstructJob(row,now)
    local role=enemyAir.modelRole(row.model)
    if role=="fighter" then
        local caps,_,bases=enemyAir.coverage(row.id)
        local qrf=caps>0 and enemyAir.pickQrf(now,row.id)
        if qrf and distance(territoryCapture.byId[row.base],territoryCapture.byId[qrf.site])<=200000^2 then return {kind="qrf",site=qrf.site} end
        if caps<2 and not bases[row.base] then return {kind="cap",site=row.base} end
    elseif role=="strike" or role=="bomber" then
        local target=enemyAir.strikeTarget(now,row.id)
        if target then return {kind="strike",site=target.site.id,operationId=target.operationId} end
    end
end
function enemyAir.reuseSurvey(now)
    local candidate
    for _,r in pairs(enemyAir.flights) do
        if r.recon and not r.awacs and not r.returning and not r.retiring and not r.samDirty
            and not r.surveyReused and r.dutyVerifiedAt and now-r.dutyVerifiedAt>=180 then
            local u=enemyAir.unit(r)
            local fuel=u and u:getFuel()
            if u and u:inAir() and finite(fuel) and fuel>0.35 and (not candidate or tonumber(r.id)<tonumber(candidate.id)) then candidate=r end
        end
    end
    if not candidate then return false end
    local objectives=enemyAir.reconObjectives(now)
    local u=enemyAir.unit(candidate)
    local home=enemyAir.home(candidate)
    local controller=u and u:getGroup():getController()
    if not controller or not home then return false end
    for _,o in ipairs(objectives) do
        if not o.status and (o.score>=85 or now-candidate.dutyVerifiedAt>=600) then
            local p=u:getPoint()
            local h=home:getPoint()
            local info=spec(candidate.model)
            local plan=enemyAir.planWaypoints(info,"recon",enemyAir.operationUrgency(o.site,now),p,o.target,h,false,
                {now=now,assignment={reconReview=o.target.review,dutyTarget=o.target}})
            if plan then
                local hold={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
                local start={id="ComboTask",params={tasks={hold}}}
                local work={id="ComboTask",params={tasks={hold,{number=2,enabled=true,auto=false,id="ControlledTask",params={
                    task={id="Orbit",params={pattern="Circle",point={x=o.target.x,y=o.target.z},altitude=plan.altitude,speed=plan.station}},
                    stopCondition={duration=600}}}}}}
                local route=enemyAir.sortieRoute(enemyAir.routePoint(p,p.y,plan.speed,start),o.target,h,home:getID(),plan,start,work,start)
                if controller:setTask({id="Mission",params={route={points=route}}})~=false then
                    candidate.reconSite=o.site;candidate.reconReview=o.target.review;candidate.dutyTarget=o.target
                    candidate.surveyReused=true;candidate.dutyVerifiedAt=nil
                    candidate.waypointPlan=plan;candidate.gameRoute=route;candidate.gameRouteIndex=nil
                    candidate.gameZoneRevision=nil;candidate.gameZonePermissions=nil;candidate.samDiverted=nil
                    candidate.missionTasks={start=start,work=work,finish=start}
                    enemyAir.objectiveNote("reuse",{{kind="recon",site=o.site,score=o.score,status="selected",reason="reuse-completed-survey"}})
                    return true
                end
            end
        end
    end
    return false
end
function enemyAir.tryRecon(now)
    -- Fill unassigned native AWACS service before ordinary survey work.
    local bases={}
    for _,records in ipairs({enemyAir.flights,enemyAir.pendingSpawn}) do
        for _,r in pairs(records) do
            if r.awacs and not r.returning and not r.retiring and not r.onGroundAfterFlight then bases[r.base]=true end
        end
    end
    local r=enemyAir.pickAircraft("awacs",now,nil,bases)
    if r and enemyAir.launch(r,now) then return true end
    if enemyAir.reuseSurvey(now) then return true end
    return enemyAir.chooseReconObjective(now)
end
-- Opening scenario assets. Only the published starting HQ is known in
-- advance. Never enumerate Blue units or replay the opener on a timed save.
enemyAir.opening={cruise="waiting",ballistic="waiting"}
function enemyAir.openingHQ()
    if campaignOffset~=0 then return end
    for _,s in pairs(territoryCapture.byId) do
        if s.openingOwner=="blue" and s.owner=="blue" and s.kind=="airbase" then return s end
    end
end
-- Poll only while registration or funding is pending. Share time with site
-- streaming even when no usable bomber stand is available.
function enemyAir.dispatchTurn(now)
    local o=enemyAir.opening
    if not enemyAir.synced or not enemyAir.startupPublished or now<(o.turn or 0) then return false end
    -- Share the scheduler after the opening too. Waiting beyond the native
    -- registration deadline could otherwise quarantine a valid flight.
    for _,r in pairs(enemyAir.pendingSpawn) do
        if now>=r.checkAt then o.turn=now+4;return true end
    end
    if campaignOffset~=0 then return false end
    local pending=o.ballistic=="waiting" or o.ballistic=="registering" or
        o.cruise=="waiting" or o.id and enemyAir.requests[o.id] and not enemyAir.pendingSpawn[o.id] and enemyAir.grants[o.id]
    if not pending then return false end
    o.turn=now+4
    return true
end
function enemyAir.openingBomber(hq,now)
    local o=enemyAir.opening
    if o.cruise~="waiting" or now<(o.check or 0) then return end
    o.check=now+10
    local function usable(r)
        local b=enemyAir.home(r)
        local info=spec(r.model)
        if not info or not b then return false end
        local ok,stand=pcall(enemyAir.departure,b,info,r.id,0,hq.x,hq.z,nil)
        return ok and stand~=nil
    end
    local row=enemyAir.pickAircraft("bomber",now,hq.id,nil,nil,nil,nil,usable)
    if row then
        enemyAir.reserveJob(row,{kind="strike",site=hq.id,opening=true},now)
        o.cruise="requested";o.id=row.id;o.requested=now
        log("Red opening bomber loadout requested "..row.id.." base "..row.base)
    elseif now-o.since>=300 then
        o.cruise="unavailable"
        log("Red opening bomber unavailable: no ready aircraft with a clear departure")
    end
end
function enemyAir.openingLauncher(hq,now)
    local o=enemyAir.opening
    if o.ballistic=="waiting" then
        local sites={}
        for _,s in pairs(territoryCapture.byId) do
            if s.owner=="red" and s.kind=="outpost" and distance(s,hq)>80000^2 and distance(s,hq)<220000^2 then
                sites[#sites+1]=s
            end
        end
        table.sort(sites,function(a,b)
            local da,db=distance(a,hq),distance(b,hq)
            return da<db or da==db and a.id<b.id
        end)
        for _,s in ipairs(sites) do
            local p=garrison.position({site=s},99,{},{},{})
            if p then
                o.name="STASI-OPEN-"..debugSession:sub(1,8)
                local ok,group=Fleet.ground.spawn(country.id.CJTF_RED,o.name,{{name=o.name.."-1",type="Scud_B",
                    x=p.x,y=p.z,heading=0,skill="Excellent",playerCanDrive=false}},p)
                -- An uncertain native result must never create a duplicate.
                o.ballistic="registering";o.spawn=now;o.site=s
                if not ok or not group then log("Red opening launcher registration uncertain "..tostring(group)) end
                return true
            end
        end
        o.ballistic="unavailable"
        log("Red opening launcher unavailable: no valid placement")
    elseif o.ballistic=="registering" and now>o.spawn then
        local name=o.name.."-1"
        local g,why=Fleet.ground.verify(o.name,{[name]="Scud_B"},coalition.side.RED)
        if o.site.owner~="red" or why=="identity mismatch" then
            o.ballistic="unavailable";log("Red opening launcher ownership or identity changed")
            return false
        end
        local c=g and g:getController()
        if c and now>=(o.retry or 0) then
            local unit=g:getUnits()[1]
            o.launcherId=unit:getID()
            local task={id="FireAtPoint",params={point={x=hq.x,y=hq.z},radius=0,expendQty=1,expendQtyEnabled=true}}
            o.attempts=(o.attempts or 0)+1
            o.taskAt=now;o.ballistic="tasked"
            local ok,result=pcall(c.pushTask,c,task)
            if not ok then
                -- The controller might already have consumed the order.
                o.ballistic="unconfirmed"
                log("Red opening controller error "..tostring(result))
            elseif result==false and o.ballistic~="fired" then
                o.ballistic=o.attempts<3 and "registering" or "rejected"
                o.retry=now+5
            end
            log("Red opening ballistic "..o.ballistic.." site "..o.site.id)
            return true
        elseif now-o.spawn>=60 then
            o.ballistic="unavailable";log("Red opening registration timed out: "..tostring(why or "controller missing"))
        end
    end
    return false
end
function enemyAir.openingOrders(now)
    local o=enemyAir.opening
    if campaignOffset~=0 or not Fleet.ground then return false end
    o.since=o.since or now
    local hq=enemyAir.openingHQ()
    if not hq then
        o.cruise="unavailable";o.ballistic="unavailable";log("Red opening HQ unavailable")
        return false
    end
    local ok,err=pcall(enemyAir.openingBomber,hq,now)
    if not ok then o.cruise="unavailable";warn("Opening bomber: "..tostring(err)) end
    local safe,changed=pcall(enemyAir.openingLauncher,hq,now)
    if not safe then o.ballistic="unavailable";warn("Opening launcher: "..tostring(changed));return true end
    return changed
end
-- Absence of a shot event is not proof of failure. Keep listening for late
-- events without reissuing an accepted native task or paying a second time.
function enemyAir.openingProgress(now)
    local o=enemyAir.opening
    if campaignOffset~=0 then return end
    if o.ballistic=="tasked" and now-o.taskAt>=600 then
        o.ballistic="unconfirmed";log("Red opening ballistic: no shot event after 600s")
    end
    if not o.id or o.cruise=="fired" or o.cruise=="unconfirmed" then return end
    local r=enemyAir.flights[o.id]
    if r then
        if r.returning or now-r.started>=1200 then
            o.cruise="unconfirmed";log("Red opening bomber: no shot event before return or timeout")
        else o.cruise=r.airborne and "airborne" or "departing" end
    elseif enemyAir.pendingSpawn[o.id] then o.cruise="registering"
    elseif enemyAir.requests[o.id] then
        local grant=enemyAir.grants[o.id]
        if grant and grant.nonce==enemyAir.requests[o.id] then o.cruise="funded"
        else
            o.cruise="requested"
            if now>=(o.refresh or o.requested+30) then o.refresh=now+30;checkpointRequested=true end
        end
    end
end
function enemyAir.openingShot(name,id,now)
    local o=enemyAir.opening
    local kind
    local r=o.id and enemyAir.flights[o.id]
    if o.launcherId and o.launcherId==id and name==o.name.."-1" then kind="ballistic"
    elseif r and r.unitId==id and r.name==name then kind="cruise" end
    if not kind then return end
    local count=kind.."Count"
    o[count]=(o[count] or 0)+1
    o[kind]="fired"
    o[kind.."At"]=o[kind.."At"] or math.max(0,math.floor(now-started))
    enemyAir.nextPresence=0
    log("Red opening "..kind.." shot confirmed by DCS count="..o[count])
end
function enemyAir.poll(players,now,mutate)
    if not enemyAir.synced then return false end
    enemyAir.openingProgress(now)
    local reported,problem=pcall(enemyAir.reportPresence,now)
    if not reported then warn("Red presence report: "..tostring(problem)) end
    local ok,busy=pcall(function()
        local o=enemyAir.opening
        if mutate and enemyAir.startupPublished and not o.complete then
            local changed=enemyAir.openingOrders(now)
            o.complete=campaignOffset~=0 or (o.cruise~="waiting" and o.ballistic~="waiting" and o.ballistic~="registering")
            if changed then return true end
        end
        if enemyAir.observeSpawn(now,mutate) then return true end
        enemyAir.reconScan(now)
        if enemyAir.observe(now,mutate) then return true end
        if not mutate or not enemyAir.startupPublished then return false end
        if enemyAir.retireEscort(now) then return true end
        if enemyAir.retaskQrf(now) then return true end
        if enemyAir.assignEscort(now) then return true end
        if now<enemyAir.next then return false end
        enemyAir.next=now+5
        local ids={}
        for id in pairs(enemyAir.requests) do
            if not enemyAir.pendingSpawn[id] then ids[#ids+1]=id end
        end
        table.sort(ids,function(a,b)return tonumber(a)<tonumber(b)end)
        for _,id in ipairs(ids) do
            local row=enemyAir.manifest[id]
            enemyAir.requestStarted[id]=enemyAir.requestStarted[id] or now
            local age=now-enemyAir.requestStarted[id]
            local limit=enemyAir.grants[id] and 900 or 180
            if not enemyAir.readyAircraft(row,now) or age>=limit then
                enemyAir.releaseRequest(id,now)
            else
                local job=enemyAir.assignments[id] or enemyAir.reconstructJob(row,now)
                if job then enemyAir.assignments[id]=job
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
                if job and job.kind=="qrf" and row and enemyAir.requests[id] and not enemyAir.unsafeResponse(row.base,now) then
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
                    if job and job.kind=="cap" and not job.peer and enemyAir.requests[id] and base and distance(base,site)<=200000^2 then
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
        -- Use reservations in a stable order. Unavailable objectives release
        -- their slot, allowing other aircraft to take a different job.
        -- Resolve stale jobs before calculating queue scores. Doing this
        -- during iteration left the former job's priority in the queue.
        local resolved={}
        for _,id in ipairs(ids) do
            local job=enemyAir.assignments[id]
            local row=enemyAir.manifest[id]
            if job and enemyAir.requests[id] then
                local qrf,target
                if job.kind=="cap" and enemyAir.unsafeResponse(row.base,now) then
                    enemyAir.releaseRequest(id,now);job=nil
                elseif job.kind=="qrf" then
                    qrf=enemyAir.pickQrf(now,id,job.site)
                    if not qrf then
                        enemyAir.releaseRequest(id,now);job=nil
                    end
                elseif job.kind=="sead" then
                    target=enemyAir.seadTarget(now,id,job.site,job.radar)
                    if not target then enemyAir.releaseRequest(id,now);job=nil end
                elseif job.kind=="strike" then
                    if job.opening then
                        local hq=enemyAir.openingHQ()
                        if hq and hq.id==job.site then target={site=hq,seconds=0,opening=true} end
                    else target=enemyAir.strikeTarget(now,id,job.site) end
                    if not target then enemyAir.releaseRequest(id,now);job=nil end
                end
                if job then resolved[id]={qrf=qrf,target=target} end
            end
        end
        local queue,baseline=enemyAir.paidQueue(ids,now)
        enemyAir.objectiveNote("queue",queue)
        -- A successful paid launch gives the independent survey queue the
        -- next dispatch opportunity. The baseline patrol keeps first priority.
        local reconTried=false
        if enemyAir.preferRecon and not baseline and o.cruise~="funded" then
            reconTried=true;enemyAir.preferRecon=false
            if enemyAir.tryRecon(now) then return true end
        end
        do
            for _,entry in ipairs(queue) do
                local id=entry.id
                local job=enemyAir.assignments[id]
                local row=enemyAir.manifest[id]
                local grant=enemyAir.grants[id]
                local decision=resolved[id]
                if job and decision and enemyAir.requests[id] then
                    local qrf,target=decision.qrf,decision.target
                    if enemyAir.samHoldActive and enemyAir.samHoldActive(job.site,now) then
                        entry.status="sam-hold";job=nil
                    end
                    if job and grant and enemyAir.requests[id]==grant.nonce then
                        local waiting=false
                        if job.peer then
                            local peer=enemyAir.manifest[job.peer]
                            local peerJob=enemyAir.assignments[job.peer]
                            local peerGrant=enemyAir.grants[job.peer]
                            if not peer or not peerJob or not enemyAir.requests[job.peer] then
                                enemyAir.detachPair(job)
                            elseif peerGrant and peerGrant.nonce==enemyAir.requests[job.peer] then
                                if job.lead then
                                    if enemyAir.launch(row,now,grant,nil,qrf,target,peer,peerGrant) then
                                        enemyAir.preferRecon=true;entry.status="selected"
                                        enemyAir.objectiveNote("queue",queue);return true
                                    end
                                    -- Native parking cannot guarantee two stands. Preserve both paid
                                    -- requests and fall back to individual ground departures.
                                    enemyAir.detachPair(job)
                                else waiting=true end
                            elseif now-(enemyAir.requestStarted[id] or now)<60 then waiting=true
                            else enemyAir.detachPair(job) end
                        end
                        if waiting then entry.status="waiting-wingman"
                        elseif enemyAir.launch(row,now,grant,nil,qrf,target) then
                            enemyAir.preferRecon=true
                            entry.status="selected";enemyAir.objectiveNote("queue",queue);return true
                        end
                        if not waiting then entry.status="native-unavailable" end
                    end
                end
            end
        end
        enemyAir.objectiveNote("queue",queue)
        -- One checkpoint can fund several independent demands. Re-evaluate
        -- coverage after each reservation; never bulk spawn native groups.
        for pass=1,3 do
            local row,job=enemyAir.planRequest(now,pass>1)
            if not row or not job or enemyAir.requests[row.id] or enemyAir.pendingSpawn[row.id] or enemyAir.flights[row.id] then break end
            enemyAir.reserveJob(row,job,now)
        end
        if not reconTried then
            enemyAir.preferRecon=false
            if enemyAir.tryRecon(now) then return true end
        end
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
    if E.S_EVENT_SHOT and e.id==E.S_EVENT_SHOT and e.initiator and e.weapon then
        pcall(function()
            local o=enemyAir.opening
            local r=o.id and enemyAir.flights[o.id]
            local id=e.initiator:getID()
            if id~=o.launcherId and not (r and id==r.unitId) then return end
            if e.weapon:getDesc().category==Weapon.Category.MISSILE then
                enemyAir.openingShot(e.initiator:getName(),id,timer.getTime())
            end
        end)
        return
    end
    local death=e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_UNIT_LOST
    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH
    local landed=e.id==E.S_EVENT_LAND
    local birth=E.S_EVENT_BIRTH and e.id==E.S_EVENT_BIRTH
    local takeoff=(E.S_EVENT_TAKEOFF and e.id==E.S_EVENT_TAKEOFF) or (E.S_EVENT_RUNWAY_TAKEOFF and e.id==E.S_EVENT_RUNWAY_TAKEOFF)
    if not e.initiator or not (death or touch or landed or birth or takeoff) then return end
    local ok,name,id=pcall(function()return e.initiator:getName(),e.initiator:getID()end)
    if not ok then return end
    for _,r in pairs(enemyAir.pendingSpawn) do
        if r.name==name then
            local matched,identity=pcall(function()
                return e.initiator:getTypeName()==r.model and e.initiator:getCoalition()==coalition.side.RED
            end)
            if matched and identity then
                r.everPresent=true
                if death then r.dead=true end
                if takeoff then r.airborneSince=r.airborneSince or timer.getTime() end
            end
        end
    end
    if birth then return end
    for _,r in pairs(enemyAir.flights) do
        if r.name==name and r.unitId==id and not r.retiring then
            if death then r.dead=true
            elseif takeoff then
                r.airborne=true;r.airborneSince=r.airborneSince or timer.getTime()
                log("Red takeoff event "..r.id.." "..r.model)
            else
                local same,home=pcall(function()
                    local b=enemyAir.home(r)
                    return b and e.place and e.place:getID()==b:getID()
                end)
                if same and home then
                    r.airborne=true;r.touchAtHome=true
                    if landed then
                        r.landedAtHome=true
                        log("Red landing event "..r.id.." airborne interval "..math.floor(timer.getTime()-(r.airborneSince or timer.getTime())).."s")
                    end
                end
            end
        end
    end
end})

