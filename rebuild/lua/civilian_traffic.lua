-- Ambient civilian flights: no campaign inventory, economic or combat tasks.
local civilianAir={active={},unavailable={},serial=0,next=0,scan=0,report=0,band=0,seed=728291,
    country=nil,checked=false,blocked=false,spawned=0,rejected=0,completed=0,
    bands={
        {name="cargo",cap=1,models={"IL-76MD","An-26B","An-30M"},
            altitude={6700,10000},speed={170,205},length={180000,330000},cursor=0},
        {name="jet",cap=1,models={"Yak-40","L-39C","C-101EB","MB-339APAN"},
            altitude={4600,9000},speed={150,190},length={140000,260000},cursor=0},
        {name="light",cap=1,models={"Yak-52","Christen Eagle II","TF-51D","Falcon_Gyrocopter"},
            altitude={650,1800},speed={37,60},length={45000,85000},cursor=0}
    }}
function civilianAir.random()
    civilianAir.seed=(civilianAir.seed*16807)%2147483647
    return civilianAir.seed/2147483647
end
function civilianAir.range(lo,hi)
    return lo+(hi-lo)*civilianAir.random()
end
function civilianAir.neutral()
    local ids={}
    if coalition.getCountries then
        local ok,list=pcall(coalition.getCountries,coalition.side.NEUTRAL)
        if ok and type(list)=="table" then
            for _,id in pairs(list) do if type(id)=="number" then ids[id]=true end end
        end
    end
    local neutral=env.mission.coalition and env.mission.coalition.neutrals
    for _,entry in pairs(neutral and neutral.country or {}) do
        if type(entry.id)=="number" then ids[entry.id]=true end
    end
    local choices={}
    for id in pairs(ids) do
        local ok,side=pcall(coalition.getCountryCoalition,id)
        if ok and side==coalition.side.NEUTRAL then choices[#choices+1]=id end
    end
    table.sort(choices)
    for _,key in ipairs({"UN_PEACEKEEPERS","SWITZERLAND","AUSTRIA"}) do
        for _,id in ipairs(choices) do if country.id[key]==id then return id end end
    end
    return choices[1]
end
-- All distances are fictional DCS map coordinates. Ambient routes are
-- deliberately kept away from military sites, front lines and active players.
function civilianAir.pointSegment2(p,a,b)
    local dx,dz=b.x-a.x,b.z-a.z
    local len=dx*dx+dz*dz
    if len<=0 then return distance(p,a) end
    local t=math.max(0,math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/len))
    return distance(p,{x=a.x+t*dx,z=a.z+t*dz})
end
function civilianAir.segmentDistance2(a,b,c,d)
    local function cross(p,q,r)
        return (q.x-p.x)*(r.z-p.z)-(q.z-p.z)*(r.x-p.x)
    end
    local overlap=math.max(math.min(a.x,b.x),math.min(c.x,d.x))<=math.min(math.max(a.x,b.x),math.max(c.x,d.x))
        and math.max(math.min(a.z,b.z),math.min(c.z,d.z))<=math.min(math.max(a.z,b.z),math.max(c.z,d.z))
    if overlap and cross(a,b,c)*cross(a,b,d)<=0 and cross(c,d,a)*cross(c,d,b)<=0 then return 0 end
    return math.min(civilianAir.pointSegment2(a,c,d),civilianAir.pointSegment2(b,c,d),
        civilianAir.pointSegment2(c,a,b),civilianAir.pointSegment2(d,a,b))
end
function civilianAir.exclusions(players)
    local points,lines={},{}
    for _,s in ipairs(territoryMap.sites) do
        if s.owner=="blue" or s.owner=="red" then points[#points+1]={point=s,radius=20000+(s.radius or 0)} end
    end
    for _,p in pairs(players) do
        if p.point then points[#points+1]={point=p.point,radius=25000} end
    end
    for _,e in ipairs(territoryMap.frontEdges or {}) do
        if territoryMap.frontKind(territoryCapture.byId[e[1]],territoryCapture.byId[e[2]])=="front" then
            lines[#lines+1]={a={x=e[3],z=e[4]},b={x=e[5],z=e[6]}}
        end
    end
    return points,lines
end
function civilianAir.safeRoute(a,b,points,lines)
    -- Cheap conservative broad phase. Keep the original exact checks near
    -- the route, including a one-metre margin for floating point rounding.
    local minX,maxX=math.min(a.x,b.x),math.max(a.x,b.x)
    local minZ,maxZ=math.min(a.z,b.z),math.max(a.z,b.z)
    for _,r in ipairs(points) do
        local p,pad=r.point,r.radius+1
        if p.x>=minX-pad and p.x<=maxX+pad and p.z>=minZ-pad and p.z<=maxZ+pad and
            civilianAir.pointSegment2(p,a,b)<r.radius^2 then return false end
    end
    for _,r in ipairs(lines) do
        local c,d=r.a,r.b
        if math.max(c.x,d.x)>=minX-15001 and math.min(c.x,d.x)<=maxX+15001 and
            math.max(c.z,d.z)>=minZ-15001 and math.min(c.z,d.z)<=maxZ+15001 and
            civilianAir.segmentDistance2(a,b,c,d)<15000^2 then return false end
    end
    return true
end
function civilianAir.path(band,players)
    local points,lines=civilianAir.exclusions(players)
    for attempt=1,32 do
        local length=civilianAir.range(band.length[1],band.length[2])
        local theta=civilianAir.range(0,math.pi*2)
        local dx,dz=math.cos(theta)*length/2,math.sin(theta)*length/2
        local cx,cz=civilianAir.range(-240000,240000),civilianAir.range(-190000,260000)
        local a={x=cx-dx,z=cz-dz}
        local b={x=cx+dx,z=cz+dz}
        local valid=civilianAir.safeRoute(a,b,points,lines)
        if valid then
            local peak=0
            local n=math.ceil(length/1500)
            for i=0,n do
                local f=i/n
                local height=land.getHeight({x=a.x+(b.x-a.x)*f,y=a.z+(b.z-a.z)*f})
                if type(height)~="number" then valid=false;break end
                peak=math.max(peak,height)
            end
            if valid then
                local altitude=civilianAir.range(band.altitude[1],band.altitude[2])
                if band.name=="light" then
                    altitude=peak+altitude
                    -- Avoid turning a low-level flight into a high-altitude
                    -- mountain transit. Resample a lower-terrain route instead.
                    if altitude>3800 then valid=false end
                else altitude=math.max(altitude,peak+1000) end
                if valid then
                    a.y=altitude;b.y=altitude
                    return a,b,theta,length
                end
            end
        end
    end
end
function civilianAir.cleanup(name,r,now)
    if Fleet.aircraft.gone(name,r.unit) then
        r.retireAt=now;r.absentSince=now
        return true
    end
    local ok,why=Fleet.aircraft.retire(name,r.unit,r.model,coalition.side.NEUTRAL,r.unitId,r.groupId,false)
    if ok then r.retireAt=now else warn("civilian retirement unverified "..tostring(why)) end
    return ok
end
function civilianAir.observe(now,mutate)
    if now<civilianAir.scan then return false end
    civilianAir.scan=now+10
    for name,r in pairs(civilianAir.active) do
        if r.retireAt then
            local outcome=Fleet.aircraft.retirement(r,name,r.unit,now)
            if outcome=="gone" then
                if not r.invalid then civilianAir.completed=civilianAir.completed+1 end
                civilianAir.active[name]=nil
            elseif outcome=="timeout" then civilianAir.blocked=true end
        else
        local u=Unit.getByName(r.unit)
        if r.registration then
            local native,why,expired=Fleet.aircraft.registration(r.registration,now)
            if native then
                local ok,unarmed=pcall(function()
                    for _,a in pairs(assert(native:getAmmo(),"ammo unavailable")) do
                        if type(a.count)=="number" and a.count>0 then return false end
                    end
                    return true
                end)
                if ok and unarmed then
                    r.registration=nil;r.invalid=false;r.unitId=native:getID();r.groupId=native:getGroup():getID()
                    civilianAir.spawned=civilianAir.spawned+1
                    log("civilian flight verified "..r.model)
                elseif ok or now>=r.registration.deadline then expired=true end
            end
            if expired then
                civilianAir.unavailable[r.model]=true
                civilianAir.rejected=civilianAir.rejected+1
                r.registration=nil
                warn("civilian spawn not verified "..r.model.." "..tostring(why or "payload"))
            end
        end
        local remove=not r.registration and (r.invalid or now>=r.deadline)
        if r.registration then remove=false
        elseif not u or not u:isExist() then remove=true
        else
            local p=u:getPoint()
            if not p or u:getLife()<=0 or not u:inAir() then remove=true
            elseif distance(p,r.dest)<r.arrival^2 then remove=true end
        end
        if remove and mutate and not civilianAir.blocked then
            if not civilianAir.cleanup(name,r,now) then civilianAir.blocked=true end
            return true
        end
        end
    end
    return false
end
function civilianAir.spawn(band,model,now,players)
    local info=spec(model)
    if not info or (info.mode~="plane" and info.mode~="large") then
        civilianAir.unavailable[model]=true
        log("civilian model unavailable "..model)
        return false
    end
    local a,b,heading,length=civilianAir.path(band,players)
    civilianAir.noSafeRoute=not a
    if not a then return false end
    local speed=civilianAir.range(band.speed[1],band.speed[2])
    if model=="An-26B" or model=="An-30M" then speed=135 end
    if model=="Yak-40" then speed=155 end
    if model=="Falcon_Gyrocopter" then speed=33 end
    if model=="TF-51D" then speed=75 end
    civilianAir.serial=civilianAir.serial+1
    local name="STASI-CIV-"..debugSession:sub(1,8).."-"..civilianAir.serial
    local unit=name.."-1"
    if Group.getByName(name) or Unit.getByName(unit) then return false end
    local skins=supplierOptions.liveries[model:lower()]
    local skin=skins and #skins>0 and skins[math.floor(civilianAir.random()*#skins)+1] or nil
    local hold={id="ComboTask",params={tasks={{number=1,enabled=true,auto=false,id="WrappedAction",
        params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}}}}
    local function waypoint(p)
        return {type="Turning Point",action="Turning Point",x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=speed,
            task={id="ComboTask",params={tasks={}}}}
    end
    local first=waypoint(a);first.task=hold
    local data={name=name,task="Nothing",lateActivation=false,uncontrolled=false,route={points={first,waypoint(b)}},
        units={{name=unit,type=model,livery_id=skin,x=a.x,y=a.z,alt=a.y,speed=speed,heading=heading,psi=-heading,
            skill="High",onboard_num=string.format("%03d",civilianAir.serial%999+1),
            payload={pylons={},fuel=tonumber(info.desc.fuelMassMax) or 1000,flare=0,chaff=0,gun=0}}}}
    local r={unit=unit,model=model,band=band.name,dest=b,arrival=math.max(1200,speed*12),
        deadline=now+length/speed*2+300,invalid=true}
    civilianAir.active[name]=r
    r.registration=Fleet.aircraft.watch(name,unit,model,coalition.side.NEUTRAL,now)
    local ok,g=Fleet.aircraft.spawn(civilianAir.country,Group.Category.AIRPLANE,data)
    if not ok or not g then warn("civilian creation uncertain "..model) end
    return true
end
function civilianAir.poll(players,now,mutate)
    local ok,busy=pcall(function()
        if civilianAir.observe(now,mutate) then return true end
        if now>=civilianAir.report then
            civilianAir.report=now+60
            local counts={cargo=0,jet=0,light=0}
            for _,r in pairs(civilianAir.active) do if not r.invalid then counts[r.band]=counts[r.band]+1 end end
            local mode=civilianAir.blocked and "blocked" or not next(players) and "waiting_players" or civilianAir.checked and not civilianAir.country and "no_neutral" or not mutate and "busy" or civilianAir.noSafeRoute and "no_safe_route" or "running"
            log(string.format("civilian status %s %d %d %d %d %d %d %s",debugSession,counts.cargo,counts.jet,counts.light,civilianAir.spawned,civilianAir.rejected,civilianAir.completed,mode))
        end
        if civilianAir.blocked or not mutate or not next(players) or now<civilianAir.next then return false end
        if not civilianAir.checked then
            civilianAir.country=civilianAir.neutral();civilianAir.checked=true
            if not civilianAir.country then warn("civilian traffic disabled: no native neutral country available");return false end
            log("civilian neutral country "..civilianAir.country)
            civilianAir.seed=math.floor(now*1000)%2147483646+1
        end
        if not civilianAir.country then return false end
        civilianAir.next=now+civilianAir.range(60,120)
        for _=1,#civilianAir.bands do
            civilianAir.band=civilianAir.band%#civilianAir.bands+1
            local band=civilianAir.bands[civilianAir.band]
            local count=0
            for _,r in pairs(civilianAir.active) do if r.band==band.name then count=count+1 end end
            if count<band.cap then
                for _=1,#band.models do
                    band.cursor=band.cursor%#band.models+1
                    local model=band.models[band.cursor]
                    if not civilianAir.unavailable[model] then
                        if civilianAir.spawn(band,model,now,players) then return true end
                        break
                    end
                end
            end
        end
        return false
    end)
    if not ok then
        if now>=(civilianAir.warning or 0) then warn("civilian traffic: "..tostring(busy));civilianAir.warning=now+60 end
        civilianAir.next=now+60
        return false
    end
    return busy
end
