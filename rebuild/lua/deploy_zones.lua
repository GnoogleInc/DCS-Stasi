-- DCS F10 marker polygons are layout requests, never purchase commands.
ground.deployZones={marks={},revisions={},serial=0,reportAt=0}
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
    local function cross(a,b,c) return (b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x) end
    local function intersects(a,b,c,d)
        if math.max(a.x,b.x)<math.min(c.x,d.x) or math.max(c.x,d.x)<math.min(a.x,b.x) or
            math.max(a.z,b.z)<math.min(c.z,d.z) or math.max(c.z,d.z)<math.min(a.z,b.z) then return false end
        return cross(a,b,c)*cross(a,b,d)<=0 and cross(c,d,a)*cross(c,d,b)<=0
    end
    local area=0
    for i=1,n do
        local a,b=v[i],v[i%n+1]
        if distance(a,b)<1 then return nil end
        area=area+a.x*b.z-b.x*a.z
        for j=i+1,n do
            if j~=i+1 and not (i==1 and j==n) and intersects(a,b,v[j],v[j%n+1]) then return nil end
        end
    end
    if math.abs(area)<100 or math.abs(area)>40000000 then return nil end
    return v
end
function ground.zoneSource(vertices)
    -- Existing FARP supply areas take precedence over a larger base polygon.
    for _,r in ipairs(ground.records) do
        if ground.recipes[r.recipe].staticFarp and ground.liveFarp(r.id) then
            local inside=true
            for _,p in ipairs(vertices) do if distance(p,r)>1000^2 then inside=false;break end end
            if inside then return 1000+r.id end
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
    if e.id==E.S_EVENT_MARK_REMOVED then
        if old then state.marks[e.idx]=nil;state.serial=state.serial+1;state.revisions[old.zone]=state.serial;state.reportAt=0 end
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
    if zone and zone>=1 and zone<=32 and corner and corner>=1 and corner<=16 and point(e.pos) and math.abs(e.pos.x)<=1000000 and math.abs(e.pos.z)<=1000000 then
        state.marks[e.idx]={zone=zone,corner=corner,x=math.floor(e.pos.x+0.5),z=math.floor(e.pos.z+0.5),y=0}
    end
    state.serial=state.serial+1;state.reportAt=0
    if old then state.revisions[old.zone]=state.serial end
    if zone and state.marks[e.idx] then state.revisions[zone]=state.serial end
    if zone then
        local v=ground.zonePolygon(state.marks,zone)
        ground.say(v and ("Deploy zone "..zone.." ready in Commander") or ("Deploy zone "..zone..": use at least three consecutive, non-crossing marker corners"))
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
    for id=1,32 do
        local v=ground.zonePolygon(state.marks,id)
        if v then
            local coords={}
            for _,p in ipairs(v) do coords[#coords+1]=p.x..":"..p.z end
            rows[#rows+1]=id..":"..ground.zoneSource(v)..":"..state.revisions[id]..":"..table.concat(coords,":")
        end
        -- Native F10 outline follows valid marker changes only.
        state.drawn=state.drawn or {}
        local signature=v and rows[#rows] or ""
        local prior=state.drawn[id]
        if not prior or prior.signature~=signature then
            for _,mid in ipairs(prior and prior.ids or {}) do pcall(trigger.action.removeMark,mid) end
            local ids={}
            for i,p in ipairs(v or {}) do
                local mid=870000+id*20+i
                local ok=pcall(trigger.action.lineToAll,BLUE,mid,p,v[i%#v+1],{0.2,0.8,1,0.9},2,true,"")
                if ok then ids[#ids+1]=mid end
            end
            state.drawn[id]={signature=signature,ids=ids}
        end
    end
    log("deploy zones "..debugSession.." "..(#rows>0 and table.concat(rows,"|") or "none"))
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
            local valid=true
            for _,o in ipairs({{0,0},{1,0},{-1,0},{0,1},{0,-1},{0.71,0.71},{-0.71,0.71},{0.71,-0.71},{-0.71,-0.71}}) do
                if not ground.zoneInside(vertices,{x=p.x+o[1]*rad,z=p.z+o[2]*rad}) then valid=false;break end
            end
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
    if site~=0 and site<1000 and territoryCapture.byId[site].owner~="blue" then debugAck(q.request,"rejected","Location is no longer friendly");return false end
    local cost,category=0,nil
    for _,id in ipairs(q.zoneItems) do
        local recipe=ground.recipes[id]
        if (recipe.staticFarp or recipe.fireSupport) and #q.zoneItems~=1 then
            debugAck(q.request,"rejected","FARP or dedicated fire-support equipment requires a single-unit order");return false
        end
        if recipe.staticFarp and site~=0 and site~=ground.hq then
            debugAck(q.request,"rejected","FARP foundation must use HQ or a field supply cache");return false
        end
        if recipe.farpSupport and site<1000 then debugAck(q.request,"rejected","FARP service equipment requires a FARP zone");return false end
        local defence=recipe.airDefence==true
        if category~=nil and category~=defence then debugAck(q.request,"rejected","Use separate air-defence and ordinary equipment orders");return false end
        category=defence;cost=cost+recipe.points
    end
    if #ground.records+#q.zoneItems>ground.limit or site~=0 and ground.siteAvailable(site)<cost then
        debugAck(q.request,"rejected","Insufficient supplies or construction slots");return false
    end
    local items,why=ground.zonePlan(b,v,site,q.zoneItems)
    if not items then debugAck(q.request,"rejected",why);return false end
    if site==0 and farp then
        return ground.manualDeploy(b,{site=0,items=items,request=q.request})
    end
    return ground.manualDeploy(b,{actualSite=site,site=site>=1000 and site-1000 or 0,items=items,request=q.request})
end
