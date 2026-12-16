-- Crossfire's identifiers are Lua field names, not necessarily DCS names.
function territoryCapture.resolveAirbase(s)
    local expected=garrison.airbases[s.id] or (s.name=="RAYAK" and "Rayak")
    if not expected then return nil end
    local direct=Airbase.getByName(expected)
    if direct then return direct end
    local function normalize(name)
        return name:lower():gsub("[^%w]","")
    end
    local key=normalize(expected)
    local matches,near={},{}
    for _,b in pairs(world.getAirbases() or {}) do
        local ok,name,p,category=pcall(function()return b:getName(),b:getPoint(),b:getDesc().category end)
        if ok and category==Airbase.Category.AIRDROME and type(name)=="string" and point(p) and distance(p,s)<=math.max(s.radius or 3000,3000)^2 then
            near[#near+1]=b
            if normalize(name)==key or normalize(name)==normalize(s.name) then matches[#matches+1]=b end
        end
    end
    local b=#matches==1 and matches[1] or (#matches==0 and #near==1 and near[1] or nil)
    if b then
        local name=b:getName()
        -- Reject aliasing another campaign airfield.
        for id,other in pairs(garrison.airbases) do
            if id~=s.id and other==name then return nil end
        end
        garrison.airbases[s.id]=name
        log("airbase resolved "..s.id.." "..expected.." -> "..name)
    end
    return b
end
function territoryCapture.native(s,side)
    if s.kind~="airbase" then return true end
    local b=territoryCapture.resolveAirbase(s)
    if not b then return false,"native airfield name unresolved" end
    b:autoCapture(false)
    if b:getCoalition()~=side then b:setCoalition(side) end
    if b:getCoalition()~=side then return false,"native coalition readback mismatch" end
    return true
end
function territoryCapture.syncNative(now,startup)
    local attempts=territoryCapture.startupAttempts
    for pass=1,(startup and 2 or 1) do
        for _,s in ipairs(territoryMap.sites) do
            if s.kind=="airbase" and s.openingOwner=="red" and not territoryCapture.nativeReady[s.id] and now>=(territoryCapture.retry[s.id] or 0) and
                (not startup or (pass==1 and not attempts[s.id]) or (pass==2 and s.owner=="blue")) then
                local side=s.owner=="blue" and BLUE or s.owner=="red" and coalition.side.RED or coalition.side.NEUTRAL
                local ok,verified,why=pcall(territoryCapture.native,s,side)
                if attempts then attempts[s.id]=true end
                if ok and verified then territoryCapture.nativeReady[s.id]=true
                else
                    territoryCapture.retry[s.id]=now+60
                    warn("airbase ownership sync deferred "..s.name..": "..tostring(ok and why or verified))
                end
                return true
            end
        end
    end
    return false
end


-- Simulator airfield footprint: an oriented rectangle around all usable
-- runway extents and parking terminals, padded for nearby apron/taxi space.
-- The catalogue is a fallback when the native geometry is incomplete.
function territoryMap.airbaseBounds(site,rs,ps)
    if type(rs)~="table" or type(ps)~="table" or not next(rs) or not next(ps) then return nil end
    local longest,points=nil,{}
    for _,r in pairs(rs) do
        if not point(r.position) or not finite(r.course) or not finite(r.length) or not finite(r.width)
            or r.length<=0 or r.length>10000 or r.width<=0 or r.width>1000 or distance(site,r.position)>12000^2 then return nil end
        if not longest or r.length>longest.length then longest=r end
        local c,d=math.cos(-r.course),math.sin(-r.course)
        for _,a in ipairs({-1,1}) do for _,b in ipairs({-1,1}) do
            points[#points+1]={x=r.position.x+a*c*r.length/2-b*d*r.width/2,z=r.position.z+a*d*r.length/2+b*c*r.width/2}
        end end
    end
    local parks=0
    for _,p in pairs(ps) do
        if point(p.vTerminalPos) and distance(site,p.vTerminalPos)<=12000^2 then
            points[#points+1]=p.vTerminalPos;parks=parks+1
        end
    end
    if parks==0 or not longest then return nil end
    local c,d=math.cos(-longest.course),math.sin(-longest.course)
    local lo,hi,left,right=math.huge,-math.huge,math.huge,-math.huge
    for _,p in ipairs(points) do
        local a,b=p.x*c+p.z*d,-p.x*d+p.z*c
        lo,hi,left,right=math.min(lo,a),math.max(hi,a),math.min(left,b),math.max(right,b)
    end
    if hi-lo>15000 or right-left>15000 then return nil end
    lo,hi,left,right=lo-250,hi+250,left-250,right+250
    local function world(a,b)
        return {x=math.floor(a*c-b*d+0.5),y=0,z=math.floor(a*d+b*c+0.5)}
    end
    local center=world((lo+hi)/2,(left+right)/2)
    local vertices={world(lo,left),world(hi,left),world(hi,right),world(lo,right)}
    local radius=0
    for _,v in ipairs(vertices) do radius=math.max(radius,math.sqrt(distance(center,v))) end
    return {x=center.x,z=center.z,radius=math.ceil(radius),vertices=vertices}
end
function territoryMap.prepareAirbases()
    territoryMap.layouts={}
    for _,site in ipairs(territoryMap.sites) do
        if site.kind=="airbase" then
            local ok,bounds=pcall(function()
                local b=territoryCapture.resolveAirbase(site)
                if b then
                    local rs,ps=b:getRunways(),b:getParking(false)
                    local rows={}
                    for _,r in pairs(rs or {}) do
                        if point(r.position) and finite(r.course) and finite(r.length) and finite(r.width) and r.length>0 and r.length<=10000 and r.width>0 and r.width<=1000 then
                            rows[#rows+1]=table.concat({"r",math.floor(r.position.x+0.5),math.floor(r.position.z+0.5),math.floor(-r.course*1000+0.5),math.floor(r.length+0.5),math.floor(r.width+0.5)},":")
                        end
                    end
                    for _,p in pairs(ps or {}) do
                        if #rows>=300 then break end
                        if point(p.vTerminalPos) then rows[#rows+1]=table.concat({"p",math.floor(p.vTerminalPos.x+0.5),math.floor(p.vTerminalPos.z+0.5)},":") end
                    end
                    if #rows>0 then territoryMap.layouts[site.id]=table.concat(rows,"|") end
                    return territoryMap.airbaseBounds(site,rs,ps)
                end
            end)
            if ok and bounds then
                site.x,site.z,site.radius,site.vertices=bounds.x,bounds.z,bounds.radius,bounds.vertices
                site.nativeBounds=true
            else warn("airbase bounds fallback "..site.name) end
        end
    end
    territoryMap.boundsNext=0
end
function territoryMap.publishBounds(now)
    if not territoryMap.started or now<(territoryMap.boundsNext or 0) then return end
    territoryMap.boundsNext=now+60
    local wire={}
    for _,site in ipairs(territoryMap.sites) do
        if site.nativeBounds then
            local r={site.id,site.x,site.z,site.radius}
            for _,p in ipairs(site.vertices) do r[#r+1]=p.x;r[#r+1]=p.z end
            wire[#wire+1]=table.concat(r,":")
        end
    end
    log("airbase bounds "..debugSession.." "..(#wire>0 and table.concat(wire,"|") or "none"))
    for id,layout in pairs(territoryMap.layouts or {}) do log("airbase layout "..debugSession.." "..id.." "..layout) end
end
