-- Shared game ground, terrain and ownership mechanics.
Fleet.ground={}
function Fleet.ground.movementRoute(p,q,speed,roads)
    local points={}
    local function add(x,z,action)
        points[#points+1]={x=x,y=z,alt=land.getHeight({x=x,y=z}),speed=speed,type="Turning Point",
            action=action,task={id="ComboTask",params={tasks={}}}}
    end
    add(p.x,p.z,"Off Road")
    if roads and distance(p,q)>1000^2 and land.getClosestPointOnRoads then
        local a,x,z=pcall(land.getClosestPointOnRoads,"roads",p.x,p.z)
        local c,y,w=pcall(land.getClosestPointOnRoads,"roads",q.x,q.z)
        if a and c and finite(x) and finite(z) and finite(y) and finite(w) and
            (x-y)^2+(z-w)^2>100^2 and (x-p.x)^2+(z-p.z)^2<1500^2 and (y-q.x)^2+(w-q.z)^2<1500^2 then
            add(x,z,"On Road");add(y,w,"On Road")
        end
    end
    add(q.x,q.z,"Off Road")
    return points
end
function Fleet.ground.spawn(nation,name,units,p,destination,speed)
    local ok,g=pcall(function()
        assert(type(name)=="string" and #name>0 and #units>0 and point(p) and finite(p.y),"invalid ground group")
        local existing=Group.getByName(name)
        assert(not existing or not existing:isExist(),"ground group name exists")
        local seen={}
        for _,u in ipairs(units) do
            local existingUnit=Unit.getByName(u.name)
            assert(type(u.name)=="string" and not seen[u.name] and (not existingUnit or not existingUnit:isExist()),"ground unit name exists")
            seen[u.name]=true
            local d=Unit.getDescByName(u.type)
            assert(d and d.category==Unit.Category.GROUND_UNIT and finite(u.x) and finite(u.y),"invalid ground unit")
        end
        local function waypoint(q,v)
            return {x=q.x,y=q.z,alt=q.y,alt_type="BARO",speed=v,type="Turning Point",action="Off Road",
                task={id="ComboTask",params={tasks={}}}}
        end
        local route={waypoint(p,0)}
        if destination then
            assert(point(destination) and finite(destination.y) and finite(speed) and speed>0 and speed<=15,"invalid ground route")
            route={waypoint(p,speed),waypoint(destination,speed)}
        end
        return coalition.addGroup(nation,Group.Category.GROUND,{
            name=name,task="Ground Nothing",visible=true,hidden=false,units=units,route={points=route}})
    end)
    return ok,g
end
function Fleet.ground.verify(name,expected,side)
    local ok,g,why=pcall(function()
        local group=Group.getByName(name)
        if not group or not group:isExist() then return nil,"group absent" end
        local seen={}
        for _,u in pairs(group:getUnits() or {}) do
            if u:isExist() then
                local n=u:getName()
                if not expected[n] or seen[n] or u:getTypeName()~=expected[n] or u:getCoalition()~=side then return nil,"identity mismatch" end
                seen[n]=true
            end
        end
        for n in pairs(expected) do if not seen[n] then return nil,"unit absent" end end
        return group
    end)
    if ok then return g,why end
    return nil,tostring(g)
end
Fleet.placement={}
function Fleet.placement.field(b,context)
    local cached=context and context.fields[b]
    if cached then return cached.rs,cached.ps end
    local ok,rs,ps=pcall(function()return b:getRunways(),b:getParking(false)end)
    if not ok or type(rs)~="table" or not next(rs) or type(ps)~="table" or not next(ps) then return nil end
    for _,r in pairs(rs) do
        if not point(r.position) or not finite(r.course) or not finite(r.length) or not finite(r.width) or r.length<=0 or r.width<=0 then return nil end
    end
    if context then context.fields[b]={rs=rs,ps=ps} end
    return rs,ps
end
function Fleet.placement.fields(p,radius,context)
    local fields={}
    local bases=context and context.bases
    if not bases then
        local ok,result=pcall(world.getAirbases)
        if not ok or type(result)~="table" then return nil end
        bases=result
        if context then context.bases=bases end
    end
    for _,b in pairs(bases) do
        if b:isExist() and distance(p,b:getPoint())<radius^2 and b:getDesc().category==Airbase.Category.AIRDROME then
            local rs,ps=Fleet.placement.field(b,context)
            if not rs then return nil end
            fields[#fields+1]={rs=rs,ps=ps}
        end
    end
    return fields
end
function Fleet.placement.clearField(p,rs,ps)
    for _,r in pairs(rs) do
        local dx,dz=p.x-r.position.x,p.z-r.position.z
        local c,s=math.cos(-r.course),math.sin(-r.course)
        if math.abs(dx*c+dz*s)<r.length/2+150 and math.abs(dz*c-dx*s)<r.width/2+150 then return false end
    end
    for _,r in pairs(ps) do
        if r.vTerminalPos and distance(p,r.vTerminalPos)<100^2 then return false end
    end
    return true
end
function Fleet.placement.terrain(p,slope,restore,fields)
    if not point(p) or math.abs(p.x)>1000000 or math.abs(p.z)>1000000 or not fields then return false end
    local surface=land.getSurfaceType({x=p.x,y=p.z})
    if surface~=1 and not (restore and surface==4) then return false end
    for _,f in ipairs(fields) do if not Fleet.placement.clearField(p,f.rs,f.ps) then return false end end
    p.y=land.getHeight({x=p.x,y=p.z})
    if not finite(p.y) then return false end
    for _,o in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
        local y=land.getHeight({x=p.x+o[1],y=p.z+o[2]})
        if not finite(y) or math.abs(y-p.y)>slope then return false end
    end
    return true
end
Fleet.territory={}
function Fleet.territory.uncontested(site,friendly,hostile,inside)
    local present=false
    for _,p in ipairs(friendly) do if inside(site,p) then present=true;break end end
    if not present then return false end
    for _,p in ipairs(hostile) do if inside(site,p) then return false end end
    return true
end
function Fleet.territory.hold(holds,id,eligible,now,seconds)
    if not eligible then holds[id]=nil;return false end
    local h=holds[id]
    if not h or now-h.last>7 then h={since=now};holds[id]=h end
    h.last=now
    return now-h.since>=seconds
end

