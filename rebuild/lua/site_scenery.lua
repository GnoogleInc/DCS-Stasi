-- Lightweight native scenery for game field sites. It is not a warehouse,
-- capture prerequisite or an additional defender slot.
garrison.scenery={records={},limit=12,range=30000,retireRange=50000,nextObserve=0}
-- type, shape, local x/z offsets, conservative clearance radius, heading offset
garrison.scenery.layouts={
    outpost={
        {"FARP Tent","PalatkaB",-37,-35,14,0},
        {"FARP Tent","PalatkaB",-37,9,14,0},
        {"Barracks 2","kazarma2",24,-41,24,0},
        {"Container brown","konteiner_brown",29,13,12,0},
        {"Container brown","konteiner_brown",59,13,12,0},
        {"Comms tower M","tele_bash_m",-42,49,15,0},
    },
    factory={
        {"Repair workshop","tech",-53,-38,24,0},
        {"Small werehouse 1","s1",21,-42,24,0},
        {"Small werehouse 1","s1",21,35,24,0},
        {"Container brown","konteiner_brown",-54,22,12,0},
        {"Container brown","konteiner_brown",-54,55,12,0},
        {"Fuel tank","toplivo-bak",78,18,18,0},
        {"Barracks 2","kazarma2",78,-43,24,0},
    },
    oil={
        {"Oil derrick","neftevyshka",-56,-35,22,0},
        {"Oil derrick","neftevyshka",17,-35,22,0},
        {"Fuel tank","toplivo-bak",64,29,18,0},
        {"Fuel tank","toplivo-bak",15,43,18,0},
        {"Repair workshop","tech",-60,39,24,0},
        {"Container brown","konteiner_brown",70,-39,12,0},
    },
    sam={
        {"FARP Tent","PalatkaB",-35,-29,14,0},
        {"FARP Tent","PalatkaB",-35,12,14,0},
        {"Comms tower M","tele_bash_m",24,-35,15,0},
        {"Container brown","konteiner_brown",24,9,12,0},
        {"Container brown","konteiner_brown",52,9,12,0},
        {"Fuel tank","toplivo-bak",-12,55,18,0},
    },
}
function garrison.sceneAirfields(site)
    local fields={}
    for _,a in pairs(world.getAirbases() or {}) do
        if a:isExist() and distance(site,a:getPoint())<(site.radius+4500)^2 and
            a:getDesc().category==Airbase.Category.AIRDROME then
            local rs,ps=a:getRunways(),a:getParking(false)
            if type(rs)~="table" or not next(rs) or type(ps)~="table" or not next(ps) then return nil end
            for _,r in pairs(rs) do
                if not r.position or not finite(r.course) or not finite(r.length) or not finite(r.width)
                    or r.length<=0 or r.width<=0 then return nil end
            end
            fields[#fields+1]={rs=rs,ps=ps}
        end
    end
    return fields
end
function garrison.sceneClear(site,p,rad,fields)
    p.y=land.getHeight({x=p.x,y=p.z})
    if not finite(p.y) then return false end
    -- Sample the entire conservative footprint, not just its centre.
    for _,o in ipairs({{0,0},{1,0},{-1,0},{0,1},{0,-1},{0.71,0.71},{-0.71,0.71},{0.71,-0.71},{-0.71,-0.71}}) do
        local q={x=p.x+o[1]*rad,z=p.z+o[2]*rad}
        if land.getSurfaceType({x=q.x,y=q.z})~=1 or not garrison.inside(site,q) then return false end
        local y=land.getHeight({x=q.x,y=q.z})
        if not finite(y) or math.abs(y-p.y)>2 then return false end
        for _,f in ipairs(fields) do if not garrison.clearField(q,f.rs,f.ps) then return false end end
    end
    return clear(p,rad)
end
function garrison.scenePlan(site,now)
    local state=garrison.scenery
    local r=state.records[site.id]
    if r then return r end
    if not state.layouts[site.kind] then return nil end
    local fields=garrison.sceneAirfields(site)
    if not fields then
        state.retry=state.retry or {};state.retry[site.id]=now+60
        return nil
    end
    local profile=state.layouts[site.kind]
    local best
    -- At most four candidate compounds; choose the most usable layout.
    -- No per-frame scenery/terrain scan.
    for attempt=0,3 do
        local angle=((site.id*17+attempt*137)%360)*math.pi/180
        local c,s=math.cos(angle),math.sin(angle)
        local reach=attempt==0 and 0 or math.min(300,site.radius*0.35)
        local origin={x=site.x+c*reach,z=site.z+s*reach}
        if garrison.sceneClear(site,origin,10,fields) then
            local props={}
            for i,v in ipairs(profile) do
                local p={x=origin.x+v[3]*c-v[4]*s,z=origin.z+v[3]*s+v[4]*c}
                local good=true
                for _,q in ipairs(props) do
                    if distance(p,q)<(v[5]+q.rad+4)^2 then good=false;break end
                end
                if good and garrison.sceneClear(site,p,v[5],fields) then
                    p.rad=v[5];p.kind=v[1];p.shape=v[2];p.heading=(angle+v[6])%(2*math.pi)
                    p.name="STASI-SCENE-"..site.id.."-"..i
                    props[#props+1]=p
                end
            end
            if not best or #props>#best.props then
                best={site=site,origin=origin,angle=angle,props=props,fields=fields}
            end
            if #props==#profile then break end
        end
    end
    if best and #best.props>=2 then
        state.records[site.id]=best
        return best
    end
    -- Cache a failed plan briefly. A nearby player or vehicle can move away.
    state.retry=state.retry or {};state.retry[site.id]=now+60
end
function garrison.scenePosition(r,index,kind,placed,rs,ps,now)
    local state=garrison.scenery
    if not state.layouts[r.site.kind] then return nil end
    local plan=state.records[r.site.id]
    if not plan and now>=(state.retry and state.retry[r.site.id] or 0) then
        local ok,result=pcall(garrison.scenePlan,r.site,now)
        if ok then plan=result else state.retry=state.retry or {};state.retry[r.site.id]=now+60 end
    end
    if not plan then return nil end
    local infantry=kind:find("Infantry",1,true)~=nil
    local truck=kind=="Ural-375"
    local rad=infantry and 4 or 11
    local reach=infantry and 85 or truck and 100 or 150
    for attempt=0,31 do
        local angle=plan.angle+(index*53+attempt*137)*math.pi/180
        local radius=reach+15*(attempt%5)
        local p={x=plan.origin.x+math.cos(angle)*radius,z=plan.origin.z+math.sin(angle)*radius}
        local good=true
        for _,q in ipairs(plan.props) do
            if distance(p,q)<(rad+q.rad+12)^2 then good=false;break end
        end
        if good then
            for _,q in ipairs(placed) do
                if distance(p,q)<(rad+(q.sceneRad or 10)+12)^2 then good=false;break end
            end
        end
        if good and garrison.sceneClear(r.site,p,rad,plan.fields) and garrison.clearField(p,rs,ps) then
            p.sceneRad=rad;p.heading=(infantry and angle or plan.angle)%(2*math.pi)
            return p
        end
    end
end
function garrison.sceneCountry(site)
    -- Prefer a neutral country actually present in the mission. Decorative
    -- objects should not become extra enemy targets merely on ownership change.
    if coalition.getCountries then
        local ok,list=pcall(coalition.getCountries,coalition.side.NEUTRAL)
        if ok and type(list)=="table" then
            for _,id in ipairs(list) do if id==82 then return id end end
            for _,id in ipairs(list) do if type(id)=="number" then return id end end
        end
    end
    if site.owner=="red" then return country.id.CJTF_RED end
    if site.owner=="blue" then return country.id.CJTF_BLUE end
end
function garrison.sceneObject(slot)
    local o=StaticObject.getByName(slot.name)
    if o and o:isExist() then return o end
end
function garrison.sceneObserve(r)
    for _,slot in ipairs(r.props) do
        if slot.spawned and slot.confirmed and not slot.dead then
            local o=garrison.sceneObject(slot)
            if not o or (o.getLife and o:getLife()<=0) then
                slot.dead=true
                log("site scenery destroyed "..slot.name)
            end
        end
    end
end
function garrison.sceneAdd(r,slot,now)
    if garrison.sceneObject(slot) then slot.failed=true;slot.spawned=true;return false end
    if not garrison.sceneClear(r.site,slot,slot.rad,r.fields) then
        slot.retry=now+30;return false
    end
    local id=garrison.sceneCountry(r.site)
    if not id then slot.failed=true;return false end
    -- Mark first so a native exception can never create duplicate props.
    slot.spawned=true
    local ok,obj=pcall(coalition.addStaticObject,id,{
        name=slot.name,type=slot.kind,shape_name=slot.shape,category="Fortifications",
        x=slot.x,y=slot.z,heading=slot.heading,dead=false})
    local native=garrison.sceneObject(slot)
    if not ok or not obj or not native then
        slot.failed=true
        warn("site scenery unavailable "..slot.kind.." "..slot.name.." "..tostring(obj))
    else slot.confirmed=true end
    return true
end
function garrison.sceneRemove(slot,now)
    local o=garrison.sceneObject(slot)
    if o then
        local ok=pcall(function()o:destroy()end)
        if not ok or garrison.sceneObject(slot) then
            slot.retireRetry=now+30
            return true
        end
    end
    slot.spawned=false;slot.confirmed=false;slot.retireRetry=nil
    return o~=nil
end
function garrison.scenePoll(players,now,mutate)
    local state=garrison.scenery
    local active,nearest,nearestD,build,buildD,retire=0,nil,math.huge,nil,math.huge,nil
    local observe=now>=state.nextObserve
    if observe then state.nextObserve=now+5 end
    for _,site in ipairs(territoryMap.sites) do
        if state.layouts[site.kind] then
            local d=math.huge
            for _,p in pairs(players) do if p.point then d=math.min(d,distance(p.point,site)) end end
            local r=state.records[site.id]
            if r and r.active then
                if observe then garrison.sceneObserve(r) end
                if d>state.retireRange^2 then r.farSince=r.farSince or now else r.farSince=nil end
                if r.farSince and now-r.farSince>=90 then
                    local remaining=false
                    for _,slot in ipairs(r.props) do
                        if slot.spawned then
                            remaining=true
                            if not retire and now>=(slot.retireRetry or 0) then retire=slot end
                        end
                    end
                    if not remaining then r.active=false;r.farSince=nil end
                elseif d<=state.range^2 then
                    for _,slot in ipairs(r.props) do
                        if not slot.dead and not slot.failed and not slot.spawned and now>=(slot.retry or 0) and d<buildD then
                            build={r=r,slot=slot};buildD=d;break
                        end
                    end
                end
                if r.active then active=active+1 end
            elseif d<=state.range^2 and d<nearestD and now>=(state.retry and state.retry[site.id] or 0) then
                nearest=site;nearestD=d
            end
        end
    end
    if not mutate then return false end
    if retire and garrison.sceneRemove(retire,now) then return true end
    if nearest and active<state.limit and (not build or nearestD<buildD) then
        local r=state.records[nearest.id] or garrison.scenePlan(nearest,now)
        if r then
            r.active=true;r.farSince=nil
            for _,slot in ipairs(r.props) do
                if not slot.dead and not slot.failed and not slot.spawned and now>=(slot.retry or 0) then
                    return garrison.sceneAdd(r,slot,now)
                end
            end
        end
        return false
    end
    if build then return garrison.sceneAdd(build.r,build.slot,now) end
    return false
end
function garrison.sceneTick(players,now,mutate)
    local state=garrison.scenery
    if now<(state.pauseUntil or 0) then return false end
    local ok,changed=pcall(garrison.scenePoll,players,now,mutate)
    if not ok then
        state.pauseUntil=now+30
        warn("site scenery poll: "..tostring(changed))
        return mutate
    end
    return changed
end
