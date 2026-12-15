-- Stasi internal supply cargo. CTLD-style radio controls using native DCS
-- internal-cargo mass; not an imported CTLD library or physical crate.
local transport={records={},menus={},active={},limit=512,capacity=2000,carriers=__CARRIERS__,amounts=__AMOUNTS__,unitCargo=__UNIT_CARGO__,unitCaps=__UNIT_CAPS__}
function transport.split(raw)
    local a,b=raw:match("^([^~]+)~([^~]+)$")
    if a then return a,b end
    if raw:find("~",1,true) then return nil,nil end
    return raw,"none"
end
function transport.debit(records)
    local total=0
    for _,r in ipairs(records) do if r.state~="u" then total=total+r.amount end end
    return total
end
ground.transportDebit=function()return transport.debit(transport.records)end
function transport.parse(raw,records,credit)
    if raw=="none" then raw="" end
    if type(raw)~="string" or #raw>24000 or raw:sub(1,1)=="|" or raw:sub(-1)=="|" or raw:find("||",1,true) then return nil end
    local rows,stock,funded,fields,claimed={},{},{},{},{}
    for item in raw:gmatch("[^|]+") do
        local i,n,state,d,recipe=item:match("^(%d+):(%d+):([lxu]):(%d+):([%w_]+)$")
        if recipe then
            i,n,d=tonumber(i),tonumber(n),tonumber(d)
            if i~=#rows+1 or i>transport.limit or not transport.unitCargo[recipe] then return nil end
            local package=ground.packages[ground.build[recipe]]
            if not package or n~=ground.recipes[package[1]].points then return nil end
            if state=="u" then
                if d<1 or d+#package-1>#records then return nil end
                for j,k in ipairs(package) do
                    local id=d+j-1
                    if claimed[id] or records[id].recipe~=k or records[id].site~=ground.hq then return nil end
                    claimed[id]=true
                end
            elseif d~=0 then return nil end
            rows[i]={id=i,amount=n,state=state=="l" and "x" or state,destination=d,recipe=recipe}
        else
        local i,n,state,d,x,z=item:match("^(%d+):(%d+):([fb]):(%d+):(-?%d+):(-?%d+)$")
        if not i then i,n,state,d=item:match("^(%d+):(%d+):([ldx]):(%d+)$") end
        i,n,d,x,z=tonumber(i),tonumber(n),tonumber(d),tonumber(x),tonumber(z)
        if not i or i~=#rows+1 or i>transport.limit or not transport.amounts[n] then return nil end
        if state=="f" or state=="b" then
            if not x or not z or math.abs(x)>1000000 or math.abs(z)>1000000 then return nil end
        end
        if state=="f" then
            if d~=0 then return nil end
            local k=x..":"..z;fields[k]=(fields[k] or 0)+n
            if fields[k]>2250 then return nil end
        elseif state=="d" or state=="b" then
            local base=records[d]
            if not base or not ground.recipes[base.recipe].staticFarp then return nil end
            if state=="b" then
                if base.recipe~="farp_field" or distance(base,{x=x,z=z})>150^2 then return nil end
                funded[d]=(funded[d] or 0)+n
            end
            stock[d]=(stock[d] or 0)+n
        elseif d~=0 then return nil end
        rows[i]={id=i,amount=n,state=state=="l" and "x" or state,destination=d,x=x,z=z}
        end
    end
    for _,r in ipairs(records) do
        if ground.recipes[r.recipe].staticFarp then
            local cost=r.recipe=="farp_field" and 250 or 0
            local remaining=(stock[r.id] or 0)-cost-ground.localSpent(records,r.id)
            if (funded[r.id] or 0)<cost or remaining<0 or remaining>transport.capacity then return nil end
        end
    end
    if ground.cost(records)+transport.debit(rows)>credit then return nil end
    return rows
end
function transport.snapshot()
    local parts={}
    for i,r in ipairs(transport.records) do parts[i]=table.concat({r.id,r.amount,r.state,r.destination},":")..(r.recipe and ":"..r.recipe or (r.state=="f" or r.state=="b") and (":"..r.x..":"..r.z) or "") end
    return #parts>0 and table.concat(parts,"|") or "none"
end
function transport.stock(id)
    local base=ground.records[id]
    local total=(base and base.recipe=="farp_field" and -250 or 0)-ground.localSpent(ground.records,id)
    for _,r in ipairs(transport.records) do
        if (r.state=="d" or r.state=="b") and r.destination==id then total=total+r.amount end
    end
    return total
end
ground.localStock=transport.stock
function transport.message(gid,message)
    pcall(trigger.action.outTextForGroup,gid,"Stasi cargo | "..message,12)
end
function transport.resolve(args)
    if not ready or terminal or ground.blocked then return nil end
    local u=Unit.getByName(args.name)
    if not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or key(u)~=args.key or not transport.carriers[u:getTypeName()] then return nil end
    local owned=active[args.key]
    if not owned or owned.state~="occupied" or owned.kind~=u:getTypeName() then return nil end
    local g=u:getGroup()
    if not g or g:getID()~=args.gid then return nil end
    for _,p in pairs(coalition.getPlayers(BLUE) or {}) do if key(p)==args.key then return u end end
end
function transport.stationary(u)
    if u:inAir() then return false end
    local v=u:getVelocity()
    return v and v.x*v.x+v.y*v.y+v.z*v.z<=1
end
function transport.massKg(u,kg)
    if not trigger.action.setUnitInternalCargo then return false end
    local ok,result=pcall(trigger.action.setUnitInternalCargo,u:getName(),kg)
    return ok and result~=false
end
function transport.mass(u,n) return transport.massKg(u,n*5) end
function transport.cargoLabel(r)
    return r.recipe and (transport.unitCargo[r.recipe].label.." ("..transport.unitCargo[r.recipe].mass.." kg)") or (r.amount.." points ("..(r.amount * 5) .. " kg)")
end
-- Only invoked by the serialized construction queue, after re-resolving
-- the aircraft identity and its current landing position.
function ground.unloadUnitCargo(b,q)
    local args=q.unitCargo
    local u=transport.resolve(args)
    local r=transport.active[args.key]
    if not u or not r or r.id~=q.cargoId or not r.recipe or not transport.stationary(u) then
        if r and r.id==q.cargoId then r.queued=nil end
        transport.message(args.gid,"Unload cancelled: land and stop with the original cargo");return false
    end
    r.queued=nil
    local package=ground.packages[ground.build[r.recipe]]
    if #ground.records+#package>ground.limit then transport.message(args.gid,"Ground record limit reached");return false end
    local p=u:getPoint()
    local records,why=ground.planPositions(b,{x=p.x,z=p.z,radius=140,spacing=20},ground.hq,package,true)
    if not records then transport.message(args.gid,"Unload refused: "..tostring(why));return false end
    if not transport.massKg(u,0) then transport.message(args.gid,"Native unloading unavailable");return false end
    local ok,spawned,reason=pcall(ground.spawn,b,records,false,true)
    if not ok or not spawned then
        if not ok or ground.blocked then
            ground.blocked=true;r.state="x";transport.active[args.key]=nil;checkpointRequested=true
            transport.message(args.gid,"Native placement uncertain; cargo held as lost, construction paused")
        elseif not transport.massKg(u,transport.unitCargo[r.recipe].mass) then
            r.state="x";transport.active[args.key]=nil;checkpointRequested=true
            transport.message(args.gid,"Cargo mass restoration failed; cargo lost")
        else transport.message(args.gid,"Unload refused: "..tostring(reason).."; cargo retained") end
        return true
    end
    for _,rec in ipairs(records) do ground.records[#ground.records+1]=rec end
    r.state="u";r.destination=records[1].id;transport.active[args.key]=nil;checkpointRequested=true
    transport.message(args.gid,"Deployed "..transport.cargoLabel(r).." | ground group #"..r.destination.." | already paid at loading")
    return true
end
function transport.command(args)
    local ok,err=pcall(function()
        local u=transport.resolve(args)
        if not u then transport.message(args.gid,"Aircraft unavailable or unclaimed");return end
        local cargo=transport.active[args.key]
        if args.action=="status" then
            transport.message(args.gid,cargo and (transport.cargoLabel(cargo).." loaded") or "No Stasi cargo");return
        end
        if args.action=="stock" then
            transport.message(args.gid,"HQ supply points available: "..math.max(0,ground.available()));return
        end
        if not transport.stationary(u) then transport.message(args.gid,"Land and stop before handling supplies");return end
        local p=u:getPoint()
        if args.action=="load_unit" then
            local spec=transport.unitCargo[args.recipe]
            local cap=transport.unitCaps[u:getTypeName()] or 0
            if not spec or spec.mass>cap then transport.message(args.gid,"Aircraft cargo capacity exceeded");return end
            local b=base()
            if not b or distance(p,b:getPoint())>ground.radius^2 then transport.message(args.gid,"Load at Rayak");return end
            if cargo then transport.message(args.gid,"Unload your current cargo first");return end
            local package=ground.packages[ground.build[args.recipe]]
            local amount=ground.recipes[package[1]].points
            if #transport.records>=transport.limit or ground.available()<amount or #ground.records+#package>ground.limit then
                transport.message(args.gid,"Insufficient supplies or record capacity");return
            end
            for _,k in ipairs(package) do
                local desc=Unit.getDescByName(ground.recipes[k].native)
                if not desc or desc.category~=Unit.Category.GROUND_UNIT then transport.message(args.gid,"Native ground model unavailable");return end
            end
            if not transport.massKg(u,spec.mass) then transport.message(args.gid,"Native cargo mass unavailable");return end
            local r={id=#transport.records+1,amount=amount,state="l",destination=0,recipe=args.recipe,name=args.name,key=args.key}
            transport.records[r.id]=r;transport.active[args.key]=r;checkpointRequested=true
            transport.message(args.gid,"Loaded "..transport.cargoLabel(r).." | "..amount.." supplies debited")
        elseif args.action=="unload_unit" then
            if not cargo or not cargo.recipe then transport.message(args.gid,"No infantry or vehicle aboard");return end
            if cargo.queued then transport.message(args.gid,"Unload already queued");return end
            if #ground.queue>=8 then transport.message(args.gid,"Construction queue full; retry");return end
            cargo.queued=true
            ground.queue[#ground.queue+1]={unitCargo=args,cargoId=cargo.id}
            transport.message(args.gid,"Unload queued for safe mission tick")
        elseif args.action=="load" then
            local allowed=false
            for _,n in ipairs(transport.carriers[u:getTypeName()] or {}) do if n==args.amount then allowed=true end end
            if not allowed then return end
            local b=base()
            if not b or distance(p,b:getPoint())>ground.radius^2 then transport.message(args.gid,"Load at Rayak");return end
            if cargo then transport.message(args.gid,"Unload your current cargo first");return end
            if #transport.records>=transport.limit or ground.available()<args.amount then
                transport.message(args.gid,"Insufficient verified supply stock or transport limit");return
            end
            if not transport.mass(u,args.amount) then transport.message(args.gid,"Native cargo mass unavailable");return end
            local r={id=#transport.records+1,amount=args.amount,state="l",destination=0,name=args.name,key=args.key}
            transport.records[r.id]=r;transport.active[args.key]=r;checkpointRequested=true
            transport.message(args.gid,"Loaded "..r.amount.." points ("..(r.amount * 5) .. " kg); HQ debited")
        elseif args.action=="field" then
            if cargo and cargo.recipe then transport.message(args.gid,"Use Unload infantry / vehicle");return end
            if not cargo then transport.message(args.gid,"No supplies aboard");return end
            local b=base()
            if not b or not point(p) or land.getSurfaceType({x=p.x,y=p.z})~=1 then transport.message(args.gid,"Field deposit requires suitable unoccupied land nearby");return end
            local x,z=math.floor(p.x+0.5),math.floor(p.z+0.5)
            -- Deposit beside the aircraft, not under it. Candidate is checked separately.
            local found=false
            for _,o in ipairs({{35,0},{-35,0},{0,35},{0,-35}}) do
                local q={x=x+o[1],y=0,z=z+o[2]}
                if ground.remoteFarpPosition(b,q,10) then x,z=q.x,q.z;found=true;break end
            end
            if not found then transport.message(args.gid,"No clear deposit position");return end
            local total=0
            for _,r in ipairs(transport.records) do
                if r.state=="f" and distance({x=x,z=z},r)<=100^2 then x,z=r.x,r.z;break end
            end
            for _,r in ipairs(transport.records) do if r.state=="f" and r.x==x and r.z==z then total=total+r.amount end end
            if total+cargo.amount>2250 then transport.message(args.gid,"Field cache capacity reached");return end
            if not transport.mass(u,0) then transport.message(args.gid,"Native unloading unavailable");return end
            cargo.state="f";cargo.x=x;cargo.z=z;transport.active[args.key]=nil;checkpointRequested=true
            transport.message(args.gid,"Field deposit: "..(total+cargo.amount).." points at "..x..", "..z.."; deploy farp within 150 m when funded")
        elseif args.action=="unload" then
            if cargo and cargo.recipe then transport.message(args.gid,"Use Unload infantry / vehicle");return end
            if not cargo then transport.message(args.gid,"No supplies aboard");return end
            local best,dist=nil,150^2
            for _,r in ipairs(ground.records) do
                if ground.recipes[r.recipe].staticFarp and r.alive and r.spawned and not r.missingFarp then
                    local a=Airbase.getByName(ground.farpName(r.id))
                    local d=distance(p,r)
                    if a and a:isExist() and a:getCoalition()==BLUE and d<=dist and transport.stock(r.id)+cargo.amount<=transport.capacity then best=r;dist=d end
                end
            end
            if not best then transport.message(args.gid,"Land at a registered friendly FARP with free storage");return end
            if not transport.mass(u,0) then transport.message(args.gid,"Native unloading unavailable");return end
            cargo.state="d";cargo.destination=best.id;transport.active[args.key]=nil;checkpointRequested=true
            transport.message(args.gid,"Delivered "..cargo.amount.." points to FARP "..best.id)
        end
    end)
    if not ok then warn("Supply cargo command failed: "..tostring(err)) end
end
function transport.poll(b,now)
    if now<(transport.nextPoll or 0) then return end
    transport.nextPoll=now+5
    local ok,err=pcall(function()
        local seen={}
        for _,u in pairs(coalition.getPlayers(BLUE) or {}) do
            local k=key(u)
            if transport.carriers[u:getTypeName()] and active[k] and active[k].state=="occupied" then
                local g=u:getGroup()
                if g then
                    local gid=g:getID()
                    seen[k]=true
                    local old=transport.menus[k]
                    if old and (old.gid~=gid or old.name~=u:getName()) then
                        pcall(missionCommands.removeItemForGroup,old.gid,old.path)
                        transport.menus[k]=nil
                    end
                    if not transport.menus[k] then
                        local path=missionCommands.addSubMenuForGroup(gid,"CTLD - Stasi supplies")
                        if not path then error("Supply menu registration failed") end
                        transport.menus[k]={gid=gid,path=path,name=u:getName()}
                        for _,n in ipairs(transport.carriers[u:getTypeName()]) do
                            missionCommands.addCommandForGroup(gid,"Load "..n.." supply points",path,transport.command,{name=u:getName(),key=k,gid=gid,action="load",amount=n})
                        end
                        local unitMenu=missionCommands.addSubMenuForGroup(gid,"Load infantry / vehicle",path)
                        local cap=transport.unitCaps[u:getTypeName()] or 0
                        for _,recipe in ipairs({"infantry_section","infantry_squad","humvee","m113"}) do
                            local spec=transport.unitCargo[recipe]
                            if spec and spec.mass<=cap then
                                local cost=ground.recipes[ground.packages[ground.build[recipe]][1]].points
                                missionCommands.addCommandForGroup(gid,spec.label.." - "..cost.." supplies",unitMenu,transport.command,{name=u:getName(),key=k,gid=gid,action="load_unit",recipe=recipe})
                            end
                        end
                        missionCommands.addCommandForGroup(gid,"Unload infantry / vehicle",path,transport.command,{name=u:getName(),key=k,gid=gid,action="unload_unit"})
                        missionCommands.addCommandForGroup(gid,"Unload at FARP",path,transport.command,{name=u:getName(),key=k,gid=gid,action="unload"})
                        missionCommands.addCommandForGroup(gid,"Unload field supplies",path,transport.command,{name=u:getName(),key=k,gid=gid,action="field"})
                        missionCommands.addCommandForGroup(gid,"Cargo status",path,transport.command,{name=u:getName(),key=k,gid=gid,action="status"})
                        missionCommands.addCommandForGroup(gid,"HQ supply stock",path,transport.command,{name=u:getName(),key=k,gid=gid,action="stock"})
                    end
                end
            end
        end
        for k,m in pairs(transport.menus) do
            if not seen[k] then
                pcall(missionCommands.removeItemForGroup,m.gid,m.path)
                transport.menus[k]=nil
            end
        end
        for k,r in pairs(transport.active) do
            if seen[k] then r.missing=nil else
                r.missing=r.missing or now
                if losses[k] or now-r.missing>=10 then
                    local u=Unit.getByName(r.name)
                    if u and u:isExist() and key(u)==k then transport.mass(u,0) end
                    r.state="x";transport.active[k]=nil;checkpointRequested=true
                end
            end
        end
    end)
    if not ok then warn("Supply transport poll failed: "..tostring(err)) end
end

-- Show nearby existing field deposits; actual aggregated funding is still
-- checked by buildFieldFarp, so a circle is not a promise of sufficient stock.
ground.fieldRangeGuides=function(q)
    local candidates={}
    for _,r in ipairs(transport.records) do
        if r.state=="f" then candidates[#candidates+1]=r end
    end
    table.sort(candidates,function(a,b)return distance(q,a)<distance(q,b) end)
    for i=1,math.min(4,#candidates) do
        local r=candidates[i]
        ground.drawGuide(r,150,false,"Field cache - "..r.amount.." supplies / 150 m")
    end
end

-- Called only by the ordinary construction queue, after checkpoint-safe
-- native placement checks. Field receipts are assigned atomically on success.
ground.buildFieldFarp=function(b,q)
    local p={x=math.floor(q.x+0.5),y=0,z=math.floor(q.z+0.5)}
    local selected,total={},0
    for _,r in ipairs(transport.records) do
        if r.state=="f" and distance(p,r)<=150^2 then
            selected[#selected+1]=r;total=total+r.amount
        end
    end
    if total<250 or total>2250 or #ground.records>=ground.limit then
        ground.say("Field FARP needs 250-2250 deposited points within 150 m and a free construction ID");ground.guideRejected(b,q);return false
    end
    local r={id=#ground.records+1,site=ground.hq,recipe="farp_field",alive=true,x=p.x,z=p.z,heading=0,health=10000}
    local ok,why=ground.spawnFarp(b,r,false)
    if not ok then ground.say("Field FARP refused: "..why);ground.guideRejected(b,q);return true end
    ground.records[#ground.records+1]=r
    for _,cargo in ipairs(selected) do cargo.state="b";cargo.destination=r.id end
    checkpointRequested=true
    ground.say("Field FARP "..r.id.." built | "..(total-250).." local supplies remaining")
    return true
end
