-- Stasi internal supply cargo. CTLD-style radio controls using native DCS
-- internal-cargo mass; not an imported CTLD library or physical crate.
local transport={records={},menus={},active={},limit=512,capacity=2000}
function transport.split(raw)
    local a,b=raw:match("^([^~]+)~([^~]+)$")
    if a then return a,b end
    if raw:find("~",1,true) then return nil,nil end
    return raw,"none"
end
function transport.debit(records)
    local total=0
    for _,r in ipairs(records) do total=total+r.amount end
    return total
end
ground.transportDebit=function()return transport.debit(transport.records)end
function transport.parse(raw,records,credit)
    if raw=="none" then return {} end
    if type(raw)~="string" or #raw>20000 or raw:sub(1,1)=="|" or raw:sub(-1)=="|" or raw:find("||",1,true) then return nil end
    local rows,stock={},{}
    for item in raw:gmatch("[^|]+") do
        local i,n,state,d=item:match("^(%d+):(%d+):([ldx]):(%d+)$")
        i,n,d=tonumber(i),tonumber(n),tonumber(d)
        if not i or i~=#rows+1 or i>transport.limit or (n~=25 and n~=50 and n~=100) then return nil end
        if state=="d" then
            if not records[d] or records[d].recipe~="farp" then return nil end
            stock[d]=(stock[d] or 0)+n
            if stock[d]>transport.capacity then return nil end
        elseif d~=0 then return nil end
        -- A live player slot cannot survive a rehost; debit remains.
        rows[i]={id=i,amount=n,state=state=="l" and "x" or state,destination=d}
    end
    if ground.cost(records)+transport.debit(rows)>credit then return nil end
    return rows
end
function transport.snapshot()
    local parts={}
    for i,r in ipairs(transport.records) do parts[i]=table.concat({r.id,r.amount,r.state,r.destination},":") end
    return #parts>0 and table.concat(parts,"|") or "none"
end
function transport.stock(id)
    local total=0
    for _,r in ipairs(transport.records) do
        if r.state=="d" and r.destination==id then total=total+r.amount end
    end
    return total
end
function transport.message(gid,message)
    pcall(trigger.action.outTextForGroup,gid,"Stasi cargo | "..message,12)
end
function transport.resolve(args)
    if not ready or terminal or ground.blocked then return nil end
    local u=Unit.getByName(args.name)
    if not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or key(u)~=args.key or u:getTypeName()~="Mi-24P" then return nil end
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
function transport.mass(u,n)
    if not trigger.action.setUnitInternalCargo then return false end
    local ok,result=pcall(trigger.action.setUnitInternalCargo,u:getName(),n*5)
    return ok and result~=false
end
function transport.command(args)
    local ok,err=pcall(function()
        local u=transport.resolve(args)
        if not u then transport.message(args.gid,"Aircraft unavailable or unclaimed");return end
        local cargo=transport.active[args.key]
        if args.action=="status" then
            transport.message(args.gid,cargo and (cargo.amount.." points loaded ("..cargo.amount*5.." kg)") or "No Stasi cargo");return
        end
        if not transport.stationary(u) then transport.message(args.gid,"Land and stop before handling supplies");return end
        local p=u:getPoint()
        if args.action=="load" then
            local b=base()
            if not b or distance(p,b:getPoint())>ground.radius^2 then transport.message(args.gid,"Load at Rayak");return end
            if cargo then transport.message(args.gid,"Unload your current cargo first");return end
            if #transport.records>=transport.limit or ground.available()<args.amount then
                transport.message(args.gid,"Insufficient verified supply stock or transport limit");return
            end
            if not transport.mass(u,args.amount) then transport.message(args.gid,"Native cargo mass unavailable");return end
            local r={id=#transport.records+1,amount=args.amount,state="l",destination=0,name=args.name,key=args.key}
            transport.records[r.id]=r;transport.active[args.key]=r;checkpointRequested=true
            transport.message(args.gid,"Loaded "..r.amount.." points ("..r.amount*5.." kg); HQ debited")
        elseif args.action=="unload" then
            if not cargo then transport.message(args.gid,"No supplies aboard");return end
            local best,dist=nil,150^2
            for _,r in ipairs(ground.records) do
                if r.recipe=="farp" and r.alive and r.spawned and not r.missingFarp then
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
            if u:getTypeName()=="Mi-24P" and active[k] and active[k].state=="occupied" then
                local g=u:getGroup()
                if g then
                    local gid=g:getID()
                    seen[k]=true
                    if not transport.menus[k] then
                        local path=missionCommands.addSubMenuForGroup(gid,"Stasi supplies")
                        transport.menus[k]={gid=gid,path=path}
                        for _,n in ipairs({25,50,100}) do
                            missionCommands.addCommandForGroup(gid,"Load "..n.." supply points",path,transport.command,{name=u:getName(),key=k,gid=gid,action="load",amount=n})
                        end
                        missionCommands.addCommandForGroup(gid,"Unload at FARP",path,transport.command,{name=u:getName(),key=k,gid=gid,action="unload"})
                        missionCommands.addCommandForGroup(gid,"Cargo status",path,transport.command,{name=u:getName(),key=k,gid=gid,action="status"})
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
