-- Native DCS flights; prepaid and verified aircraft can conduct local CAP.
local enemyAir={manifest={},states={},flights={},cooldown={},next=0,serial=0,synced=false,blocked=false,
    requests={},grants={},requestSerial=0,profiles=__RED_LOADOUT_PROFILES__}
-- __RED_PATROL_TASKS__
-- __RED_RECON_TASKS__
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
    return (#parts>0 and table.concat(parts,"|") or "none").."~"..(#requests>0 and table.concat(requests,"|") or "none").."~"..enemyAir.reconWire()
end
function StasiDebug.enemyAircraft(session,wire)
    if not ready or terminal or session~=debugSession or type(wire)~="string" or #wire>=131072 then return "unavailable" end
    local incoming,grants={},{}
    local split=wire:find("~",1,true)
    if split then
        local tail=wire:sub(split+1)
        wire=wire:sub(1,split-1)
        for row in tail:gmatch("[^|]+") do
            local id,nonce,profile=row:match("^(%d+):(%d+):([%w_]+)$")
            if not id or grants[id] or not enemyAir.profiles[profile] then return "invalid" end
            grants[id]={nonce=nonce,profile=profile}
        end
    end
    if wire~="none" then
        if wire:sub(1,1)=="|" or wire:sub(-1)=="|" or wire:find("||",1,true) then return "invalid" end
        for row in wire:gmatch("[^|]+") do
            local id,baseId,model,state=row:match("^(%d+):(%d+):([%w _/%-%.]+):([afplhx])$")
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
    enemyAir.manifest=incoming;enemyAir.grants=grants;enemyAir.synced=true
    return "accepted"
end
function enemyAir.change(id,state)
    if enemyAir.states[id]==state then return end
    enemyAir.states[id]=state;checkpointRequested=true
    log("red airframe "..id.." "..(state or "available"))
end
function enemyAir.home(r)
    local site=territoryCapture.byId[r.base]
    if not site or site.owner~="red" then return nil end
    local b=Airbase.getByName(garrison.airbases[r.base])
    if b and b:getCoalition()==coalition.side.RED then return b end
end
function enemyAir.finish(id,state,now)
    enemyAir.flights[id]=nil;enemyAir.cooldown[id]=now+300
    if state=="h" then enemyAir.blocked=true end
    enemyAir.change(id,state)
end
function enemyAir.unit(r)
    local u=Unit.getByName(r.name)
    if u and u:isExist() and u:getID()==r.unitId then return u end
end
function enemyAir.observe(now,mutate)
    for id,r in pairs(enemyAir.flights) do
        if r.dead then enemyAir.finish(id,"l",now)
        else
            local u=enemyAir.unit(r)
            if not u then
                r.missing=r.missing or now
                if now-r.missing>=10 then enemyAir.finish(id,"h",now) end
            elseif u:getLife()<=0 then enemyAir.finish(id,"l",now)
            else
                r.missing=nil
                if u:inAir() then r.airborne=true;r.stopped=nil
                elseif r.airborne then
                    local b=enemyAir.home(r)
                    local v=u:getVelocity()
                    if b and v and distance(b:getPoint(),u:getPoint())<2500^2 and v.x*v.x+v.y*v.y+v.z*v.z<4 then
                        r.stopped=r.stopped or now
                        if mutate and now-r.stopped>=30 then
                            local g=u:getGroup()
                            if g and g:getName()==r.group then
                                r.retiring=true
                                local ok=pcall(function()g:destroy()end)
                                if ok and not enemyAir.unit(r) then enemyAir.finish(id,nil,now)
                                else enemyAir.finish(id,"h",now) end
                                return true
                            end
                        end
                    else r.stopped=nil end
                end
                if now-r.started>=1800 then enemyAir.finish(id,"h",now) end
            end
        end
    end
    return false
end
function enemyAir.launch(r,now,grant)
    local b=enemyAir.home(r)
    if not b then return false end
    local info=spec(r.model)
    if not info or info.mode~="plane" then return false end
    local stand=Parking.choose(rows(b),{},info.mode,info.rad,clear)
    if not stand then return false end
    local p=b:getPoint()
    local x,z=p.x+8000,p.z+8000
    local altitude=math.max(p.y,land.getHeight({x=x,y=z}))+1500
    local takeoffTask,patrolTask,landingTask=enemyAir.patrolTasks(grant~=nil,x,z,altitude,130)
    enemyAir.serial=enemyAir.serial+1
    local name="STASI-RED-"..debugSession:sub(1,8).."-"..r.id.."-"..enemyAir.serial
    local groupName=name.."-GROUP"
    if Group.getByName(groupName) or Unit.getByName(name) then return false end
    local route={
        {type="TakeOffParking",action="From Parking Area",airdromeId=b:getID(),x=stand.x,y=stand.z,alt=stand.y,alt_type="BARO",speed=0,task=takeoffTask},
        {type="Turning Point",action="Turning Point",x=x,y=z,alt=altitude,alt_type="BARO",speed=130,task=patrolTask},
        {type="Land",action="Landing",airdromeId=b:getID(),x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=90,task=landingTask}}
    local pylons={}
    if grant then
        local profile=enemyAir.profiles[grant.profile]
        if not profile or profile.model~=r.model or enemyAir.requests[r.id]~=grant.nonce then return false end
        for _,index in ipairs(profile.pylons) do pylons[index]={CLSID=profile.clsid} end
    end
    local data={name=groupName,task=grant and "CAP" or "Nothing",lateActivation=false,uncontrolled=false,route={points=route},
        units={{name=name,type=r.model,skill="High",parking=stand.id,x=stand.x,y=stand.z,alt=stand.y,speed=0,
        onboard_num=string.format("%03d",enemyAir.serial%999+1),
        payload={pylons=pylons,fuel=info.desc.fuelMassMax or 2000,flare=0,chaff=0,gun=0}}}}
    -- Quarantine first. Any exception or uncertain native result must not clone this aircraft.
    enemyAir.blocked=true;enemyAir.change(r.id,"h")
    if grant then
        enemyAir.requests[r.id]=nil
        enemyAir.grants[r.id]=nil
        checkpointRequested=true
    end
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,Group.Category.AIRPLANE,data)
    if not ok or not g then return true end
    local u=g:getUnit(1)
    if not u or not u:isExist() or u:getName()~=name or u:getTypeName()~=r.model or u:getCoalition()~=coalition.side.RED then return true end
    if grant then
        -- Hold fire on the ground; native patrol waypoint tasks enable
        -- engagement only after takeoff. Failed verification quarantines.
        local controller=g:getController()
        if not controller then return true end
        controller:setOption(AI.Option.Air.id.ROE,AI.Option.Air.val.ROE.WEAPON_HOLD)
        local count=0
        for _,entry in pairs(u:getAmmo() or {}) do
            if entry.desc and entry.desc.category==Weapon.Category.MISSILE then count=count+entry.count end
        end
        if count~=#enemyAir.profiles[grant.profile].pylons then
            warn("Red prepaid test payload not verified "..r.id)
            pcall(function()g:destroy()end)
            return true
        end
        log("red prepaid CAP payload verified "..r.id.." "..grant.profile)
    end
    enemyAir.flights[r.id]={id=r.id,base=r.base,name=name,group=groupName,unitId=u:getID(),started=now}
    enemyAir.change(r.id,grant and "p" or "f");enemyAir.blocked=false
    return true
end
function enemyAir.poll(players,now,mutate)
    if not enemyAir.synced then return false end
    local ok,busy=pcall(function()
        enemyAir.reconScan(now)
        if enemyAir.observe(now,mutate) then return true end
        if enemyAir.blocked or not mutate or not next(players) or now<enemyAir.next then return false end
        local n,pending=0,0
        for _ in pairs(enemyAir.flights) do n=n+1 end
        for id in pairs(enemyAir.requests) do
            local r=enemyAir.manifest[id]
            if not r or r.status=="x" or r.status=="h" or r.status=="l" then
                enemyAir.requests[id]=nil;checkpointRequested=true
            else pending=pending+1 end
        end
        if n>=2 then return false end
        enemyAir.next=now+120
        local ids={}
        for id in pairs(enemyAir.manifest) do ids[#ids+1]=id end
        table.sort(ids,function(a,b)return tonumber(a)<tonumber(b)end)
        for _,id in ipairs(ids) do
            local r=enemyAir.manifest[id]
            if (r.status=="a" or r.status=="f" or r.status=="p") and not enemyAir.states[id] and now>=(enemyAir.cooldown[id] or 0) then
                if enemyAir.supports(r.model) then
                    local grant=enemyAir.grants[id]
                    if grant and enemyAir.requests[id]==grant.nonce then
                        if enemyAir.launch(r,now,grant) then return true end
                    elseif not enemyAir.requests[id] and n+pending<2 then
                        enemyAir.requestSerial=enemyAir.requestSerial+1
                        enemyAir.requests[id]=tostring(enemyAir.requestSerial)
                        checkpointRequested=true;pending=pending+1
                    end
                end
            end
        end
        return false
    end)
    if not ok then
        if now>=(enemyAir.nextWarning or 0) then warn("Red flight poll: "..tostring(busy));enemyAir.nextWarning=now+60 end
        return enemyAir.blocked
    end
    return busy
end
world.addEventHandler({onEvent=function(_,e)
    if not e.initiator or (e.id~=E.S_EVENT_DEAD and e.id~=E.S_EVENT_CRASH and e.id~=E.S_EVENT_UNIT_LOST) then return end
    local ok,name,id=pcall(function()return e.initiator:getName(),e.initiator:getID()end)
    if not ok then return end
    for _,r in pairs(enemyAir.flights) do
        if r.name==name and r.unitId==id and not r.retiring then r.dead=true end
    end
end})
