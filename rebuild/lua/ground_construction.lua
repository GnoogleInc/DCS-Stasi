-- Native game construction. Candidate models are checked at runtime.
local ground={recipes=__RECIPES__,hq=__HQ__,limit=__LIMIT__,radius=__RADIUS__,
    records={},credit=0,seen={},queue={},blocked=false}
function ground.cost(records)
    local total=0
    for _,r in ipairs(records) do total=total+ground.recipes[r.recipe].points end
    return total
end
function ground.parse(raw,credit)
    if type(raw)~="string" or not credit or credit<0 or credit>1000000000 or credit~=math.floor(credit) then return nil end
    local records={}
    if raw=="none" then return records end
    if raw:sub(1,1)=="|" or raw:sub(-1)=="|" or raw:find("||",1,true) then return nil end
    for row in raw:gmatch("[^|]+") do
        local id,site,recipe,alive,x,z,heading,health=row:match("^(%d+):(%d+):([%w_]+):([01]):(-?%d+):(-?%d+):(%d+):(%d+)$")
        id,site,x,z,heading,health=tonumber(id),tonumber(site),tonumber(x),tonumber(z),tonumber(heading),tonumber(health)
        if not id or id~=#records+1 or id>ground.limit or site~=ground.hq or not ground.recipes[recipe] or
            math.abs(x)>1000000 or math.abs(z)>1000000 or heading>6283 or health>10000 or (alive=="1")~=(health>0) then return nil end
        records[id]={id=id,site=site,recipe=recipe,alive=alive=="1",x=x,z=z,heading=heading,health=health}
    end
    if ground.cost(records)>credit then return nil end
    return records
end
function ground.say(message)
    log("construction "..debugSession.." "..message)
    if trigger and trigger.action and trigger.action.outTextForCoalition then
        pcall(trigger.action.outTextForCoalition,BLUE,"Stasi | "..message,12)
    end
end
function StasiDebug.groundBudget(session,credit)
    if not ready or session~=debugSession or type(credit)~="number" or credit~=math.floor(credit) or credit<ground.credit or credit>1000000000 then return "invalid" end
    ground.credit=credit
    return "accepted"
end
function ground.name(id) return "Stasi Blue Ground "..id end
function ground.position(b,p,desc,restore)
    if not point(p) or math.abs(p.x)>1000000 or math.abs(p.z)>1000000 then return false end
    if not restore and distance(p,b:getPoint())>ground.radius^2 then return false end
    local rs,ps=b:getRunways(),b:getParking(false)
    if type(rs)~="table" or not next(rs) or type(ps)~="table" or not next(ps) then return false end
    for _,r in pairs(rs) do
        if not r.position or not finite(r.course) or not finite(r.length) or not finite(r.width) then return false end
    end
    local surface=land.getSurfaceType({x=p.x,y=p.z})
    if (surface~=1 and not (restore and surface==4)) or not garrison.clearField(p,rs,ps) then return false end
    p.y=land.getHeight({x=p.x,y=p.z})
    if not finite(p.y) then return false end
    for _,o in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
        if math.abs(land.getHeight({x=p.x+o[1],y=p.z+o[2]})-p.y)>3 then return false end
    end
    return clear(p,footprint(desc,10))
end
function ground.spawn(b,r,restore)
    local recipe=ground.recipes[r.recipe]
    local desc=Unit.getDescByName(recipe.native)
    if not desc or desc.category~=Unit.Category.GROUND_UNIT then return false,"model unavailable" end
    local p={x=r.x,y=0,z=r.z}
    if not ground.position(b,p,desc,restore) then return false,"placement unavailable" end
    local name=ground.name(r.id)
    if Group.getByName(name) or Unit.getByName(name.." 1") then ground.blocked=true;return false,"identity already exists" end
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.GROUND,{
        name=name,task="Ground Nothing",visible=true,hidden=false,
        units={{name=name.." 1",type=recipe.native,x=r.x,y=r.z,heading=r.heading/1000,skill="Average",playerCanDrive=true}},
        route={points={{x=r.x,y=r.z,alt=p.y,alt_type="BARO",speed=0,type="Turning Point",action="Off Road",
            task={id="ComboTask",params={tasks={}}}}}}})
    local verified,u=pcall(Unit.getByName,name.." 1")
    local check,valid=pcall(function()
        return ok and g and g:isExist() and verified and u and u:isExist() and u:getCoalition()==BLUE and u:getTypeName()==recipe.native
    end)
    if not check or not valid then
        ground.blocked=true
        pcall(function()
            local partial=Group.getByName(name) or (ok and g)
            if partial and partial:isExist() then partial:destroy() end
        end)
        return false,"native spawn uncertain; construction paused"
    end
    r.spawned=true
    return true
end
function ground.observe()
    for _,r in ipairs(ground.records) do
        if r.alive and r.spawned then
            local u=Unit.getByName(ground.name(r.id).." 1")
            if not u or not u:isExist() or u:getLife()<=0 then
                r.alive=false;r.health=0;checkpointRequested=true
            else
                assert(u:getCoalition()==BLUE and u:getTypeName()==ground.recipes[r.recipe].native,"ground identity mismatch")
                local p=u:getPoint()
                local forward=u:getPosition().x
                local angle=(math.atan2(forward.z,forward.x)+2*math.pi)%(2*math.pi)
                local life=u:getLife()/u:getLife0()
                assert(point(p) and finite(angle) and finite(life),"ground observation unavailable")
                r.x=math.floor(p.x+0.5);r.z=math.floor(p.z+0.5)
                r.heading=math.min(6283,math.floor(angle*1000+0.5))
                -- Preserve observed damage metadata; native damage restoration
                -- is not assumed to exist. No free ledger repair on rehost.
                r.health=math.min(r.health,math.max(1,math.floor(life*10000)))
            end
        end
    end
end
function ground.snapshot()
    ground.observe()
    local rows={}
    for i,r in ipairs(ground.records) do
        rows[i]=table.concat({r.id,r.site,r.recipe,r.alive and 1 or 0,r.x,r.z,r.heading,r.health},":")
    end
    return #rows>0 and table.concat(rows,"|") or "none"
end
function ground.poll(b,now,mutate)
    ground.observe()
    if not mutate or ground.blocked then return false end
    for _,r in ipairs(ground.records) do
        if r.alive and not r.spawned then
            if now>=(r.retry or 0) then
                local ok,why=ground.spawn(b,r,true)
                if not ok then r.retry=now+30;ground.say("Restore "..r.id..": "..why) end
                return true
            end
            -- Never construct new units while saved identities await restoration.
            return false
        end
    end
    if #ground.queue==0 then return false end
    local q=table.remove(ground.queue,1)
    local recipe=ground.recipes[q.recipe]
    if #ground.records>=ground.limit or ground.credit-ground.cost(ground.records)<recipe.points then
        ground.say("Insufficient verified supplies or construction limit reached")
        return false
    end
    local r={id=#ground.records+1,site=ground.hq,recipe=q.recipe,alive=true,
        x=math.floor(q.x+0.5),z=math.floor(q.z+0.5),heading=0,health=10000}
    local ok,why=ground.spawn(b,r,false)
    if not ok then ground.say("Deployment refused: "..why);return true end
    ground.records[#ground.records+1]=r
    checkpointRequested=true
    ground.say("Deployed "..q.recipe.." #"..r.id.." | "..recipe.points.." supplies")
    return true
end
world.addEventHandler({onEvent=function(_,e)
    if not ready or terminal or not e or not e.id or e.coalition~=BLUE or type(e.idx)~="number" or type(e.text)~="string" then return end
    if e.id~=E.S_EVENT_MARK_ADDED and e.id~=E.S_EVENT_MARK_CHANGE then return end
    local recipe=e.text:lower():match("^%s*deploy%s+([%w_]+)%s*$")
    if not recipe or ground.seen[e.idx] then return end
    if recipe=="help" then
        local keys={};for k in pairs(ground.recipes) do keys[#keys+1]=k end;table.sort(keys)
        ground.say("deploy <recipe>: "..table.concat(keys,", "))
        ground.seen[e.idx]=true;return
    end
    if not ground.recipes[recipe] then ground.say("Recipe unavailable");return end
    if ground.blocked or #ground.queue>=8 or not point(e.pos) then return end
    ground.seen[e.idx]=true
    ground.queue[#ground.queue+1]={recipe=recipe,x=e.pos.x,z=e.pos.z}
end})
