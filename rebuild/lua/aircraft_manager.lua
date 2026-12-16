-- Shared native aircraft boundary. The calling systems own mission policy,
-- campaign receipts and their queues. Never access newly returned handles here.
Fleet.aircraft={serial=0}
function Fleet.aircraft.spawn(nation,category,data)
    local ok,result=pcall(function()
        assert(type(data)=="table" and type(data.name)=="string" and #data.name>0,"invalid aircraft group")
        assert(category==Group.Category.AIRPLANE or category==Group.Category.HELICOPTER,"invalid aircraft category")
        assert(type(data.units)=="table" and #data.units>0 and data.route and type(data.route.points)=="table" and #data.route.points>0,"missing aircraft or route")
        local g=Group.getByName(data.name)
        assert(not g or not g:isExist(),"aircraft group already exists")
        local names={}
        for _,u in ipairs(data.units) do
            assert(type(u.name)=="string" and #u.name>0 and not names[u.name] and type(u.type)=="string","invalid aircraft identity")
            names[u.name]=true
            local old=Unit.getByName(u.name)
            assert(not old or not old:isExist(),"aircraft unit already exists")
            assert(finite(u.x) and finite(u.y) and finite(u.alt) and finite(u.speed) and u.speed>=0,"invalid aircraft coordinates")
            Fleet.aircraft.serial=Fleet.aircraft.serial+1
            local n=Fleet.aircraft.serial
            u.alt_type=u.alt_type or "BARO"
            u.skill=u.skill or "High"
            if not u.callsign then
                if nation==country.id.CJTF_BLUE then
                    local names={"Enfield","Springfield","Uzi","Colt","Dodge","Ford","Chevy","Pontiac"}
                    local c=math.floor((n-1)/9)%#names+1
                    local f=(n-1)%9+1
                    u.callsign={c,f,1,name=names[c]..f.."1"}
                else u.callsign=100+n%900 end
            end
            u.onboard_num=u.onboard_num or string.format("%03d",n%999+1)
            if u.heading and not u.psi then u.psi=-u.heading end
        end
        if data.lateActivation==nil then data.lateActivation=false end
        if data.uncontrolled==nil then data.uncontrolled=false end
        return coalition.addGroup(nation,category,data)
    end)
    -- Return the native result without reading its controller or units.
    if not ok or not result then warn("aircraft creation "..tostring(data and data.name)..": "..tostring(result)) end
    return ok,result
end
function Fleet.aircraft.lookup(groupName,unitName,model,side)
    local g=Group.getByName(groupName)
    local u=Unit.getByName(unitName)
    local gp=g and g:isExist()
    local up=u and u:isExist()
    if not gp and not up then return nil,"native group/unit absent",true end
    if not gp or not up then return nil,gp and "native unit absent (group exists)" or "native group absent (unit exists)",false end
    if u:getName()~=unitName or u:getTypeName()~=model or u:getCoalition()~=side then return nil,"native model/coalition mismatch",false end
    local ug=u:getGroup()
    if not ug or ug:getName()~=groupName or ug:getID()~=g:getID() then return nil,"native group identity mismatch",false end
    if u:getPlayerName() then return nil,"native aircraft occupied",false end
    return u,nil,false,g
end
function Fleet.aircraft.watch(groupName,unitName,model,side,now,delay,timeout)
    return {group=groupName,name=unitName,model=model,side=side,checkAt=now+(delay or 10),deadline=now+(timeout or 40)}
end
function Fleet.aircraft.registration(r,now)
    if now<r.checkAt then return nil,"settling",false end
    local ok,u,why,absent,g=pcall(Fleet.aircraft.lookup,r.group,r.name,r.model,r.side)
    if ok and u then return u,nil,false,g end
    return nil,ok and why or tostring(u),now>=r.deadline
end
function Fleet.aircraft.gone(groupName,unitName)
    local g=Group.getByName(groupName)
    local u=Unit.getByName(unitName)
    return not (g and g:isExist()) and not (u and u:isExist())
end
-- Callers mark retirement before the native call; a synchronous death
-- notification must not turn successful recovery into an aircraft loss.
function Fleet.aircraft.retire(groupName,unitName,model,side,unitId,groupId,groundOnly)
    local ok,result=pcall(function()
        local u,why,_,g=Fleet.aircraft.lookup(groupName,unitName,model,side)
        assert(u,why)
        assert(not unitId or u:getID()==unitId,"unit identity changed")
        assert(not groupId or g:getID()==groupId,"group identity changed")
        if groundOnly then
            for _,member in ipairs(g:getUnits()) do
                assert(member:isExist() and not member:getPlayerName(),"formation contains an occupied or missing aircraft")
                assert(Fleet.aircraft.stationary(member,2),"formation aircraft still moving")
            end
        else
            assert(#g:getUnits()==1,"cannot retire a formation as one aircraft")
        end
        g:destroy()
        return true
    end)
    if ok then return result end
    return false,tostring(result)
end
function Fleet.aircraft.retirement(record,groupName,unitName,now,timeout)
    local ok,gone=pcall(Fleet.aircraft.gone,groupName,unitName)
    if ok and gone then
        record.absentSince=record.absentSince or now
        if now-record.absentSince>=4 then return "gone" end
    else record.absentSince=nil end
    if now-record.retireAt>=(timeout or 40) then return "timeout" end
    return "pending"
end
function Fleet.aircraft.stationary(u,limit)
    if u:inAir() then return false end
    local v=u:getVelocity()
    return v and v.x*v.x+v.y*v.y+v.z*v.z<(limit or 2)^2
end
function Fleet.aircraft.departure(b,info,floor,speed,x,z,task,pending)
    floor=floor or 1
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
    if floor>=3 then
        local p=b:getPoint()
        local heading=math.atan2(z-p.z,x-p.x)
        local airSpeed=speed
        if info.mode=="large" then airSpeed=math.max(airSpeed,160) end
        local min=tonumber(info.desc.speedMin)
        if min and finite(min) and min>0 then airSpeed=math.max(airSpeed,min*1.15) end
        for i=0,3 do
            local q={x=p.x,y=math.max(p.y,land.getHeight({x=p.x,y=p.z}))+1200+i*350,z=p.z,heading=heading}
            local free=true
            for _,flight in pairs(pending or {}) do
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
end
function Fleet.aircraft.onField(b,p)
    local ok,runways=pcall(function() return b:getRunways() end)
    if ok and type(runways)=="table" then
        for _,r in pairs(runways) do
            if r.position and r.position.x and r.position.z and r.course and r.width and r.length and r.width>0 and r.length>0 then
                local dx,dz=p.x-r.position.x,p.z-r.position.z
                local c,s=math.cos(-r.course),math.sin(-r.course)
                if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then return true end
            end
        end
    end
    local ok2,spots=pcall(function() return b:getParking(false) end)
    if ok2 and type(spots)=="table" then
        for _,t in pairs(spots) do
            if (t.Term_Type==40 or t.Term_Type==72 or t.Term_Type==104) and t.vTerminalPos and distance(p,t.vTerminalPos)<50^2 then return true end
        end
    end
    return false
end
