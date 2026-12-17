-- Native DCS player-slot recovery. The original fleet record remains occupied.
-- A replacement is an unarmed ferry representation, not a new inventory item.
Fleet.recovery={serial=0,dirty=false}
function Fleet.recovery.sample(r,id,near,airborne)
    -- Preserve the basic roster observation even if an optional API fails.
    r.lastFlight={near=near,airborne=airborne,at=timer.getTime()}
    local name=id:match("^(.*)#%d+$")
    local ok,s=pcall(function()
        local u=name and Unit.getByName(name)
        if not u or not u:isExist() or key(u)~=id then return nil end
        local p,v,pos=u:getPoint(),u:getVelocity(),u:getPosition()
        local g=u:getGroup()
        local desc=u:getDesc()
        local fuel=u:getFuel()
        if not point(p) or not finite(p.y) or not v or not pos or not pos.x or
            not finite(v.x) or not finite(v.y) or not finite(v.z) then return nil end
        return {point=p,speed=math.sqrt(v.x^2+v.y^2+v.z^2),heading=math.atan2(pos.x.z,pos.x.x),
            fuel=type(fuel)=="number" and type(desc.fuelMassMax)=="number" and
                math.max(0,math.min(1,fuel))*desc.fuelMassMax or nil,
            healthy=u:getLife0()>0 and u:getLife()/u:getLife0()>=0.98,
            airborne=u:inAir(),near=near,at=timer.getTime(),group=g and g:getName(),
            single=g and #g:getUnits()==1}
    end)
    if ok and s then r.lastFlight=s end
end
function Fleet.recovery.route(b,p,speed)
    local h=b:getPoint()
    local empty={id="ComboTask",params={tasks={}}}
    return {
        {type="Turning Point",action="Turning Point",x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=speed,task=empty},
        {type="Land",action="Landing",airdromeId=b:getID(),x=h.x,y=h.z,alt=h.y,alt_type="BARO",speed=speed,task=empty}
    }
end
function Fleet.recovery.hold(id,r,why)
    if Fleet.weaponDiscard then Fleet.weaponDiscard(id) end
    r.state="held";r.key=nil;r.missing=nil;r.recovery=nil;r.fault=nil;active[id]=nil
    Fleet.recovery.dirty=true
    warn(r.id.." recovery held: "..why)
end
function Fleet.recovery.release(id,r,stand)
    if Fleet.release(r,id) then
        if Fleet.weaponReturn then Fleet.weaponReturn(id,timer.getTime()) end
        active[id]=nil;r.recovery=nil;r.departed=nil;r.lastFlight=nil
        r.homeStand=stand;r.lastStand=nil;r.lastParkPoint=nil
        Fleet.recovery.dirty=true
        log("player recovery returned "..r.id)
    end
end
function Fleet.recovery.parked(b,u)
    if not Fleet.aircraft.stationary(u,0.5) then return nil end
    local p=u:getPoint()
    if not point(p) or distance(p,b:getPoint())>4000^2 then return nil end
    local best,id=12^2,nil
    for _,t in pairs(b:getParking(false) or {}) do
        if (t.Term_Type==40 or t.Term_Type==72 or t.Term_Type==104) and t.vTerminalPos and t.Term_Index then
            local d=distance(p,t.vTerminalPos)
            if d<=best then best=d;id=t.Term_Index end
        end
    end
    return id
end
function Fleet.recovery.poll(b,players,now,mutate)
    for id,r in pairs(active) do
        local rec=r.recovery
        if rec and not players[id] then
            local name=id:match("^(.*)#%d+$")
            local u=name and Unit.getByName(name)
            local exists=u and u:isExist()
            local valid=exists and key(u)==id
            if valid and u:getPlayerName() then
                rec.since=now -- another crew member or a reconnect is still present
            elseif rec.phase=="retiring" then
                local outcome=Fleet.aircraft.retirement(rec,rec.retireGroup,name,now,20)
                if outcome=="gone" then Fleet.recovery.release(id,r,rec.stand)
                elseif outcome=="timeout" then Fleet.recovery.hold(id,r,"retirement unverified") end
            elseif exists and not valid then
                Fleet.recovery.hold(id,r,"native identity changed")
            elseif valid and u:getLife()<=0 then
                if Fleet.weaponDiscard then Fleet.weaponDiscard(id) end
                Fleet.loss(r);active[id]=nil;Fleet.recovery.dirty=true
            elseif rec.phase=="creating" then
                local replacement,why,expired=Fleet.aircraft.registration(rec.registration,now)
                if replacement then
                    local nextId=key(replacement)
                    if Fleet.weaponDiscard then Fleet.weaponDiscard(id) end -- unarmed replacement, original stores not recovered
                    active[id]=nil;active[nextId]=r;r.key=nextId
                    rec.phase="returning";rec.registration=nil
                    Fleet.recovery.dirty=true
                    log("player recovery replacement "..r.id.." "..replacement:getName())
                    return false
                elseif expired then Fleet.recovery.hold(id,r,"replacement unverified: "..tostring(why)) end
            elseif rec.phase=="returning" then
                if not exists then
                    -- Never respawn an AI recovery that has itself disappeared.
                    Fleet.recovery.hold(id,r,"return aircraft disappeared")
                else
                    local stand=Fleet.recovery.parked(b,u)
                    if stand then
                        if rec.stand~=stand then rec.stand=stand;rec.stopped=now end
                        if mutate and now-(rec.stopped or now)>=10 then
                            local g=u:getGroup()
                            if g and g:isExist() and #g:getUnits()==1 and not u:getPlayerName() then
                                if Fleet.weaponSample then Fleet.weaponSample(id,u,now) end
                                rec.phase="retiring";rec.retireAt=now;rec.retireGroup=g:getName()
                                local ok=Fleet.aircraft.retire(rec.retireGroup,u:getName(),r.kind,BLUE,u:getID(),g:getID(),true)
                                if not ok then Fleet.recovery.hold(id,r,"native retirement failed") end
                                return true
                            end
                        end
                    else rec.stand=nil;rec.stopped=nil end
                end
            elseif rec.phase=="waiting" and now-rec.since>=6 and not r.display then
                local snap=r.lastFlight
                if valid then
                    if u:inAir() and mutate then
                        local g=u:getGroup()
                        if g and g:isExist() and #g:getUnits()==1 then
                            local p,v=u:getPoint(),u:getVelocity()
                            local speed=math.sqrt(v.x^2+v.y^2+v.z^2)
                            local ok=pcall(function()
                                local controller=assert(g:getController())
                                controller:setTask({id="Mission",params={route={points=Fleet.recovery.route(b,p,speed)}}})
                            end)
                            if ok then
                                rec.phase="returning";Fleet.recovery.dirty=true
                                log("player recovery native takeover "..r.id)
                            else Fleet.recovery.hold(id,r,"native takeover failed") end
                            return true
                        end
                    elseif not u:inAir() and Fleet.recovery.parked(b,u) then
                        rec.phase="returning"
                    end
                elseif snap and not snap.airborne and snap.near then
                    Fleet.recovery.release(id,r,r.lastStand)
                elseif mutate then
                    -- Require an explicit crew departure, a recent healthy
                    -- airborne sample and a fully absent original group.
                    local g=snap and snap.group and Group.getByName(snap.group)
                    if not snap or not snap.airborne or not snap.healthy or not snap.single or
                        not snap.fuel or snap.fuel<=0 or now-snap.at>30 or not r.departed or
                        (g and g:isExist() and #g:getUnits()>0) then
                        Fleet.recovery.hold(id,r,"no safe replacement evidence")
                    else
                        local info=spec(r.kind)
                        if not info then Fleet.recovery.hold(id,r,"model unavailable");return false end
                        Fleet.recovery.serial=Fleet.recovery.serial+1
                        local n="AS-RETURN-"..r.id.."-"..Fleet.recovery.serial
                        local p=snap.point
                        if Group.getByName(n.."-GROUP") or Unit.getByName(n) or losses[id] then
                            Fleet.recovery.hold(id,r,"replacement identity unavailable");return false
                        end
                        local cat=info.mode=="helicopter" and Group.Category.HELICOPTER or Group.Category.AIRPLANE
                        rec.phase="creating";Fleet.recovery.dirty=true
                        local data={name=n.."-GROUP",task="Nothing",lateActivation=false,uncontrolled=false,
                            route={points=Fleet.recovery.route(b,p,snap.speed)},
                            units={{name=n,type=r.kind,skill="Excellent",x=p.x,y=p.z,alt=p.y,alt_type="BARO",
                                heading=snap.heading,speed=snap.speed,
                                payload={pylons={},fuel=snap.fuel,flare=0,chaff=0,gun=0}}}}
                        rec.registration=Fleet.aircraft.watch(data.name,n,r.kind,BLUE,now)
                        local ok,new=Fleet.aircraft.spawn(country.id.CJTF_BLUE,cat,data)
                        if not ok or not new then warn("player recovery creation uncertain "..r.id) end
                        return true
                    end
                end
            end
        end
    end
    return false
end

