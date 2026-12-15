-- Native DCS flights; prepaid and verified aircraft can conduct local CAP.
local enemyAir={manifest={},states={},flights={},cooldown={},next=0,serial=0,synced=false,quarantine={},pendingSpawn={},modelRetry={},
    requests={},grants={},requestStarted={},requestSerial=0,profiles=__RED_LOADOUT_PROFILES__,reconTargets={},reconCursor=0,qrfQueue={},qrfServed={},qrfCooldown={},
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
function enemyAir.snapshot()
    if not enemyAir.synced then return "pending" end
    local parts={}
    for id,state in pairs(enemyAir.states) do parts[#parts+1]=id..":"..state end
    table.sort(parts)
    local requests={}
    for id,nonce in pairs(enemyAir.requests) do requests[#requests+1]=id..":"..nonce end
    table.sort(requests)
    return (#parts>0 and table.concat(parts,"|") or "none").."~"..(#requests>0 and table.concat(requests,"|") or "none").."~"..enemyAir.reconWire().."~"..enemyAir.upgradeWire().."~"..enemyAir.counterWire()
end
function StasiDebug.enemyAircraft(session,wire)
    if not ready or terminal or session~=debugSession or type(wire)~="string" or #wire>=131072 then return "unavailable" end
    local incoming,grants,targets,qrf,upgrades,counter={},{},{},{},{},{}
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
                        for token in counterWire:gmatch("[^|]+") do
                            local id,raw,status=token:match("^(%d+):(%d+):([ps])$")
                            local site=raw and territoryCapture.byId[tonumber(raw)]
                            if not id or #id>9 or not site or site.kind=="airbase" or site.openingOwner~="red" or counter[id] then return "invalid" end
                            counter[id]={site=site.id,status=status}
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
                    local id,at=tonumber(raw),tonumber(stamp)
                    local site=id and territoryCapture.byId[id]
                    if not site or site.openingOwner~="red" or not at or at>=1000000000 or seen[id] or #qrf>=8 then return "invalid" end
                    seen[id]=true;qrf[#qrf+1]={site=id,at=at}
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
            if prior and (prior.base~=tonumber(baseId) or prior.model~=model) then return "invalid" end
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
    for id,r in pairs(enemyAir.counterRequests) do if not counter[id] or counter[id].site~=r.site then return "invalid" end end
    enemyAir.counterRequests=counter
    for id,r in pairs(counter) do if r.status=="s" then enemyAir.counterSpent[id]=true end end
    enemyAir.upgrades=upgrades
    for id,status in pairs(upgrades) do
        if status=="a" and not enemyAir.upgradeApplied[id] then enemyAir.installUpgrade(id,true) end
    end
    -- Wake the bounded dispatcher when new stock or a new paid grant arrives.
    for id,row in pairs(incoming) do
        if not enemyAir.manifest[id] then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    for id,grant in pairs(grants) do
        local old=enemyAir.grants[id]
        if not old or old.nonce~=grant.nonce then enemyAir.next=math.min(enemyAir.next,timer.getTime());break end
    end
    enemyAir.manifest=incoming;enemyAir.grants=grants;enemyAir.reconTargets=targets;enemyAir.qrfQueue=qrf;enemyAir.synced=true
    return "accepted"
end
function enemyAir.change(id,state)
    if enemyAir.states[id]==state then return end
    enemyAir.states[id]=state;checkpointRequested=true
    log("red airframe "..id.." "..(state or "available"))
end
function enemyAir.home(r)
    local site=territoryCapture.byId[r.base]
    if not site or site.owner~="red" or not territoryCapture.nativeReady[r.base] then return nil end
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
    enemyAir.flights[id]=nil;enemyAir.cooldown[id]=now+300
    if state=="h" then enemyAir.hold(id,record,"flight outcome unverified")
    else enemyAir.change(id,state) end
end
function enemyAir.unit(r)
    local u=Unit.getByName(r.name)
    if u and u:isExist() and u:getID()==r.unitId then return u end
end
-- Native DCS game departure modes, in preference order. No synthetic flight.
enemyAir.departureFloor={}
function enemyAir.departure(b,info,id,speed,x,z,task)
    local floor=enemyAir.departureFloor[id] or 1
    if floor<=1 then
        local ok,stand=pcall(function()return Parking.choose(rows(b),{},info.mode,info.rad,clear)end)
        if ok and stand then
            return stand,{type="TakeOffParking",action="From Parking Area",airdromeId=b:getID(),
                x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=0,task=task},"parking"
        end
    end
    if floor<=2 then
        local ok,runways=pcall(function()return b:getRunways()end)
        if ok then
            for _,r in pairs(runways or {}) do
                if point(r.position) and finite(r.position.y) and finite(r.course) and finite(r.length) and finite(r.width)
                    and r.length>0 and r.width>=2*info.rad then
                    local p=r.position
                    local free=true
                    -- DCS chooses its native takeoff threshold; check the full strip.
                    local steps=math.max(1,math.ceil(r.length/60))
                    for i=0,steps do
                        local offset=r.length*(i/steps-0.5)
                        local q={x=p.x+math.cos(r.course)*offset,y=p.y,z=p.z-math.sin(r.course)*offset}
                        if not clear(q,math.max(info.rad,r.width/2)) then free=false;break end
                    end
                    if free then
                        local stand={x=p.x,y=p.y,z=p.z,heading=-r.course}
                        return stand,{type="TakeOff",action="From Runway",airdromeId=b:getID(),
                            x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=0,task=task},"runway"
                    end
                end
            end
        end
    end
    local p=b:getPoint()
    local heading=math.atan2(z-p.z,x-p.x)
    local airSpeed=speed
    if info.mode=="large" then airSpeed=math.max(airSpeed,160) end
    local min=tonumber(info.desc.speedMin)
    if min and finite(min) and min>0 then airSpeed=math.max(airSpeed,min*1.15) end
    for i=0,3 do
        local q={x=p.x,y=math.max(p.y,land.getHeight({x=p.x,y=p.z}))+1200+i*350,z=p.z,heading=heading}
        local free=true
        for _,flight in pairs(enemyAir.pendingSpawn) do
            if flight.departure=="air" and flight.departurePoint and distance(q,flight.departurePoint)<1000^2 and math.abs(q.y-flight.departurePoint.y)<300 then free=false end
        end
        if free then
            local checked=true
            world.searchObjects(Object.Category.UNIT,{id=world.VolumeType.SPHERE,params={point=q,radius=350}},function(o)
                if o:isExist() then checked=false;return false end
                return true
            end)
            if checked then
                return q,{type="Turning Point",action="Turning Point",x=q.x,y=q.z,alt=q.y,alt_type="BARO",
                    speed=airSpeed,task=task},"air"
            end
        end
    end
end
-- Destroy only a known, live native instance. Confirm disappearance on later
-- ticks before releasing ownership; do not regard a destroy call as a receipt.
function enemyAir.retireGround(r,u,now,nextMode)
    local g=u:getGroup()
    if not g or not g:isExist() or g:getName()~=r.group then return false end
    r.retiring=true;r.retireAt=now;r.retryDeparture=nextMode
    local ok,err=pcall(function()g:destroy()end)
    if not ok then r.retiring=nil;enemyAir.finish(r.id,"h",now);warn("Red retirement failed "..tostring(err)) end
    return true
end
function enemyAir.observe(now,mutate)
    for id,r in pairs(enemyAir.flights) do
        if r.dead then enemyAir.finish(id,"l",now)
        elseif r.retiring then
            local ok,absent=pcall(function()
                local g=Group.getByName(r.group)
                local u=Unit.getByName(r.name)
                return not (g and g:isExist()) and not (u and u:isExist())
            end)
            if ok and absent then
                r.absentSince=r.absentSince or now
                if now-r.absentSince>=4 then
                    enemyAir.finish(id,nil,now)
                    if r.retryDeparture then
                        enemyAir.departureFloor[id]=r.retryDeparture
                        enemyAir.cooldown[id]=now+30
                        log("Red blocked departure recovered "..id.." next mode "..r.retryDeparture)
                    else
                        enemyAir.departureFloor[id]=nil
                        log("Red landed and recovered "..id)
                    end
                end
            else
                r.absentSince=nil
                if now-r.retireAt>=40 then enemyAir.finish(id,"h",now) end
            end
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
                    r.airborne=true;r.stopped=nil;r.departureStopped=nil;r.touchAtHome=nil;r.landedAtHome=nil
                else
                    local b=enemyAir.home(r)
                    local v=u:getVelocity()
                    local p=u:getPoint()
                    local home=b and p and distance(b:getPoint(),p)<(r.touchAtHome and 6000 or 2500)^2
                    local slow=v and v.x*v.x+v.y*v.y+v.z*v.z<4
                    if r.airborne then
                        -- Native taxiing is preferred. After a home touchdown,
                        -- recover an aircraft that cannot get to a parking stand,
                        -- but never remove it during a moving landing roll.
                        if home and slow and (not r.delivery or distance(p,r.dest)>250^2) then
                            r.stopped=r.stopped or now
                            local delay=r.landedAtHome and 15 or 30
                            if mutate and now-r.stopped>=delay and enemyAir.retireGround(r,u,now) then return true end
                        else r.stopped=nil end
                    elseif home and slow and (r.departure=="parking" or r.departure=="runway") then
                        r.departureStopped=r.departureStopped or now
                        if mutate and now-r.departureStopped>=180 then
                            local nextMode=r.departure=="parking" and 2 or 3
                            if enemyAir.retireGround(r,u,now,nextMode) then return true end
                        end
                    else r.departureStopped=nil end
                end
                if now-r.started>=((r.recon or r.delivery) and 10800 or (r.qrf or r.strikeSite) and 3600 or 1800) then enemyAir.finish(id,"h",now) end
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
    enemyAir.pendingSpawn[r.id]=record
    log("Red BEFORE addGroup "..r.id.." "..r.model.." "..record.group)
    local u=data.units[1]
    log("red spawn details "..debugSession.." "..r.id.." base="..r.base.." departure="..tostring(record.departure).." stand="..tostring(u.parking).." callsign="..tostring(u.callsign).." alt_type="..tostring(u.alt_type).." expected missiles="..(record.expectedMissiles or 0).." bombs="..(record.expectedBombs or 0))
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,category,data)
    record.addAccepted=ok and g~=nil
    log("Red AFTER addGroup "..r.id.." returned="..tostring(record.addAccepted))
    if not ok or not g then
        record.addError="addGroup: "..tostring(g)
        record.lastError=record.addError
        warn("Red native launch returned uncertain "..r.id.." "..record.lastError)
    end
    return true
end
function enemyAir.verifySpawn(r)
    local g=Group.getByName(r.group)
    local u=Unit.getByName(r.name)
    local groupPresent=g and g:isExist()
    local unitPresent=u and u:isExist()
    if groupPresent or unitPresent then r.everPresent=true end
    if not groupPresent and not unitPresent then return nil,"native group/unit absent",true end
    if not groupPresent or not unitPresent then return nil,groupPresent and "native unit absent (group exists)" or "native group absent (unit exists)" end
    if u:getTypeName()~=r.model or u:getCoalition()~=coalition.side.RED then return nil,"native model/coalition mismatch" end
    local ug=u:getGroup()
    if not ug or ug:getName()~=r.group then return nil,"native group identity mismatch" end
    local controller=g:getController()
    if not controller then return nil,"controller not ready" end
    local ammo=u:getAmmo()
    if type(ammo)~="table" then return nil,"ammunition not ready" end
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
                enemyAir.pendingSpawn[id]=nil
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
                enemyAir.pendingSpawn[id]=nil
                enemyAir.flights[id]=r
                if r.strikeSite then
                    enemyAir.lastGroundRole=enemyAir.lastGroundRole or {}
                    enemyAir.lastGroundRole[enemyAir.modelRole(r.model)]=now
                end
                if r.qrf then
                    enemyAir.qrfServed[r.qrf]=r.qrfAt
                    enemyAir.qrfCooldown[r.qrf]=now+600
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
                -- A successful call followed by repeated absence, with no
                -- birth/death or live identity observed, can try the next
                -- departure mode. Never retry a partial or uncertain result.
                local nextMode=r.departure=="parking" and 2 or r.departure=="runway" and 3 or nil
                if nextMode and r.addAccepted and not r.everPresent and ok and absent
                    and r.absentSince and now-r.absentSince>=20 and (r.absentChecks or 0)>=3 then
                    enemyAir.pendingSpawn[id]=nil
                    enemyAir.departureFloor[id]=nextMode
                    enemyAir.cooldown[id]=now+10
                    log("Red spawn absent; fallback "..id.." next mode "..nextMode)
                    checkpointRequested=true
                    return true
                end
                -- Destroy only the verified identity we created; do not
                -- manufacture a replacement or refund an uncertain launch.
                local clean,err=pcall(function()
                    local g=Group.getByName(r.group)
                    local unit=Unit.getByName(r.name)
                    if g and g:isExist() and unit and unit:isExist() and unit:getTypeName()==r.model and unit:getCoalition()==coalition.side.RED then
                        local ug=unit:getGroup()
                        if ug and ug:getName()==r.group then g:destroy() end
                    end
                end)
                if not clean then warn("Red launch cleanup "..id.." "..tostring(err)) end
                enemyAir.pendingSpawn[id]=nil
                enemyAir.modelRetry[r.model]=now+600
                enemyAir.hold(id,r,r.addError and (r.addError.."; "..r.lastError) or r.lastError)
                return true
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
    local speed,landingSpeed=130,90
    if qrf then
        local site=territoryCapture.byId[qrf.site]
        if not site or site.owner~="red" or not grant then return false end
        x,z=site.x,site.z
    end
    if strikeTarget then x,z=strikeTarget.site.x,strikeTarget.site.z end
    if reconTarget then
        x,z=reconTarget.x,reconTarget.z
        speed,landingSpeed=55,35
    end
    local altitude=math.max(p.y,land.getHeight({x=x,y=z}))+1500
    if reconTarget or qrf or strikeTarget then
        for i=0,20 do
            local t=i/20
            altitude=math.max(altitude,land.getHeight({x=p.x+(x-p.x)*t,y=p.z+(z-p.z)*t})+1000)
        end
    end
    local profile=grant and enemyAir.profiles[grant.profile]
    if grant and (not profile or profile.model~=r.model or enemyAir.requests[r.id]~=grant.nonce) then return false end
    if profile and profile.role~="fighter" and not strikeTarget then return false end
    local takeoffTask,patrolTask,landingTask=enemyAir.patrolTasks(grant~=nil,x,z,altitude,speed)
    if strikeTarget then
        takeoffTask,patrolTask,landingTask=enemyAir.strikeTasks(strikeTarget.groupId)
    end
    if reconTarget then
        local hold={number=1,enabled=true,auto=false,id="WrappedAction",params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
        takeoffTask={id="ComboTask",params={tasks={hold}}}
        patrolTask={id="ComboTask",params={tasks={hold,{number=2,enabled=true,auto=false,id="ControlledTask",params={
            task={id="Orbit",params={pattern="Circle",point={x=x,y=z},altitude=altitude,speed=speed}},
            stopCondition={duration=180}}}}}}
        landingTask=takeoffTask
    end
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    local stand,departure,mode=enemyAir.departure(b,info,r.id,speed,x,z,takeoffTask)
    if not stand then return false end
    local route={
        departure,
        {type="Turning Point",action="Turning Point",x=x,y=z,alt=altitude,alt_type="BARO",speed=speed,task=patrolTask},
        {type="Land",action="Landing",airdromeId=b:getID(),x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=landingSpeed,task=landingTask}}
    local pylons={}
    if grant then
        for _,index in ipairs(profile.pylons) do pylons[index]={CLSID=profile.clsid} end
    end
    local data={name=groupName,task=profile and (profile.role=="bomber" and "Pinpoint Strike" or profile.role=="strike" and "CAS" or "CAP") or "Nothing",lateActivation=false,uncontrolled=false,route={points=route},
        units={{name=name,type=r.model,skill="High",parking=stand.id and tostring(stand.id) or nil,x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=departure.speed,heading=stand.heading,
        callsign=100+enemyAir.serial%900,onboard_num=string.format("%03d",enemyAir.serial%999+1),
        payload={pylons=pylons,fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=0}}}}
    local record={name=name,group=groupName,departure=mode,departurePoint=stand,recon=reconTarget~=nil,reconSite=reconTarget and reconTarget.id,
        qrf=qrf and qrf.site,qrfAt=qrf and qrf.at,
        strikeSite=strikeTarget and strikeTarget.site.id,
        expectedMissiles=profile and profile.category=="missile" and profile.count or nil,
        expectedBombs=profile and profile.category=="bomb" and profile.count or nil}
    if grant then
        enemyAir.requests[r.id]=nil
        enemyAir.requestStarted[r.id]=nil
        enemyAir.grants[r.id]=nil
        checkpointRequested=true
    end
    return enemyAir.beginSpawn(r,record,data,Group.Category.AIRPLANE,now)
end
function enemyAir.pickQrf(now)
    local at=campaignOffset+math.floor(now-started)
    for _,request in ipairs(enemyAir.qrfQueue) do
        local site=territoryCapture.byId[request.site]
        local occupied=false
        for _,flight in pairs(enemyAir.flights) do
            if flight.qrf==request.site then occupied=true;break end
        end
        for _,flight in pairs(enemyAir.pendingSpawn) do if flight.qrf==request.site then occupied=true;break end end
        if site and site.owner=="red" and not occupied and at>=request.at and at-request.at<900
            and (enemyAir.qrfServed[request.site] or -1)<request.at
            and now>=(enemyAir.qrfCooldown[request.site] or 0) then return request end
    end
end
-- Report native presence separately from the durable operations ledger.
function enemyAir.reportPresence(now)
    if now<(enemyAir.nextPresence or 0) then return end
    enemyAir.nextPresence=now+10
    local pending,verified,airborne,missing=0,0,0,0
    for _ in pairs(enemyAir.pendingSpawn) do pending=pending+1 end
    for _,r in pairs(enemyAir.flights) do
        local ok,present,inAir=pcall(function()
            local u=enemyAir.unit(r)
            if not u or u:getLife()<=0 then return false,false end
            return true,u:inAir()
        end)
        if ok and present then
            verified=verified+1
            if inAir then airborne=airborne+1 end
        else missing=missing+1 end
    end
    log("red presence "..debugSession.." "..(campaignOffset+math.floor(now-started)).." "..pending.." "..verified.." "..airborne.." "..missing)
end
function enemyAir.strikeTarget(now)
    local at=campaignOffset+math.floor(now-started)
    local assigned={}
    for _,flight in pairs(enemyAir.flights) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    for _,flight in pairs(enemyAir.pendingSpawn) do if flight.strikeSite then assigned[flight.strikeSite]=true end end
    local best
    for id,row in pairs(enemyAir.intel) do
        local site=territoryCapture.byId[id]
        if site and site.owner=="blue" and not assigned[id] and row.groundGroup and at>=row.seconds and at-row.seconds<900 then
            local ok,valid=pcall(function()
                local g=Group.getByName(row.groundGroup)
                return g and g:isExist() and g:getID()==row.groundGroupId and g:getCoalition()==coalition.side.BLUE
            end)
            if ok and valid and (not best or row.seconds>best.seconds or (row.seconds==best.seconds and id<best.site.id)) then
                best={site=site,groupId=row.groundGroupId,seconds=row.seconds}
            end
        end
    end
    return best
end
function enemyAir.modelRole(model)
    for _,p in pairs(enemyAir.profiles) do if p.model==model then return p.role end end
end
function enemyAir.poll(players,now,mutate)
    if not enemyAir.synced then return false end
    enemyAir.reportPresence(now)
    local ok,busy=pcall(function()
        if enemyAir.observeSpawn(now,mutate) then return true end
        enemyAir.reconScan(now)
        if enemyAir.observe(now,mutate) then return true end
        if not mutate or not enemyAir.startupPublished or now<enemyAir.next then return false end
        local n,drones=enemyAir.quarantineCount()
        local pending=0
        for _,flight in pairs(enemyAir.flights) do if flight.recon then drones=drones+1 elseif not flight.delivery then n=n+1 end end
        for id in pairs(enemyAir.requests) do
            local r=enemyAir.manifest[id]
            local age=now-(enemyAir.requestStarted[id] or now)
            local limit=enemyAir.grants[id] and 300 or 180
            if not r or r.status=="x" or r.status=="h" or r.status=="l" or age>=limit then
                enemyAir.requests[id]=nil;enemyAir.requestStarted[id]=nil
                enemyAir.grants[id]=nil;checkpointRequested=true
                if r then enemyAir.cooldown[id]=math.max(enemyAir.cooldown[id] or 0,now+120) end
                log("red sortie request released "..id)
            else pending=pending+1 end
        end
        if n>=2 and drones>=2 then return false end
        enemyAir.next=now+30
        local ids={}
        for id in pairs(enemyAir.manifest) do ids[#ids+1]=id end
        local target=enemyAir.strikeTarget(now)
        local groundActive=false
        for _,flight in pairs(enemyAir.flights) do if flight.strikeSite then groundActive=true end end
        for _,flight in pairs(enemyAir.pendingSpawn) do if flight.strikeSite then groundActive=true end end
        local function priority(id)
            if enemyAir.grants[id] and enemyAir.requests[id]==enemyAir.grants[id].nonce then return 0 end
            local role=enemyAir.modelRole(enemyAir.manifest[id].model)
            if target and not groundActive and (role=="strike" or role=="bomber") then return 1 end
            return 2
        end
        table.sort(ids,function(a,b)
            local x,y=priority(a),priority(b)
            if x~=y then return x<y end
            if x==1 then
                local last=enemyAir.lastGroundRole or {}
                local ra,rb=enemyAir.modelRole(enemyAir.manifest[a].model),enemyAir.modelRole(enemyAir.manifest[b].model)
                local la,lb=last[ra] or -1,last[rb] or -1
                if la~=lb then return la<lb end
            end
            return tonumber(a)<tonumber(b)
        end)
        for _,id in ipairs(ids) do
            local r=enemyAir.manifest[id]
            if (r.status=="a" or r.status=="f" or r.status=="p" or r.status=="r" or r.status=="q") and not enemyAir.states[id] and not enemyAir.pendingSpawn[id] and now>=(enemyAir.cooldown[id] or 0) and now>=(enemyAir.modelRetry[r.model] or 0) then
                if enemyAir.drones[r.model] and drones<2 and #enemyAir.reconTargets>0 then
                    -- Avoid duplicate game reconnaissance assignments.
                    local assigned={}
                    for _,flight in pairs(enemyAir.flights) do
                        if flight.reconSite then assigned[flight.reconSite]=true end
                    end
                    for _,flight in pairs(enemyAir.pendingSpawn) do
                        if flight.reconSite then assigned[flight.reconSite]=true end
                    end
                    for i=1,#enemyAir.reconTargets do
                        enemyAir.reconCursor=enemyAir.reconCursor%#enemyAir.reconTargets+1
                        local target=territoryCapture.byId[enemyAir.reconTargets[enemyAir.reconCursor]]
                        if target and not assigned[target.id] then
                            if enemyAir.launch(r,now,nil,target) then return true end
                            break
                        end
                    end
                elseif n<2 and enemyAir.supports(r.model) then
                    local grant=enemyAir.grants[id]
                    local groundRole=enemyAir.modelRole(r.model)~="fighter"
                    if grant and enemyAir.requests[id]==grant.nonce then
                        if not groundRole or (target and not groundActive) then
                            if enemyAir.launch(r,now,grant,nil,not groundRole and enemyAir.pickQrf(now) or nil,groundRole and target or nil) then return true end
                        end
                    elseif not enemyAir.requests[id] and n+pending<2 and (not groundRole or (target and not groundActive)) then
                        enemyAir.requestSerial=enemyAir.requestSerial+1
                        enemyAir.requests[id]=tostring(enemyAir.requestSerial)
                        enemyAir.requestStarted[id]=now
                        checkpointRequested=true;pending=pending+1
                    end
                end
            end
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
    local death=e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_UNIT_LOST
    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH
    local landed=e.id==E.S_EVENT_LAND
    local birth=E.S_EVENT_BIRTH and e.id==E.S_EVENT_BIRTH
    if not e.initiator or not (death or touch or landed or birth) then return end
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
            end
        end
    end
    if birth then return end
    for _,r in pairs(enemyAir.flights) do
        if r.name==name and r.unitId==id and not r.retiring then
            if death then r.dead=true
            else
                local same,home=pcall(function()
                    local b=enemyAir.home(r)
                    return b and e.place and e.place:getID()==b:getID()
                end)
                if same and home then
                    r.airborne=true;r.touchAtHome=true
                    if landed then r.landedAtHome=true end
                end
            end
        end
    end
end})
