-- DCS F10 marker polygons are layout requests, never purchase commands.
ground.deployZones={marks={},webIds={},retired={},revisions={},serial=0,reportAt=0}
function ground.zoneInside(vertices,p)
    local inside=false
    local j=#vertices
    for i,a in ipairs(vertices) do
        local b=vertices[j]
        if (a.z>p.z)~=(b.z>p.z) and p.x<(b.x-a.x)*(p.z-a.z)/(b.z-a.z)+a.x then inside=not inside end
        j=i
    end
    return inside
end
function ground.zonePolygon(marks,id)
    local v={}
    for _,m in pairs(marks) do
        if m.zone==id then
            if v[m.corner] then return nil end
            v[m.corner]=m
        end
    end
    local n=0;for _ in pairs(v) do n=n+1 end
    if n<3 then return nil end
    for i=1,n do if not v[i] then return nil end end
    -- Build the outside boundary from the actual positions, independent of
    -- marker numbering. Adding a fourth corner cannot cross the old edges.
    table.sort(v,function(a,b)return a.x<b.x or a.x==b.x and a.z<b.z end)
    local function cross(a,b,c) return (b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x) end
    for i=2,n do if distance(v[i-1],v[i])<1 then return nil end end
    local lower,upper={},{}
    local function add(h,p)
        while #h>=2 and cross(h[#h-1],h[#h],p)<=0 do h[#h]=nil end
        h[#h+1]=p
    end
    for i=1,n do add(lower,v[i]) end
    for i=n,1,-1 do add(upper,v[i]) end
    lower[#lower]=nil;upper[#upper]=nil
    for _,p in ipairs(upper) do lower[#lower+1]=p end
    if #lower<3 then return nil end
    local area=0
    for i,a in ipairs(lower) do local b=lower[i%#lower+1];area=area+a.x*b.z-b.x*a.z end
    if math.abs(area)<100 or math.abs(area)>40000000 then return nil end
    return lower
end
function ground.zoneSource(vertices)
    -- Existing FARP supply areas take precedence over a larger base polygon.
    for _,r in ipairs(ground.records) do
        if ground.recipes[r.recipe].staticFarp and ground.liveFarp(r.id) then
            local inside=true
            for _,p in ipairs(vertices) do if distance(p,r)>1000^2 then inside=false;break end end
            if inside then return 5000+r.id end
        end
    end
    local best
    for _,s in ipairs(territoryMap.sites) do
        if s.owner=="blue" then
            local inside=true
            for _,p in ipairs(vertices) do if not garrison.inside(s,p) then inside=false;break end end
            if inside and (not best or s.radius<best.radius or s.radius==best.radius and s.id<best.id) then best=s end
        end
    end
    return best and best.id or 0
end
function ground.zoneMarker(e)
    if not e or type(e.idx)~="number" then return end
    local state=ground.deployZones
    local old=state.marks[e.idx]
    if state.retired[e.idx] or (state.webIds[e.idx] and (e.id==E.S_EVENT_MARK_ADDED or not old)) then return end
    if e.id==E.S_EVENT_MARK_REMOVED then
        if old then state.webIds[e.idx]=nil;state.marks[e.idx]=nil;state.serial=state.serial+1;state.revisions[old.zone]=state.serial;state.reportAt=0 end
        return
    end
    if e.id~=E.S_EVENT_MARK_ADDED and e.id~=E.S_EVENT_MARK_CHANGE then return end
    local text=type(e.text)=="string" and e.text:lower():match("^%s*(.-)%s*$") or ""
    local zone,corner=text:match("^zone%s+(%d+)%s+marker%s+(%d+)$")
    if not zone then corner=text:match("^zone%s+marker%s+(%d+)$");zone=corner and "1" end
    if not zone and not old then return end
    if not ground.markerBlue(e) then return end
    if not ready or terminal then return end
    zone,corner=tonumber(zone),tonumber(corner)
    if old then state.marks[e.idx]=nil end
    if zone and zone>=1 and zone<=128 and corner and corner>=1 and corner<=16 and point(e.pos) and math.abs(e.pos.x)<=1000000 and math.abs(e.pos.z)<=1000000 then
        state.marks[e.idx]={zone=zone,corner=corner,x=math.floor(e.pos.x+0.5),z=math.floor(e.pos.z+0.5),y=0}
    end
    if not state.marks[e.idx] then state.webIds[e.idx]=nil end
    state.serial=state.serial+1;state.reportAt=0
    if old then state.revisions[old.zone]=state.serial end
    if zone and state.marks[e.idx] then state.revisions[zone]=state.serial end
    if zone then
        local v=ground.zonePolygon(state.marks,zone)
        ground.say(v and ("Deploy zone "..zone.." ready in Commander") or ("Deploy zone "..zone..": use at least three consecutive, distinct non-collinear markers"))
    end
end
world.addEventHandler({onEvent=function(_,e)
    local ok,err=pcall(ground.zoneMarker,e)
    if not ok then warn("deploy zone marker: "..tostring(err)) end
end})
function ground.publishZones(now)
    local state=ground.deployZones
    if now<state.reportAt then return end
    state.reportAt=now+5
    local rows={}
    state.reportSerial=(state.reportSerial or 0)+1
    local prefix=debugSession.." "..state.reportSerial
    for mid,remaining in pairs(state.retired) do
        pcall(trigger.action.removeMark,mid)
        state.retired[mid]=remaining>1 and remaining-1 or nil
    end
    -- Index once per report, including empty revisions for deleted outlines.
    local byZone={}
    for _,m in pairs(state.marks) do
        local bucket=byZone[m.zone] or {}
        bucket[#bucket+1]=m
        byZone[m.zone]=bucket
    end
    for id=1,128 do
        local points=byZone[id] or {}
        local v=ground.zonePolygon(points,id)
        local signature=""
        if v then
            local coords={}
            for _,p in ipairs(v) do coords[#coords+1]=p.x..":"..p.z end
            signature=table.concat(coords,":")

        end
        if state.revisions[id] then
            local hull={}
            table.sort(points,function(a,b)return a.corner<b.corner end)
            for i,m in ipairs(points) do points[i]=m.corner..":"..m.x..":"..m.z end
            for _,m in ipairs(v or {}) do hull[#hull+1]=m.x..":"..m.z end
            rows[#rows+1]=id
            log("deploy zone "..prefix.." "..id.." "..(v and ground.zoneSource(v) or 0).." "..state.revisions[id].." "..(#points>0 and table.concat(points,",") or "none").." "..(#hull>0 and table.concat(hull,",") or "none"))
        end
        -- Native F10 outline follows valid marker changes only.
        state.drawn=state.drawn or {}
        local prior=state.drawn[id]
        if not prior or prior.signature~=signature then
            for _,mid in ipairs(prior and prior.ids or {}) do
                pcall(trigger.action.removeMark,mid);state.retired[mid]=3
            end
            local ids={}
            for i,p in ipairs(v or {}) do
                state.nextMarkup=(state.nextMarkup or 900000)+1
                local mid=state.nextMarkup
                local ok,result=pcall(trigger.action.lineToAll,BLUE,mid,p,v[i%#v+1],{0.2,0.8,1,0.9},2,true,"")
                if ok and result~=false then ids[#ids+1]=mid end
            end
            state.drawn[id]={signature=(not v or #ids==#v) and signature or nil,ids=ids}
        end
    end
    log("deploy zones "..prefix.." "..(#rows>0 and table.concat(rows,",") or "none"))
end
function ground.retireZoneMarker(state,mid)
    state.retired[mid]=3
    state.marks[mid]=nil
    state.webIds[mid]=nil
    pcall(trigger.action.removeMark,mid)
end

function ground.editDeployZone(id,revision,points)
    local state=ground.deployZones
    if (state.revisions[id] or 0)~=revision then return false,"Zone changed in DCS; refresh and retry" end

    -- Keep the old markers live until all replacement markers exist.
    local staged={}
    for i,p in ipairs(points) do
        state.nextWebMark=(state.nextWebMark or 1500000)+1
        local mid=state.nextWebMark
        state.webIds[mid]=true
        staged[mid]={zone=id,corner=i,x=p.x,z=p.z,y=0}
        local ok,result=pcall(trigger.action.markToCoalition,mid,"zone "..id.." marker "..i,{x=p.x,y=0,z=p.z},BLUE,false,"")
        if not ok or result==false then
            for key in pairs(staged) do ground.retireZoneMarker(state,key) end
            return false,"DCS could not draw marker "..i..". Previous outline retained"
        end
    end
    local old={}
    for mid,m in pairs(state.marks) do if m.zone==id then old[#old+1]=mid end end
    for _,mid in ipairs(old) do ground.retireZoneMarker(state,mid) end
    for mid,m in pairs(staged) do state.marks[mid]=m end
    state.serial=state.serial+1;state.revisions[id]=state.serial;state.reportAt=0
    ground.publishZones(timer.getTime())
    return true,#points==0 and "Zone outline removed; equipment retained" or "Zone markers updated in DCS"
end
function ground.zoneFits(vertices,p,rad)
    for _,o in ipairs({{0,0},{1,0},{-1,0},{0,1},{0,-1},{0.71,0.71},{-0.71,0.71},{0.71,-0.71},{-0.71,-0.71}}) do
        if not ground.zoneInside(vertices,{x=p.x+o[1]*rad,z=p.z+o[2]*rad}) then return false end
    end
    return true
end
-- Plan against the same live positions used for the zone replacement.
-- Excluded from the player's order limit, included in native and save limits.
function ground.coverZone(b,vertices,site,zone,records,merge)
    local model=ground.recipes.ammo_truck.native
    local desc=Unit.getDescByName(model)
    if not desc or desc.category~=Unit.Category.GROUND_UNIT then return false,"M818 model unavailable" end
    local rad,context=footprint(desc,10),{fields={}}
    local occupied,targets,trucks={},{},{}
    local function include(r,p)
        local native=ground.recipes[r.recipe].native
        occupied[#occupied+1]={x=p.x,z=p.z,rad=footprint(Unit.getDescByName(native),10)}
        if native~=model then targets[#targets+1]=p
        elseif ground.zoneInside(vertices,p) then trucks[#trucks+1]=p end
    end
    for _,r in ipairs(merge and merge.records or {}) do
        include(r,merge.units[ground.name(r.id).." 1"].p)
    end
    for _,r in ipairs(records) do include(r,r) end
    local function cover(p)
        for i=#targets,1,-1 do
            if distance(p,targets[i])<=ground.ammoRange^2 then table.remove(targets,i) end
        end
    end
    for _,p in ipairs(trucks) do cover(p) end
    local function fits(p)
        for _,q in ipairs(occupied) do if distance(p,q)<(rad+q.rad+4)^2 then return false end end
        return ground.zoneFits(vertices,p,rad) and ground.sitePosition(b,p,desc,false,site,false,false,false,context)
    end
    while #targets>0 do
        if #ground.records+#records>=ground.buildLimit() then return false,"No construction slots for free ammunition support" end
        local anchor,best,score=targets[1],nil,0
        -- Prefer one shared truck. Only probe terrain for better candidates.
        for _,radius in ipairs({40,80,120,160,195,26}) do
            for j=0,15 do
                local a=j*math.pi/8
                local p={x=math.floor(anchor.x+radius*math.cos(a)+0.5),z=math.floor(anchor.z+radius*math.sin(a)+0.5)}
                local n=0
                for _,q in ipairs(targets) do if distance(p,q)<=ground.ammoRange^2 then n=n+1 end end
                if n>score and distance(p,anchor)<=ground.ammoRange^2 and fits(p) then best,score=p,n end
                if score==#targets then break end
            end
            if score==#targets then break end
        end
        if not best then return false,"No safe M818 position within range. Enlarge the zone or free some space." end
        local id=#ground.records+#records+1
        records[#records+1]={id=id,manualGroup=id,site=site,zone=zone,recipe="ammo_truck",
            alive=true,x=best.x,z=best.z,health=10000,heading=0}
        best.rad=rad;occupied[#occupied+1]=best
        cover(best)
    end
    return true
end
function ground.zonePlan(b,vertices,site,items)
    local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
    for _,p in ipairs(vertices) do
        minX,maxX=math.min(minX,p.x),math.max(maxX,p.x)
        minZ,maxZ=math.min(minZ,p.z),math.max(maxZ,p.z)
    end
    local context={fields={}}
    local placed,result={},{}
    for i,recipeId in ipairs(items) do
        local recipe=ground.recipes[recipeId]
        local desc=not recipe.staticFarp and Unit.getDescByName(recipe.native) or nil
        if not recipe.staticFarp and (not desc or desc.category~=Unit.Category.GROUND_UNIT) then return nil,"Game model unavailable: "..recipe.native end
        local rad=recipe.staticFarp and 80 or footprint(desc,10)
        local found
        for attempt=0,1023 do
            local k=(i*53+attempt*137)%1024
            local p={x=math.floor(minX+(maxX-minX)*((k%32)+0.5)/32+0.5),z=math.floor(minZ+(maxZ-minZ)*(math.floor(k/32)+0.5)/32+0.5)}
            local valid=ground.zoneFits(vertices,p,rad)
            if valid then
                for _,q in ipairs(placed) do if distance(p,q)<(rad+q.rad+4)^2 then valid=false;break end end
            end
            if valid then
                if site==0 and recipe.staticFarp then valid=ground.fieldFarpStock and ground.fieldFarpStock(p)>=250 and ground.remoteFarpPosition(b,p,rad,false,context,false)
                else valid=ground.sitePosition(b,p,desc,false,site,recipe.farpSupport,false,false,context) end
            end
            if valid then found=p;break end
        end
        if not found then return nil,"Zone has insufficient clear game terrain for "..recipe.native end
        found.rad=rad;placed[#placed+1]=found
        result[#result+1]={recipe=recipeId,x=found.x,z=found.z,heading=0}
    end
    return result
end
function ground.zoneDeploy(b,q)
    local state=ground.deployZones
    local v=ground.zonePolygon(state.marks,q.zone)
    if not v or state.revisions[q.zone]~=q.zoneRevision or ground.zoneSource(v)~=q.zoneSite then
        debugAck(q.request,"rejected","Deploy zone changed; refresh Commander");return false
    end
    local site=q.zoneSite
    local farp=#q.zoneItems==1 and ground.recipes[q.zoneItems[1]].staticFarp
    if site==0 and not farp then debugAck(q.request,"rejected","Deploy zone must be inside a friendly location");return false end
    if site~=0 and site<5000 and territoryCapture.byId[site].owner~="blue" then debugAck(q.request,"rejected","Location is no longer friendly");return false end
    local cost=0
    for _,id in ipairs(q.zoneItems) do
        local recipe=ground.recipes[id]
        if (recipe.staticFarp or recipe.fireSupport) and #q.zoneItems~=1 then
            debugAck(q.request,"rejected","FARP or dedicated fire-support equipment requires a single-unit order");return false
        end
        if recipe.staticFarp and site~=0 and site~=ground.hq then
            debugAck(q.request,"rejected","FARP foundation must use HQ or a field supply cache");return false
        end
        if recipe.farpSupport and site<5000 then debugAck(q.request,"rejected","FARP service equipment requires a FARP zone");return false end
        cost=cost+recipe.points
    end
    if #ground.records+#q.zoneItems>ground.buildLimit() or site~=0 and ground.siteAvailable(site)<cost then
        debugAck(q.request,"rejected","Insufficient supplies or construction slots");return false
    end
    local items,why=ground.zonePlan(b,v,site,q.zoneItems)
    if not items then debugAck(q.request,"rejected",why);return false end
    if site==0 and farp then
        return ground.manualDeploy(b,{site=0,items=items,request=q.request})
    end
    return ground.manualDeploy(b,{actualSite=site,site=site>=5000 and site-5000 or 0,deployZone=q.zone,vertices=v,items=items,request=q.request})
end
