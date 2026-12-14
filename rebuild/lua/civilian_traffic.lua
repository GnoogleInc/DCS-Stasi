-- Ambient civilian flights: no campaign inventory, economic or combat tasks.
local civilianAir={active={},unavailable={},serial=0,next=0,scan=0,report=0,band=0,seed=728291,
    country=nil,checked=false,blocked=false,spawned=0,rejected=0,completed=0,
    bands={
        {name="cargo",cap=4,models={"IL-76MD","An-26B","An-30M"},
            altitude={6700,10000},speed={170,205},length={180000,330000},cursor=0},
        {name="jet",cap=4,models={"Yak-40","L-39C","C-101EB","MB-339APAN"},
            altitude={4600,9000},speed={150,190},length={140000,260000},cursor=0},
        {name="light",cap=4,models={"Yak-52","Christen Eagle II","TF-51D","Falcon_Gyrocopter"},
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
function civilianAir.path(band,players)
    -- Routes lie in the playable Syria catalogue rectangle, avoiding edge
    -- extremes. These are fictional ambient routes, not real flight plans.
    local anchors={}
    for _,player in pairs(players) do if player.point then anchors[#anchors+1]=player.point end end
    for attempt=1,8 do
        local length=civilianAir.range(band.length[1],band.length[2])
        local theta=civilianAir.range(0,math.pi*2)
        local dx,dz=math.cos(theta)*length/2,math.sin(theta)*length/2
        local cx,cz=civilianAir.range(-240000,240000),civilianAir.range(-190000,260000)
        if #anchors>0 then
            local anchor=anchors[math.floor(civilianAir.random()*#anchors)+1]
            local offset=civilianAir.range(15000,35000)
            local sign=civilianAir.random()<0.5 and -1 or 1
            cx,cz=anchor.x-math.sin(theta)*offset*sign,anchor.z+math.cos(theta)*offset*sign
        end
        local a={x=cx-dx,z=cz-dz}
        local b={x=cx+dx,z=cz+dz}
        local valid=true
        for _,p in pairs(players) do
            if p.point and (distance(a,p.point)<12000^2 or distance(b,p.point)<12000^2) then
                valid=false;break
            end
        end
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
function civilianAir.cleanup(name)
    local g=Group.getByName(name)
    if g and g:isExist() then
        local ok=pcall(function()g:destroy()end)
        if not ok then return false end
    end
    local after=Group.getByName(name)
    return not after or not after:isExist()
end
function civilianAir.observe(now,mutate)
    if now<civilianAir.scan then return false end
    civilianAir.scan=now+10
    for name,r in pairs(civilianAir.active) do
        local u=Unit.getByName(r.unit)
        local remove=r.invalid or now>=r.deadline
        if not u or not u:isExist() then remove=true
        else
            local p=u:getPoint()
            if not p or u:getLife()<=0 or not u:inAir() then remove=true
            elseif distance(p,r.dest)<r.arrival^2 then remove=true end
        end
        if remove and mutate then
            if civilianAir.cleanup(name) then
                if not r.invalid then civilianAir.completed=civilianAir.completed+1 end
                civilianAir.active[name]=nil
            else civilianAir.blocked=true end
            return true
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
    local ok,g=pcall(coalition.addGroup,civilianAir.country,Group.Category.AIRPLANE,data)
    local verified=false
    if ok and g then
        local checked,result=pcall(function()
            local u=g:getUnit(1)
            if not u or not u:isExist() or u:getName()~=unit or u:getTypeName()~=model or
                u:getCoalition()~=coalition.side.NEUTRAL then return false end
            for _,ammo in pairs(u:getAmmo() or {}) do
                if type(ammo.count)=="number" and ammo.count>0 then return false end
            end
            return true
        end)
        verified=checked and result
    end
    if not verified then
        civilianAir.unavailable[model]=true
        civilianAir.rejected=civilianAir.rejected+1
        warn("civilian spawn not verified "..model.." country="..tostring(civilianAir.country).." native="..tostring(ok))
        -- Keep the record until verified cleanup, preventing orphan growth.
        return true
    end
    r.invalid=false
    civilianAir.spawned=civilianAir.spawned+1
    log("civilian flight "..model.." "..(skin or "default livery").." country="..civilianAir.country)
    return true
end
function civilianAir.poll(players,now,mutate)
    local ok,busy=pcall(function()
        if civilianAir.observe(now,mutate) then return true end
        if now>=civilianAir.report then
            civilianAir.report=now+60
            local counts={cargo=0,jet=0,light=0}
            for _,r in pairs(civilianAir.active) do if not r.invalid then counts[r.band]=counts[r.band]+1 end end
            local mode=civilianAir.blocked and "blocked" or not next(players) and "waiting_players" or civilianAir.checked and not civilianAir.country and "no_neutral" or not mutate and "busy" or "running"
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
        civilianAir.next=now+civilianAir.range(20,45)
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
