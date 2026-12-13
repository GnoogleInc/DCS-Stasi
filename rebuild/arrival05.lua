-- Do not let a ramp refresh claim a taxi destination during an arrival.
local function arrivalActive()
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="review" and f.state~="uncertain_spawn" then return true end
    end
    return false
end

local function arrivalStand(b,u,f)
    local p,v=u:getPoint(),u:getVelocity()
    if v.x^2+v.z^2>=0.25 then return nil,p,"moving" end
    if not f.runways then
        local ok,list=pcall(b.getRunways,b)
        if not ok or type(list)~="table" or not next(list) then return nil,p,"runway data unavailable" end
        f.runways=list
    end
    for _,r in pairs(f.runways) do
        if not (r.position and r.position.x and r.position.z and r.course and
            r.width and r.width>0 and r.length and r.length>0) then return nil,p,"invalid runway data" end
        local dx,dz=p.x-r.position.x,p.z-r.position.z
        local c,s=math.cos(-r.course),math.sin(-r.course)
        if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then
            return nil,p,"runway stop"
        end
    end
    local best,stand=12^2,nil
    for _,t in pairs(b:getParking(false) or {}) do
        if (t.Term_Type==104 or t.Term_Type==72) and t.Term_Index and t.vTerminalPos then
            local d=distance(p,t.vTerminalPos)
            if d<=best then best=d;stand=t.Term_Index end
        end
    end
    if stand then return stand,p,"stand "..stand end
    return nil,p,"off stand"
end

-- Release only our verified display groups, one per safe poll. Never touch
-- player slots, campaign ownership or third-party units.
local function prepareArrival(b,now)
    for _,f in pairs(debugFlights) do
        if not f.finished then return false,"one supplier at a time" end
    end
    if rampDisabled then return false,"ramp checks unavailable" end
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d then
            if d.phase~="visible" or r.state~="available" then return false,"ramp not ready" end
            log("clearing display for arrival "..r.id.." stand="..d.stand.id)
            r.homeStand=d.stand.id
            if not retire(r,d,now) then return false,"could not clear ramp" end
            return nil
        end
    end
    local _,_,reserved=reserve(b)
    if not reserved.large then return false,"no clear large stand at Rayak" end
    log("arrival ramp clear large stand="..reserved.large.id)
    return true
end
