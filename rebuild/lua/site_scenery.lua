-- Lightweight native scenery for game field sites. It is not a warehouse,
-- capture prerequisite or an additional defender slot.
-- Site-local random stream, independent of mission/session PRNG. Stable slots
-- and deterministic variation are preserved across streaming and rehosting.
function garrison.siteRoll(id,salt,limit)
    local n=(id*104729+salt*15485863+23)%2147483647
    n=(n*48271)%2147483647
    n=(n*48271)%2147483647
    return n%limit
end
garrison.variantModels={}
function garrison.availableVariant(kind)
    if garrison.variantModels[kind]==nil then
        local ok,d=pcall(Unit.getDescByName,kind)
        garrison.variantModels[kind]=ok and d~=nil and d.category==Unit.Category.GROUND_UNIT or false
    end
    return garrison.variantModels[kind]
end
-- Equivalent game roster roles, bounded by the original site slot budget.
-- Optional models fall back to the original template if DCS lacks them.
garrison.unitVariants={
    ["BTR-80"]={"BTR-80","BTR-82A","BMP-2","BMP-1","BTR-80"},
    ["BMP-2"]={"BMP-2"},
    ["BMP-3"]={"BMP-3"},
    ["T-72B"]={"T-72B"},
    ["Infantry AK"]={"Infantry AK","Infantry AK ver2","Infantry AK ver3","Infantry AK"},
    ["Ural-375"]={"Ural-375","Ural-4320T","Ural-375"},
}
function garrison.siteRoster(site,template)
    local units={}
    for i,kind in ipairs(template) do
        local options=garrison.unitVariants[kind]
        local chosen=options and options[1+garrison.siteRoll(site.id,i+100,#options)] or kind
        if not garrison.availableVariant(chosen) then
            if kind=="BTR-80" and garrison.siteRoll(site.id,i+700,3)==0 and garrison.availableVariant("BMP-2") then
                chosen="BMP-2"
            elseif (kind=="BMP-3" or kind=="T-72B") and garrison.availableVariant("BMP-2") then
                chosen="BMP-2"
            else chosen=kind end
        end
        units[i]=chosen
    end
    return units
end
for _,r in pairs(garrison.sites) do
    r.units=garrison.siteRoster(r.site,r.units)
end

garrison.scenery={records={},limit=12,range=30000,retireRange=50000,nextObserve=0}
-- type, shape, local x/z offsets, conservative clearance radius, heading offset
garrison.scenery.layouts={
    airbase={
        {"Repair workshop","tech",-53,-38,24,0},
        {"Small werehouse 1","s1",21,-42,24,0},
        {"Container brown","konteiner_brown",-54,22,12,0},
        {"Container brown","konteiner_brown",-54,55,12,0},
        {"Fuel tank","toplivo-bak",78,18,18,0},
        {"FARP Tent","PalatkaB",78,-43,14,0},
    },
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
-- Select a different decorative subset and transform the existing templates.
-- Retain characteristic objects (first two slots), and reserve two optional
-- cosmetic building slots for the existing installed defence upgrade.
function garrison.sceneProfile(site)
    local source=garrison.scenery.layouts[site.kind]
    if not source then return nil end
    local span=1+garrison.siteRoll(site.id,11,3) -- compact, standard, spacious
    local scale=({1,1.25,1.6})[span]
    local mirror=garrison.siteRoll(site.id,12,2)==0 and -1 or 1
    local profile={}
    for i,v in ipairs(source) do
        local pick=garrison.siteRoll(site.id,30+i,5)
        local tier=i<=2 and 1 or pick==0 and 2 or pick==1 and 0 or 1
        if tier~=0 then
            profile[#profile+1]={v[1],v[2],v[3]*scale*mirror,v[4]*scale,v[5],v[6],tier,i}
        end
    end
    local more=garrison.siteRoll(site.id,63,2)==0 and
        {"FARP Tent","PalatkaB",0,0,14,0} or {"Container brown","konteiner_brown",0,0,12,0}
    more[3]=110*scale*mirror;more[4]=65*scale;more[7]=2;more[8]=#source+1
    profile[#profile+1]=more
    return profile
end
function garrison.sceneTier(site)
    -- Read only the already installed native upgrade, never a pending purchase.
    local r=garrison.sites[site.id]
    return r and r.sceneLevel==2 and 2 or 1
end
function garrison.sceneAirfields(site)
    return Fleet.placement.fields(site,site.radius+4500)
end
function garrison.sceneClear(site,p,rad,fields,slope)
    p.y=land.getHeight({x=p.x,y=p.z})
    if not finite(p.y) then return false end
    -- Sample the entire conservative footprint, not just its centre.
    for _,o in ipairs({{0,0},{1,0},{-1,0},{0,1},{0,-1},{0.71,0.71},{-0.71,0.71},{0.71,-0.71},{-0.71,-0.71}}) do
        local q={x=p.x+o[1]*rad,z=p.z+o[2]*rad}
        if land.getSurfaceType({x=q.x,y=q.z})~=1 or not garrison.inside(site,q) then return false end
        local y=land.getHeight({x=q.x,y=q.z})
        if not finite(y) or math.abs(y-p.y)>(slope or 2) then return false end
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
    local profile=garrison.sceneProfile(site)
    local best
    -- At most four candidate compounds; choose the most usable layout.
    -- No per-frame scenery/terrain scan.
    for attempt=0,7 do
        local angle=((garrison.siteRoll(site.id,7,360)+attempt*137)%360)*math.pi/180
        local c,s=math.cos(angle),math.sin(angle)
        local reach=attempt==0 and 0 or math.min(850,site.radius*(0.22+0.12*(attempt%4)))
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
                    p.name="STASI-SCENE-"..site.id.."-"..v[8]
                    p.tier=v[7]
                    props[#props+1]=p
                end
            end
            local count=0
            for _,p in ipairs(props) do if p.tier==1 then count=count+1 end end
            if not best or count>best.baseCount or (count==best.baseCount and #props>#best.props) then
                best={site=site,origin=origin,angle=angle,props=props,fields=fields,baseCount=count}
            end
            if #props==#profile then break end
        end
    end
    if best and best.baseCount>=2 then
        state.records[site.id]=best
        return best
    end
    -- Cache a failed plan briefly. A nearby player or vehicle can move away.
    state.retry=state.retry or {};state.retry[site.id]=now+60
end
-- Three visual distribution styles, with deterministic alternative candidates.
-- Every candidate uses game-world clearance, including planned scenery.
function garrison.scenePosition(r,index,kind,placed,rs,ps,now)
    local state=garrison.scenery
    local site=r.site
    local plan=state.records[site.id]
    if not plan and now>=(state.retry and state.retry[site.id] or 0) then
        local ok,result=pcall(garrison.scenePlan,site,now)
        if ok then plan=result else state.retry=state.retry or {};state.retry[site.id]=now+60 end
    end
    local fields=plan and plan.fields or placed.sceneFields or garrison.sceneAirfields(site)
    if not fields then return nil end
    placed.sceneFields=fields
    local style=garrison.siteRoll(site.id,81,3)
    local rad=kind:find("Infantry",1,true) and 4 or 11
    local origin=plan and plan.origin or site
    local direction=garrison.siteRoll(site.id,82,360)
    local reach=math.min(220,site.radius*0.32)
    local attempts=#(r.units or {})>24 and 96 or 64
    for attempt=0,attempts-1 do
        local angle=(direction+garrison.siteRoll(site.id,200+index,360)+attempt*137)*math.pi/180
        local centre=origin
        local radius=reach+(attempt%7)*22
        if style==1 then
            radius=math.min(site.radius-60,site.radius*(0.28+0.10*(attempt%6)))
            centre=site
        elseif style==2 then
            local shift=direction*math.pi/180
            local offset=(index%2==0 and 1 or -1)*math.min(170,site.radius*0.22)
            centre={x=origin.x+math.cos(shift)*offset,z=origin.z+math.sin(shift)*offset}
            radius=90+(attempt%7)*30
        end
        -- Later candidates widen the search rather than compromising clearance.
        if attempt>=40 then
            centre=site;radius=math.min(site.radius-60,site.radius*(0.2+0.12*(attempt%6)))
        end
        local p={x=centre.x+math.cos(angle)*radius,z=centre.z+math.sin(angle)*radius}
        local good=true
        for _,q in ipairs(plan and plan.props or {}) do
            if distance(p,q)<(rad+q.rad+12)^2 then good=false;break end
        end
        if good then for _,q in ipairs(placed) do
            if distance(p,q)<(rad+(q.sceneRad or 10)+12)^2 then good=false;break end
        end end
        if good and garrison.sceneClear(site,p,rad,fields,3) and garrison.clearField(p,rs,ps) then
            p.sceneRad=rad;p.heading=(angle+garrison.siteRoll(site.id,300+index,360)*math.pi/180)%(2*math.pi)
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
                        if slot.tier<=garrison.sceneTier(site) and not slot.dead and not slot.failed and not slot.spawned and now>=(slot.retry or 0) and d<buildD then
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
                if slot.tier<=garrison.sceneTier(nearest) and not slot.dead and not slot.failed and not slot.spawned and now>=(slot.retry or 0) then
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

