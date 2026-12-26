-- Native game construction. Candidate models are checked at runtime.
local ground={ammoRange=__AMMO_RANGE__,manual=__MANUAL__,recipes=__RECIPES__,packages=__PACKAGES__,build=__BUILD__,hq=__HQ__,limit=__LIMIT__,radius=__RADIUS__,
    records={},credit=0,seen={},queue={},blocked=false}
function ground.cost(records)
    local total=0
    for _,r in ipairs(records) do total=total+(r.site<5000 and ground.recipes[r.recipe].points or 0)+(r.repairSpent or 0) end
    return total
end
function ground.available()
    return ground.credit-ground.cost(ground.records)-(ground.transportDebit and ground.transportDebit() or 0)
end
function ground.localSpent(records,id)
    local total=0
    for _,r in ipairs(records) do if r.site==5000+id then total=total+ground.recipes[r.recipe].points end end
    return total
end
function ground.siteAvailable(site)
    if site<5000 then return ground.available() end
    return ground.localStock and ground.localStock(site-5000) or 0
end
function ground.componentShare(recipe)
    local entry=ground.recipes[recipe]
    local total=ground.recipes[ground.packages[entry.parent][1]].points
    local share=math.floor(total/entry.size)
    if entry.member<=total%entry.size then share=share+1 end
    return share
end
function ground.recoveryValue(recipe,health)
    return math.floor(ground.componentShare(recipe)*health/20000)
end
function ground.repairValue(recipe,health)
    return math.ceil(ground.componentShare(recipe)*(10000-health)/20000)
end
function ground.parse(raw,credit)
    if type(raw)~="string" or not credit or credit<0 or credit>1000000000 or credit~=math.floor(credit) then return nil end
    local records={}
    if raw=="none" then return records end
    if raw:sub(1,1)=="|" or raw:sub(-1)=="|" or raw:find("||",1,true) then return nil end
    for row in raw:gmatch("[^|]+") do
        local relocation
        if row:find("!",1,true) then
            local body,x,z,h=row:match("^(.+)!(-?%d+):(-?%d+):(%d+)$")
            x,z,h=tonumber(x),tonumber(z),tonumber(h)
            if not body or not x or not z or not h or math.abs(x)>1000000 or math.abs(z)>1000000 or h>6283 then return nil end
            row=body;relocation={x=x,z=z,heading=h}
        end
        local manualGroup,zone
        if row:find("@",1,true) then
            local body,group,zid=row:match("^(.+)@(%d+)Z(%d+)$")
            if not body then body,group=row:match("^(.+)@(%d+)$") end
            zone=tonumber(zid)
            if not body then return nil end
            row=body;manualGroup=tonumber(group)
        end
        local core,salvage,repair=row:match("^(.+):(%d+):(%d+)$")
        local pattern="^(%d+):(%d+):([%w_]+):([01]):(-?%d+):(-?%d+):(%d+):(%d+)$"
        local id,site,recipe,alive,x,z,heading,health=row:match(pattern)
        if id then salvage=nil;repair=nil else
            id,site,recipe,alive,x,z,heading,health=(core or ""):match(pattern)
            if not id then
                core,salvage=row:match("^(.+):(%d+)$")
                id,site,recipe,alive,x,z,heading,health=(core or ""):match(pattern)
                repair=nil
            end
            salvage=tonumber(salvage);repair=tonumber(repair)
            if salvage==0 then salvage=nil end
        end
        id,site,x,z,heading,health=tonumber(id),tonumber(site),tonumber(x),tonumber(z),tonumber(heading),tonumber(health)
        if not id or id~=#records+1 or id>ground.limit or not site or not ground.recipes[recipe] or
            math.abs(x)>1000000 or math.abs(z)>1000000 or heading>6283 or health>10000 or (alive=="1")~=(health>0) then return nil end
        if site<5000 then
            if not territoryCapture.byId[site] or ground.recipes[recipe].farpSupport or (site~=ground.hq and ground.recipes[recipe].staticFarp) then return nil end
        else
            local origin=records[site-5000]
            if not origin or not ground.recipes[origin.recipe].staticFarp or ground.recipes[recipe].staticFarp then return nil end
        end
        if salvage and (alive=="1" or salvage<1 or salvage>ground.recoveryValue(recipe,10000)) then return nil end
        if repair and (repair<1 or repair>1000000000) then return nil end
        if (ground.recipes[recipe].staticFarp or ground.recipes[recipe].farpSupport) and (salvage or repair) then return nil end
        if manualGroup and (manualGroup<1 or manualGroup>id or not ground.manual[recipe]) then return nil end
        if zone and (not manualGroup or zone<1 or zone>128 or ground.recipes[recipe].staticFarp) then return nil end
        if relocation and (alive~="1" or ground.recipes[recipe].staticFarp or ground.recipes[recipe].farpSupport) then return nil end
        records[id]={id=id,site=site,recipe=recipe,alive=alive=="1",x=x,z=z,heading=heading,health=health,salvage=salvage,repairSpent=repair,manualGroup=manualGroup,zone=zone,relocation=relocation}
    end
    local i,supportSites=1,{}
    while i<=#records do
        local recipe=ground.recipes[records[i].recipe]
        if records[i].manualGroup then
            if records[i].manualGroup~=i then return nil end
            local n=1
            while records[i+n] and records[i+n].manualGroup==i do
                if records[i+n].site~=records[i].site or records[i+n].zone~=records[i].zone or recipe.staticFarp or ground.recipes[records[i+n].recipe].staticFarp then return nil end
                n=n+1
            end
            if n>24 then return nil end
            i=i+n
        else
        local package=ground.packages[recipe.parent]
        for j,k in ipairs(package) do if not records[i+j-1] or records[i+j-1].recipe~=k or records[i+j-1].site~=records[i].site then return nil end end
        if recipe.farpSupport then
            local site=records[i].site
            if supportSites[site] then return nil end
            supportSites[site]=true
        end
        i=i+#package
        end
    end
    local zoneCounts={}
    for _,r in ipairs(records) do
        if r.zone and r.alive and r.recipe~="ammo_truck" then
            local key=r.site..":"..r.zone
            local group=zoneCounts[key] or {n=0,fire=false}
            group.n=group.n+1;group.fire=group.fire or ground.recipes[r.recipe].fireSupport
            if group.fire and group.n>1 then return nil end
            zoneCounts[key]=group
        end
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
function ground.position(b,p,desc,restore,context,allowOverlap)
    if not point(p) or not restore and not garrison.inside(territoryCapture.byId[ground.hq],p) then return false end
    local rs,ps=Fleet.placement.field(b,context)
    if not rs then rs,ps=garrison.airfield(territoryCapture.byId[ground.hq]) end
    return rs~=nil and Fleet.placement.terrain(p,3,restore,{{rs=rs,ps=ps}}) and (allowOverlap or clear(p,footprint(desc,10)))
end
-- A native four-pad FARP foundation. It is not a fleet destination until
-- CTLD, per-location stock and the native slot lifecycle are integrated.
function ground.farpName(id) return "Stasi FARP "..id end
-- Generic simulator terrain checks for field infrastructure, independent
-- of the HQ radius. Do not create game objects on paved surfaces.
function ground.remoteFarpPosition(b,p,rad,restore,context,allowOverlap)
    if not point(p) then return false end
    return Fleet.placement.terrain(p,2,restore,Fleet.placement.fields(p,4000,context)) and (allowOverlap or clear(p,rad))
end
function ground.liveFarp(id)
    local r=ground.records[id]
    if not r or not r.alive or not r.spawned or r.missingFarp or not ground.recipes[r.recipe].staticFarp then return nil end
    local a=Airbase.getByName(ground.farpName(id))
    if not a or not a:isExist() or a:getCoalition()~=BLUE then return nil end
    return r
end
function ground.sitePosition(b,p,desc,restore,site,support,fieldCargo,allowOverlap,context)
    if fieldCargo or (restore and site==ground.hq and not garrison.inside(territoryCapture.byId[ground.hq],p)) then
        return ground.remoteFarpPosition(b,p,footprint(desc,10),restore,nil,allowOverlap)
    end
    if site==ground.hq then return ground.position(b,p,desc,restore,context,allowOverlap) end
    if site<5000 then
        local s=territoryCapture.byId[site]
        if not s or not restore and (s.owner~="blue" or not garrison.inside(s,p)) then return false end
        if s.kind=="airbase" then
            local rs,ps=garrison.airfield(s)
            return rs~=nil and Fleet.placement.terrain(p,3,restore,{{rs=rs,ps=ps}}) and (allowOverlap or clear(p,footprint(desc,10)))
        end
        return ground.remoteFarpPosition(b,p,footprint(desc,10),restore,context,allowOverlap)
    end
    if not restore then
        local origin=ground.liveFarp(site-5000)
        if not origin then return false end
        local d=distance(p,origin)
        if support then
            if d<90^2 or d>140^2 then return false end
        elseif d>1000^2 or d<150^2 then return false end
    end
    return ground.remoteFarpPosition(b,p,footprint(desc,10),restore,context,allowOverlap)
end
function ground.spawnFarp(b,r,restore)
    if not r.alive then return true end
    local name=ground.farpName(r.id)
    if Airbase.getByName(name) or StaticObject.getByName(name) then
        ground.blocked=true;return false,"FARP identity already exists"
    end
    -- Check the whole generic pad footprint, not just its centre.
    -- Reuse geometry only within this synchronous construction attempt.
    local context={fields={}}
    local centreHeight
    for _,offset in ipairs({{0,0},{55,0},{-55,0},{0,55},{0,-55},{55,55},{-55,55},{55,-55},{-55,-55}}) do
        local p={x=r.x+offset[1],y=0,z=r.z+offset[2]}
        local valid
        if r.recipe=="farp_field" then valid=ground.remoteFarpPosition(b,p,10,false,context) else valid=ground.position(b,p,nil,restore,context) end
        if not valid or land.getSurfaceType({x=p.x,y=p.z})~=1 then return false,"FARP footprint unavailable" end
        centreHeight=centreHeight or p.y
        if math.abs(p.y-centreHeight)>2 then return false,"FARP terrain not level" end
    end
    for _,other in ipairs(ground.records) do
        if other.id~=r.id and other.alive and ground.recipes[other.recipe].staticFarp and distance(r,other)<200^2 then return false,"Another FARP is too close" end
    end
    local ok,obj=pcall(coalition.addStaticObject,country.id.CJTF_BLUE,{
        name=name,type="FARP",shape_name="FARP",category="Heliports",x=r.x,y=r.z,
        heading=r.heading/1000,dynamicSpawn=false,allowHotStart=false,heliport_callsign_id=1,
        heliport_frequency=127.5,heliport_modulation=0})
    local verified,reason=pcall(function()
        assert(ok and obj,"native spawn unavailable")
        local a=assert(Airbase.getByName(name),"FARP did not register as an airbase")
        assert(a:isExist() and a:getCoalition()==BLUE,"FARP coalition unavailable")
        assert(a:getDesc().category==Airbase.Category.HELIPAD,"Not a native heliport")
        assert(a:getID()~=b:getID(),"FARP resolved to HQ")
        local w=assert(a:getWarehouse(),"FARP warehouse unavailable")
        local inventory=assert(w:getInventory(),"FARP stock unavailable")
        -- No aircraft or weapon stock is credited here. Refuse inherited
        -- resources rather than modifying an unverified native warehouse.
        for _,category in ipairs({"aircraft","weapon"}) do
            assert(type(inventory[category])=="table","FARP inventory category missing")
            for item,n in pairs(inventory[category]) do
                assert(type(n)=="number" and n==0,"FARP inherited stock: "..tostring(item))
            end
        end
        for _,item in ipairs(depot.items) do
            if depot.support and Warehouse.getResourceMap()[item]~=nil then
                assert(w:getItemCount(item)==0,"FARP expendable stock not empty")
            end
        end
    end)
    if not verified then
        ground.blocked=true
        pcall(function()
            local a=StaticObject.getByName(name) or Airbase.getByName(name) or (ok and obj)
            if a and a:isExist() then a:destroy() end
        end)
        warn("FARP foundation rejected: "..tostring(reason))
        return false,"FARP registration/empty warehouse unverified; construction paused"
    end
    r.spawned=true
    ground.say(name.." registered; service equipment pending; aircraft slots disabled")
    return true
end
function ground.observeFarp(r)
    local a=Airbase.getByName(ground.farpName(r.id))
    local exists=a and a:isExist()
    local obj=StaticObject.getByName(ground.farpName(r.id))
    if exists and obj and obj.getLife then
        local ok,life=pcall(function()return obj:getLife()end)
        if ok and type(life)=="number" and life<=0 then exists=false end
    end
    if exists then r.missingFarp=nil;return end
    local now=timer.getTime()
    r.missingFarp=r.missingFarp or now
    if now-r.missingFarp>=10 then
        r.alive=false;r.health=0;r.relocation=nil;checkpointRequested=true
    end
end
-- DCS has no native append operation. Record the full native ammunition
-- signature at creation, never infer that an unknown count is unspent.
function ground.ammoSignature(u)
    local ok,signature=pcall(function()
        local ammo=u:getAmmo()
        if ammo==nil then return "none" end
        if type(ammo)~="table" then return nil end
        local rows={}
        for _,a in pairs(ammo) do
            if type(a.count)~="number" or type(a.desc)~="table" then return nil end
            rows[#rows+1]=tostring(a.desc.typeName or a.desc.displayName or a.desc.category or "unknown")..":"..a.count
        end
        table.sort(rows)
        return table.concat(rows,"|")
    end)
    return ok and signature or nil
end
-- Only our surviving stationary site objects may be rebuilt. The observed
-- unit IDs and native group membership must match exactly. Leave damaged or
-- expended game objects untouched; normal rehost remains the fallback.
function ground.zoneGroupName(site,zone) return "Stasi Blue Deploy Zone "..site.." "..zone end
function ground.siteMerge(site,zone)
    local merge={records={},groups={},units={}}
    for _,r in ipairs(ground.records) do
        if r.site==site and r.alive and (zone and r.zone==zone or not zone and not r.zone and ground.recipes[r.recipe].airDefence) then
            local name=ground.name(r.id).." 1"
            local u=Unit.getByName(name)
            if not r.spawned or r.recovering or not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or u:getTypeName()~=ground.recipes[r.recipe].native then
                return nil,"existing site equipment not verified"
            end
            local v=u:getVelocity()
            if r.health~=10000 or u:getLife()<u:getLife0() or not v or v.x*v.x+v.y*v.y+v.z*v.z>1 or (u.getPlayerName and u:getPlayerName()) then
                return nil,"existing site equipment is damaged, occupied or moving"
            end
            local ammo=ground.ammoSignature(u)
            if r.spawnAmmo==nil or ammo==nil or ammo~=r.spawnAmmo then return nil,"existing site ammunition not full or unverified" end
            local g=u:getGroup()
            local groupName=g and g:isExist() and g:getName()
            if not groupName or (zone and groupName~=ground.zoneGroupName(site,zone)) or (not zone and groupName:sub(1,#("Stasi Blue Air Defence "..site.." "))~="Stasi Blue Air Defence "..site.." ") then return nil,"unexpected native site group" end
            local p=u:getPoint();local forward=u:getPosition().x
            local angle=(math.atan2(forward.z,forward.x)+2*math.pi)%(2*math.pi)
            if not point(p) or not finite(angle) then return nil,"existing site position unavailable" end
            local unit={name=name,type=ground.recipes[r.recipe].native,x=p.x,y=p.z,heading=angle,skill="Average",playerCanDrive=false}
            local old=merge.groups[groupName]
            if not old then old={group=g,units={},expected={},p=p};merge.groups[groupName]=old end
            old.units[#old.units+1]=unit;old.expected[name]=unit.type
            merge.records[#merge.records+1]=r;merge.units[name]={unit=unit,p=p}
        end
    end
    for name,old in pairs(merge.groups) do
        if not Fleet.ground.verify(name,old.expected,BLUE) then return nil,"site group contains unverified members" end
    end
    return merge
end
function ground.rollbackMerge(merge)
    local restored=true
    for name,old in pairs(merge.groups) do
        if not Fleet.ground.verify(name,old.expected,BLUE) then
            if not Group.getByName(name) then Fleet.ground.spawn(country.id.CJTF_BLUE,name,old.units,old.p) end
            if not Fleet.ground.verify(name,old.expected,BLUE) then restored=false end
        end
    end
    if not restored then
        -- Preserve the saved ownership and damage record; do not let a
        -- failed native replacement look like combat losses to ground.observe.
        for _,r in ipairs(merge.records) do
            local u=Unit.getByName(ground.name(r.id).." 1")
            if not u or not u:isExist() then r.spawned=false end
        end
        ground.blocked=true
    end
    return restored
end
function ground.spawn(b,records,restore,fieldCargo,merge,stage)
    if #records==1 and ground.recipes[records[1].recipe].staticFarp then
        return ground.spawnFarp(b,records[1],restore)
    end
    local first=records[1]
    local airDefence=ground.recipes[first.recipe].airDefence
    local zone=first.zone
    local name=zone and ground.zoneGroupName(first.site,zone) or airDefence and ("Stasi Blue Air Defence "..first.site.." "..first.id) or ground.name(first.id)
    local units,placed,expected={},{},{}
    local presentGroup=Group.getByName(name)
    if presentGroup and presentGroup:isExist() and not (merge and merge.groups[name]) then ground.blocked=true;return false,"group identity already exists" end
    for _,r in ipairs(records) do
        if r.alive then
            local recipe=ground.recipes[r.recipe]
            if (zone and (r.zone~=zone or r.site~=first.site)) or (not zone and (r.zone or airDefence and (not recipe.airDefence or r.site~=first.site))) then return false,"invalid site air defence group" end
            local desc=Unit.getDescByName(recipe.native)
            if not desc or desc.category~=Unit.Category.GROUND_UNIT then return false,"model unavailable" end
            local unit=ground.name(r.id).." 1"
            local old=merge and merge.units[unit]
            if old then
                -- Exact existing native coordinates, not a new arrangement.
                units[#units+1]=old.unit;placed[#placed+1]={x=old.p.x,y=old.p.y,z=old.p.z,rad=footprint(desc,10),allowOverlap=true}
            else
                local chosen=r.relocation or r
                local p={x=chosen.x,y=0,z=chosen.z}
                local allowOverlap=(r.manualGroup~=nil and not recipe.farpSupport) or r.relocation~=nil
                if not ground.sitePosition(b,p,desc,restore,r.site,recipe.farpSupport,fieldCargo,allowOverlap) then return false,"placement unavailable for "..recipe.native.."; choose suitable flat ground away from roads and runway/parking surfaces" end
                local rad=footprint(desc,10)
                for _,q in ipairs(placed) do
                    if not allowOverlap and not q.allowOverlap and distance(p,q)<(rad+q.rad+4)^2 then return false,"overlapping component footprints" end
                end
                p.rad=rad;p.allowOverlap=allowOverlap;placed[#placed+1]=p
                local presentUnit=Unit.getByName(unit)
                if presentUnit and presentUnit:isExist() then ground.blocked=true;return false,"unit identity already exists" end
                units[#units+1]={name=unit,type=recipe.native,x=chosen.x,y=chosen.z,heading=chosen.heading/1000,skill="Average",playerCanDrive=false}
            end
            expected[unit]=recipe.native
        end
    end
    if #units==0 then return true end
    -- DCS group deletion/creation may settle asynchronously. Do not destroy
    -- and verify a replacement within the same native scheduler tick.
    if stage then
        if ground.pendingZone then return false,"Another zone update is in progress" end
        stage.name=name;stage.units=units;stage.expected=expected;stage.p=placed[1]
        stage.records=records;stage.merge=merge;stage.phase="prepare"
        stage.old=merge and merge.groups[name] or nil
        for _,r in ipairs(merge and merge.records or {}) do r.regrouping=true end
        ground.pendingZone=stage
        return true,"pending"
    end
    -- All positions and IDs were checked before touching any previous group.
    if merge then
        for groupName,old in pairs(merge.groups) do
            local ok=pcall(function()old.group:destroy()end)
            if not ok or Group.getByName(groupName) then
                local restored=ground.rollbackMerge(merge)
                return false,restored and "Existing groups left intact; try expansion again" or "Native regroup uncertain; save and rehost"
            end
        end
    end
    local p=placed[1]
    local ok,g=Fleet.ground.spawn(country.id.CJTF_BLUE,name,units,p)
    local valid=ok and g and Fleet.ground.verify(name,expected,BLUE)
    if not valid then
        pcall(function()
            local partial=Group.getByName(name) or (ok and g)
            if partial and partial:isExist() then partial:destroy() end
        end)
        if merge and ground.rollbackMerge(merge) then return false,"Expansion failed; previous site groups restored" end
        ground.blocked=true
        return false,"native group spawn uncertain; construction paused"
    end
    for _,r in ipairs(records) do
        if r.alive then
            r.spawned=true
            local unit=ground.name(r.id).." 1"
            if zone or airDefence then r.spawnAmmo=ground.ammoSignature(Unit.getByName(unit)) end
            if r.relocation and not (merge and merge.units[unit]) then
                r.x=r.relocation.x;r.z=r.relocation.z;r.heading=r.relocation.heading;r.relocation=nil
                checkpointRequested=true
            end
        end
    end
    return true
end
-- Keep saved records authoritative until the replacement is positively observed.
function ground.zoneAbsent(t)
    local g=Group.getByName(t.name)
    if g and g:isExist() then return false end
    for name in pairs(t.expected) do
        local u=Unit.getByName(name)
        if u and u:isExist() then return false end
    end
    return true
end
function ground.zoneRemove(t)
    local g=Group.getByName(t.name)
    if g and g:isExist() then pcall(function()g:destroy()end) end
    -- Some simulator builds retain group/unit handles for a tick after removal.
    -- Only remove named members of this transaction, never unrelated objects.
    for name,kind in pairs(t.expected) do
        local u=Unit.getByName(name)
        if u and u:isExist() and u:getCoalition()==BLUE and u:getTypeName()==kind then
            pcall(function()u:destroy()end)
        end
    end
end
function ground.zoneVerified(t,old)
    local expected=old and t.old and t.old.expected or t.expected
    local ok,verified=pcall(function()
        local g=Fleet.ground.verify(t.name,expected,BLUE)
        if not g then return false end
        for name in pairs(expected) do
            local u=Unit.getByName(name)
            if not u or not u:isExist() or u:getLife()<=0 then return false end
        end
        return true
    end)
    return ok and verified
end
function ground.zoneFinish(t,success,detail)
    if success then
        for _,r in ipairs(t.records) do
            if r.alive then
                r.spawned=true
                local name=ground.name(r.id).." 1"
                r.spawnAmmo=ground.ammoSignature(Unit.getByName(name))
            end
        end
        local trucks=0
        for _,r in ipairs(t.additions) do
            ground.records[r.id]=r
            if r.recipe=="ammo_truck" then trucks=trucks+1 end
        end
        if trucks>0 then detail=detail.." | Free M818s added: "..trucks end
        checkpointRequested=true
    end
    for _,r in ipairs(t.merge and t.merge.records or {}) do r.regrouping=nil end
    ground.pendingZone=nil
    debugAck(t.request,success and "applied" or "rejected",detail)
end
function ground.zoneMergePoll(now,mutate)
    local t=ground.pendingZone
    if not t then return false end
    if t.loggedPhase~=t.phase then
        t.loggedPhase=t.phase
        if log then log("deploy zone replacement "..t.name.." "..t.phase) end
    end
    if t.phase=="prepare" then
        if not mutate then return false end
        if t.old then
            -- Re-check immediately before changing the group.
            local fresh,why=ground.siteMerge(t.records[1].site,t.records[1].zone)
            if not fresh or not ground.zoneVerified(t,true) then
                ground.zoneFinish(t,false,"Existing group unchanged: "..tostring(why or "native identity changed"));return false
            end
            -- Refresh positions from native observations before replacement.
            for i,u in ipairs(t.units) do
                local latest=fresh.units[u.name]
                if latest then t.units[i]=latest.unit end
            end
            t.old=fresh.groups[t.name];t.p=t.old.p
            pcall(function()t.old.group:destroy()end)
        end
        t.phase="clear";t.after=now+2;t.deadline=now+20
        return true
    elseif t.phase=="clear" then
        if not mutate then return false end
        if now>=t.after and ground.zoneAbsent(t) then
            Fleet.ground.spawn(country.id.CJTF_BLUE,t.name,t.units,t.p)
            t.phase="verify";t.after=now+2;t.deadline=now+20;return true
        elseif now>=t.deadline then
            if t.old and ground.zoneVerified(t,true) then
                ground.zoneFinish(t,false,"Native group did not retire; original equipment kept");return false
            end
            t.phase="rollbackClear";t.after=now+2;t.deadline=now+20
            ground.zoneRemove(t);return true
        end
    elseif t.phase=="verify" then
        if now>=t.after and ground.zoneVerified(t,false) then
            ground.zoneFinish(t,true,"Placed "..#t.additions.." units including support in the shared deploy zone group");return false
        elseif now>=t.deadline and mutate then
            -- A failed creation may have left some native objects. Clear the
            -- attempted replacement only, then restore the saved old group.
            ground.zoneRemove(t);t.phase="rollbackClear";t.after=now+2;t.deadline=now+20;return true
        end
    elseif t.phase=="rollbackClear" then
        if not mutate then return false end
        if now>=t.after and ground.zoneAbsent(t) then
            if not t.old then
                ground.zoneFinish(t,false,"Native placement failed; no supplies charged");return false
            end
            Fleet.ground.spawn(country.id.CJTF_BLUE,t.name,t.old.units,t.old.p)
            t.phase="rollbackVerify";t.after=now+2;t.deadline=now+20;return true
        elseif now>=t.deadline then
            ground.zoneRemove(t);t.after=now+2;t.deadline=now+20
            ground.say("Waiting for deploy zone recovery; saved equipment retained");return true
        end
    elseif t.phase=="rollbackVerify" then
        if now>=t.after and ground.zoneVerified(t,true) then
            ground.zoneFinish(t,false,"Expansion failed; original group restored, no supplies charged");return false
        elseif now>=t.deadline and mutate then
            ground.zoneRemove(t);t.phase="rollbackClear";t.after=now+2;t.deadline=now+20
            ground.say("Retrying deploy zone recovery; saved equipment retained");return true
        end
    end
    return false
end
function ground.observe()
    for _,r in ipairs(ground.records) do
        if r.alive and r.spawned and ground.recipes[r.recipe].staticFarp then
            ground.observeFarp(r)
        elseif r.alive and r.spawned and not r.recovering and not r.regrouping then
            local u=Unit.getByName(ground.name(r.id).." 1")
            if not u or not u:isExist() or u:getLife()<=0 then
                r.alive=false;r.health=0;r.relocation=nil;checkpointRequested=true
            else
                assert(u:getCoalition()==BLUE and u:getTypeName()==ground.recipes[r.recipe].native,"ground identity mismatch")
                local p=u:getPoint()
                local forward=u:getPosition().x
                local angle=(math.atan2(forward.z,forward.x)+2*math.pi)%(2*math.pi)
                local life=u:getLife()/u:getLife0()
                assert(point(p) and finite(angle) and finite(life),"ground observation unavailable")
                r.x=math.floor(p.x+0.5);r.z=math.floor(p.z+0.5)
                r.heading=math.min(6283,math.floor(angle*5000+0.5))
                -- Preserve observed damage metadata; native damage restoration
                -- is not assumed to exist. No free ledger repair on rehost.
                r.health=math.min(r.health,math.max(1,math.floor(life*10000)))
            end
        end
    end
end
function ground.snapshot()
    if ground.recovery then ground.finishRecovery(timer.getTime()) end
    ground.observe()
    local rows={}
    for i,r in ipairs(ground.records) do
        rows[i]=table.concat({r.id,r.site,r.recipe,r.alive and 1 or 0,r.x,r.z,r.heading,r.health},":")..(r.repairSpent and ":"..(r.salvage or 0)..":"..r.repairSpent or r.salvage and ":"..r.salvage or "")..(r.manualGroup and "@"..r.manualGroup or "")..(r.zone and "Z"..r.zone or "")..(r.alive and r.relocation and "!"..table.concat({r.relocation.x,r.relocation.z,r.relocation.heading},":") or "")
    end
    return #rows>0 and table.concat(rows,"|") or "none"
end
function ground.serviceCheck(b,r,q)
    if r and (ground.recipes[r.recipe].staticFarp or ground.recipes[r.recipe].farpSupport) then return nil,"Included FARP infrastructure cannot be recovered or repaired" end
    if not r or not r.alive or not r.spawned or r.recovering then return nil,"Equipment not recoverable" end
    local u=Unit.getByName(ground.name(r.id).." 1")
    if not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or u:getTypeName()~=ground.recipes[r.recipe].native then return nil,"Native identity unavailable" end
    local p=u:getPoint()
    if distance(p,b:getPoint())>ground.radius^2 or (not q.request and distance(p,{x=q.x,z=q.z})>100^2) then
        return nil,"Recovery requires equipment at Rayak"
    end
    local v=u:getVelocity()
    if not v or v.x*v.x+v.y*v.y+v.z*v.z>1 or (u.getPlayerName and u:getPlayerName()) then
        return nil,"Stop and leave the equipment before recovery"
    end
    return u
end
function ground.recoveryCheck(b,r,q)
    local u,why=ground.serviceCheck(b,r,q)
    if not u then return nil,why end
    local refund=ground.recoveryValue(r.recipe,r.health)
    if refund<1 then return nil,"Equipment has no recovery value" end
    return u,refund
end
function ground.repairAvailable()
    if not net or type(net.dostring_in)~="function" then return false end
    local ok,result=pcall(net.dostring_in,"mission","return type(a_unit_set_life_percentage)=='function' and 'yes' or 'no'")
    return ok and result=="yes"
end
function ground.repairCheck(b,r,q)
    local u,why=ground.serviceCheck(b,r,q)
    if not u then return nil,why end
    if not ground.repairAvailable() then return nil,"Native repair capability unavailable" end
    if r.health>=10000 then return nil,"Unit already at full condition" end
    local cost=ground.repairValue(r.recipe,r.health)
    if ground.available()<cost then return nil,"Insufficient supplies" end
    return u,cost
end
function ground.repair(b,q)
    local r=ground.records[q.recover]
    local u,cost=ground.repairCheck(b,r,q)
    if not u then ground.recoveryReply(q,"rejected",cost);return false end
    local ident=u:getID()
    if type(ident)~="number" or ident<1 or ident~=math.floor(ident) then ground.recoveryReply(q,"rejected","Invalid native identity");return false end
    local ok,result=pcall(net.dostring_in,"mission",string.format("if type(a_unit_set_life_percentage)=='function' then a_unit_set_life_percentage(%d,100); return 'ok' end return 'unavailable'",ident))
    local checked,full=pcall(function()return u:isExist() and u:getLife()>0 and u:getLife()>=u:getLife0() end)
    if not ok or result~="ok" or not checked or not full then
        ground.blocked=true;ground.recoveryReply(q,"review","Native repair not verified; no supply charge; construction paused");return true
    end
    r.health=10000
    if cost>0 then r.repairSpent=(r.repairSpent or 0)+cost end
    checkpointRequested=true
    ground.recoveryReply(q,"applied","Repaired #"..r.id.." | "..cost.." supplies pending save")
    return true
end
function ground.recoveryReply(q,result,detail)
    if q.batch then
        local batch=ground.groupService
        if not batch or batch.request~=q.request then return end
        if result=="applied" then
            batch.done=batch.done+1
            if batch.done==#batch.ids then
                debugAck(batch.request,"applied",batch.action.." completed for "..batch.done.." units; supplies pending save")
                ground.groupService=nil
            end
        else
            debugAck(batch.request,result=="review" and "review" or (batch.done>0 and "applied" or "rejected"),
                batch.action.." stopped after "..batch.done.."/"..#batch.ids.." units; "..detail)
            ground.groupService=nil
        end
    elseif q.request then debugAck(q.request,result,detail) else ground.say(detail) end
end
function ground.recordCount(first)
    if first.manualGroup then
        if first.manualGroup~=first.id then return 0 end
        local n=1
        while ground.records[first.id+n] and ground.records[first.id+n].manualGroup==first.id do n=n+1 end
        return n
    end
    return ground.recipes[first.recipe].size
end
function ground.startGroupService(b,q)
    local first=ground.records[q.group]
    local entry=first and ground.recipes[first.recipe]
    if not entry or entry.member~=1 or ground.recordCount(first)==0 then debugAck(q.request,"rejected","Unknown constructed group");return false end
    local ids,total={},0
    for i=first.id,first.id+ground.recordCount(first)-1 do
        local r=ground.records[i]
        if not r then debugAck(q.request,"rejected","Incomplete group");return false end
        if r.alive and (q.action~="repair" or r.health<10000) then
            local check=q.action=="repair" and ground.repairCheck or ground.recoveryCheck
            local u,value=check(b,r,{request=q.request})
            if not u then debugAck(q.request,"rejected","Member #"..i..": "..value);return false end
            total=total+value;ids[#ids+1]=i
        end
    end
    if #ids==0 or (q.action=="repair" and total>ground.available()) then
        debugAck(q.request,"rejected","No eligible members or insufficient supplies");return false
    end
    ground.groupService={request=q.request,action=q.action,ids=ids,done=0}
    return false
end
function ground.recover(b,q,now)
    local r=ground.records[q.recover]
    local u,refund=ground.recoveryCheck(b,r,q)
    if not u then ground.recoveryReply(q,"rejected",refund);return false end
    r.recovering=true
    local ok=pcall(function()u:destroy()end)
    if not ok then
        r.recovering=nil;ground.blocked=true
        ground.recoveryReply(q,"review","Recovery uncertain; construction paused")
        return true
    end
    ground.recovery={r=r,refund=refund,started=now,q=q}
    return true
end
function ground.finishRecovery(now)
    local job=ground.recovery
    if not job then return false end
    local r=job.r
    local u=Unit.getByName(ground.name(r.id).." 1")
    if not u or not u:isExist() then
        r.alive=false;r.health=0;r.relocation=nil;r.salvage=job.refund;r.recovering=nil
        ground.recovery=nil;checkpointRequested=true
        ground.recoveryReply(job.q,"applied","Recovered #"..r.id.." | "..job.refund.." supplies pending save")
    elseif now-job.started>10 then
        r.recovering=nil;ground.recovery=nil;ground.blocked=true
        ground.recoveryReply(job.q,"review","Recovery uncertain; no refund, construction paused")
    end
    return true
end
-- Native DCS supplier objects; automatic provisioning runs only once on a
-- new individual construction, never on loss, recovery, or rehost.
function ground.hasAmmoSupplier(r)
    for _,candidate in ipairs(ground.records) do
        if candidate.alive and candidate.spawned and ground.recipes[candidate.recipe].native=="M 818" then
            local u=Unit.getByName(ground.name(candidate.id).." 1")
            if u and u:isExist() and u:getLife()>0 and u:getCoalition()==BLUE and distance(r,u:getPoint())<=ground.ammoRange^2 then return true end
        end
    end
    return false
end
function ground.provisionAmmo(b,r)
    if ground.hasAmmoSupplier(r) then return end
    local recipe=ground.recipes.ammo_truck
    if #ground.records>=ground.buildLimit() or ground.siteAvailable(r.site)<recipe.points then
        ground.say("No construction slot for the free ammunition truck");return
    end
    local desc=Unit.getDescByName(recipe.native)
    if not desc or desc.category~=Unit.Category.GROUND_UNIT then ground.say("Native ammunition truck unavailable");return end
    -- Bounded generic placement search using the same game-object safety
    -- checks as ordinary construction. No relocation of existing objects.
    for _,offset in ipairs({{60,0},{-60,0},{0,60},{0,-60},{90,90},{-90,90},{90,-90},{-90,-90}}) do
        local p={x=r.x+offset[1],y=0,z=r.z+offset[2]}
        if ground.sitePosition(b,p,desc,false,r.site) then
            local truck={id=#ground.records+1,site=r.site,recipe="ammo_truck",alive=true,x=p.x,z=p.z,heading=0,health=10000}
            local ok,why=ground.spawn(b,{truck},false)
            if ok then
                ground.records[#ground.records+1]=truck
                checkpointRequested=true
                ground.say("Shared ammunition truck #"..truck.id.." | "..recipe.points.." supplies")
            else ground.say("Ammunition truck refused: "..why) end
            return
        end
    end
    ground.say("No safe ammunition truck placement; use deploy ammo_truck at a suitable location")
end
-- Included service package uses the ordinary persisted native ground records.
-- A destroyed component remains destroyed; a rehost never adds a second set.
function ground.addFarpSupport(b,now)
    local existing={}
    for _,r in ipairs(ground.records) do
        if ground.recipes[r.recipe].farpSupport then existing[r.site]=true end
    end
    for _,r in ipairs(ground.records) do
        local site=5000+r.id
        if ground.recipes[r.recipe].staticFarp and not existing[site] and ground.liveFarp(r.id) and now>=(r.supportRetry or 0) then
            r.supportRetry=now+60
            if #ground.records+3>ground.buildLimit() then ground.say("FARP "..r.id..": service record limit reached");return false end
            local pending,placed={},{}
            for j,k in ipairs(ground.packages.farp_support) do
                local desc=Unit.getDescByName(ground.recipes[k].native)
                if not desc or desc.category~=Unit.Category.GROUND_UNIT then ground.say("FARP "..r.id..": service model unavailable");return false end
                local rad=footprint(desc,10)
                local selected
                for i=0,15 do
                    local angle=i*math.pi/8
                    local p={x=math.floor(r.x+125*math.cos(angle)+0.5),y=0,z=math.floor(r.z+125*math.sin(angle)+0.5)}
                    local good=ground.sitePosition(b,p,desc,false,site,true)
                    for _,q in ipairs(placed) do if distance(p,q)<(rad+q.rad+4)^2 then good=false;break end end
                    if good then p.rad=rad;selected=p;break end
                end
                if not selected then ground.say("FARP "..r.id..": no clear service vehicle placement");return false end
                placed[#placed+1]=selected
                pending[j]={id=#ground.records+j,site=site,recipe=k,alive=true,x=selected.x,z=selected.z,heading=0,health=10000}
            end
            local ok,why=ground.spawn(b,pending,false)
            if not ok then ground.say("FARP "..r.id.." service package: "..why);return true end
            for _,u in ipairs(pending) do ground.records[#ground.records+1]=u end
            checkpointRequested=true
            ground.say("FARP "..r.id..": included native service equipment registered")
            return true
        end
    end
    return false
end
-- Aircraft warehouse checks precede renewable game fuel/ammunition. Native
-- ground crew availability itself remains a simulator decision.
function ground.pollFarpService(now)
    if now<(ground.nextFarpService or 0) or not depot.ready or depot.blocked then return end
    ground.nextFarpService=now+60
    local supports={}
    for _,r in ipairs(ground.records) do
        if ground.recipes[r.recipe].farpSupport and r.alive and r.spawned then
            local origin=ground.records[r.site-5000]
            local u=Unit.getByName(ground.name(r.id).." 1")
            if origin and u and u:isExist() and u:getLife()>0 and u:getCoalition()==BLUE and distance(u:getPoint(),origin)<=150^2 then
                supports[origin.id]=supports[origin.id] or {}
                local recipe=ground.recipes[r.recipe]
                supports[origin.id][recipe.serviceRole>0 and recipe.serviceRole or recipe.member]=true
            end
        end
    end
    for _,r in ipairs(ground.records) do
        if ground.recipes[r.recipe].staticFarp and ground.liveFarp(r.id) then
            local ok,err=pcall(function()
                local a=assert(Airbase.getByName(ground.farpName(r.id)))
                local w=assert(a:getWarehouse())
                local inv=assert(w:getInventory())
                assert(type(inv.aircraft)=="table" and type(inv.weapon)=="table","warehouse categories unavailable")
                for _,n in pairs(inv.aircraft) do assert(n==0,"unexpected FARP aircraft stock") end
                for _,model in pairs(fleet.records) do assert(w:getItemCount(model.kind)==0,"unexpected FARP airframe count") end
                local service=supports[r.id] or {}
                if service[2] then
                    local n=w:getLiquidAmount(0)
                    assert(finite(n) and n>=0,"native jet fuel count unavailable")
                    if n<100000 then
                        w:setLiquidAmount(0,100000)
                        assert(w:getLiquidAmount(0)>=100000,"native fuel refill not verified")
                    end
                end
                if service[3] then depot.service(w) end
            end)
            if not ok then
                if not r.serviceWarned then warn("FARP "..r.id.." servicing not verified: "..tostring(err));r.serviceWarned=true end
            else r.serviceWarned=nil end
        end
    end
end
-- Temporary Blue-only placement guides. Replace the previous guide rather
-- than accumulating map clutter; use a separate range of native markup IDs.
ground.guides={}
function ground.clearGuides()
    local remaining={}
    for _,id in ipairs(ground.guides) do
        local ok=pcall(trigger.action.removeMark,id)
        if not ok then remaining[#remaining+1]=id end
    end
    ground.guides=remaining
    return #remaining==0
end
function ground.drawGuide(origin,radius,excluded,label)
    if not point(origin) or #ground.guides>=12 then return end
    local id=780000+#ground.guides
    local pos={x=origin.x,y=0,z=origin.z}
    local color=excluded and {1,0.3,0.25,0.95} or {0.2,0.95,0.45,0.95}
    local fill={color[1],color[2],color[3],0.08}
    ground.guides[#ground.guides+1]=id
    local ok,err=pcall(trigger.action.circleToAll,BLUE,id,pos,radius,color,fill,1,true)
    if not ok then warn("construction guide circle: "..tostring(err));return end
    local textId=id+1
    ground.guides[#ground.guides+1]=textId
    pcall(trigger.action.textToAll,BLUE,textId,{x=pos.x+radius,y=0,z=pos.z},color,{0,0,0,0.65},12,true,label)
end
function ground.showRanges(b,q)
    if not ground.clearGuides() then return end
    ground.guideExpiry=timer.getTime()+90
    if q.farp then
        local origin=ground.liveFarp(q.farp)
        if origin then
            ground.drawGuide(origin,1000,false,"FARP "..q.farp.." - maximum 1000 m")
            ground.drawGuide(origin,150,true,"FARP "..q.farp.." - keep outside 150 m")
        end
    elseif q.recipe=="farp" and distance(q,b:getPoint())>ground.radius^2 then
        ground.drawGuide(b:getPoint(),ground.radius,false,"Rayak construction area - 2000 m")
        if ground.fieldRangeGuides then ground.fieldRangeGuides(q) end
    else
        ground.drawGuide(b:getPoint(),ground.radius,false,"Rayak construction area - 2000 m")
    end
    if #ground.guides>0 then
        ground.say("F10 placement guide shown for 90 seconds; use clear, suitable terrain inside green and outside red")
    end
end
function ground.guideRejected(b,q)
    local ok,err=pcall(ground.showRanges,b,q)
    if not ok then warn("construction range guide: "..tostring(err)) end
end
-- Search each game component independently. The complete package is
-- still verified and charged as a single native construction transaction.
function ground.planPositions(b,q,site,package,fieldCargo)
    local spacing,radius,heading=q.spacing or 70,q.radius or 300,q.heading or 0
    local radians=heading*math.pi/180
    local candidates={{x=math.floor(q.x+0.5),z=math.floor(q.z+0.5)}}
    if radius>0 then
        local rings=math.min(8,math.max(1,math.ceil(radius/20)))
        for ring=1,rings do
            local r=radius*ring/rings
            local samples=math.min(24,math.max(8,math.ceil(2*math.pi*r/35)))
            for i=0,samples-1 do
                local a=radians+2*math.pi*i/samples
                candidates[#candidates+1]={x=math.floor(q.x+math.cos(a)*r+0.5),z=math.floor(q.z+math.sin(a)*r+0.5)}
            end
        end
    end
    local records,work,placed={},{},{}
    for i,k in ipairs(package) do
        local recipe=ground.recipes[k]
        local record={id=#ground.records+i,site=site,recipe=k,alive=true,
            x=candidates[1].x,z=candidates[1].z,heading=math.min(6283,math.floor(radians*5000+0.5)),health=10000}
        records[i]=record
        if recipe.staticFarp then
            if #package~=1 then return nil,"unexpected FARP package" end
            return records
        end
        local desc=Unit.getDescByName(recipe.native)
        if not desc or desc.category~=Unit.Category.GROUND_UNIT then return nil,"model unavailable: "..recipe.native end
        work[#work+1]={record=record,desc=desc,rad=footprint(desc,10),index=i}
    end
    -- Larger objects first, but record order and package IDs stay unchanged.
    table.sort(work,function(a,b)if a.rad==b.rad then return a.index<b.index end return a.rad>b.rad end)
    for _,item in ipairs(work) do
        local selected
        for _,candidate in ipairs(candidates) do
            local p={x=candidate.x,y=0,z=candidate.z}
            local available=distance(p,q)<=(radius+1)^2 and (not fieldCargo or distance(p,q)>=35^2)
            for _,other in ipairs(placed) do
                if distance(p,other)<math.max(spacing,item.rad+other.rad+4)^2 then available=false;break end
            end
            if available and ground.sitePosition(b,p,item.desc,false,site,false,fieldCargo) then selected=p;break end
        end
        if not selected then return nil,"no clear position for "..ground.recipes[item.record.recipe].native.." (try a larger search radius, smaller spacing or another marker)" end
        selected.rad=item.rad;placed[#placed+1]=selected
        item.record.x=selected.x;item.record.z=selected.z
    end
    return records
end
ground.drafts={}
ground.draftMarks={}
ground.draftSerial=0
-- A movement order only. The existing territory census owns the hold and transfer.
function ground.captureOrder(b,q,now)
    if q.dispatchUntil and now>=q.dispatchUntil then
        ground.say("M113 #"..q.vehicle.." route not ready. Retry with capture "..q.vehicle)
        return false
    end
    local target,best
    for _,s in pairs(territoryCapture.byId) do
        if garrison.inside(s,q) then
            local d=distance(s,q)
            if not best or d<best or (d==best and s.id<target.id) then target,best=s,d end
        end
    end
    if not target then ground.say("Place capture inside a site boundary");return false end
    if target.owner=="blue" then ground.say(target.name.." already belongs to Blue");return false end
    local surface=land.getSurfaceType({x=q.x,y=q.z})
    if surface~=1 and surface~=4 then ground.say("Choose open ground or a road inside "..target.name);return false end
    local r
    if q.vehicle then
        r=ground.records[q.vehicle]
        if not r or r.recipe~="m113" or not r.alive or not r.spawned or r.recovering then
            ground.say("Select a live standalone M113 ID from Ground forces");return false
        end
    else
        local cost=ground.recipes.m113.points
        if ground.available()<cost or #ground.records>=ground.buildLimit() then
            ground.say("Need "..cost.." Rayak supplies and a free ground slot, or use capture <ID>");return false
        end
        local p=b:getPoint()
        local records
        for i=0,3 do
            local a=i*math.pi/2
            records=ground.planPositions(b,{x=p.x+1200*math.cos(a),z=p.z+1200*math.sin(a),radius=60},ground.hq,ground.packages.m113)
            if records then break end
        end
        if not records then ground.say("No clear departure at Rayak. Deploy an M113 manually and use capture <ID>");return false end
        local ok,why=ground.spawn(b,records,false)
        if not ok then ground.say("Dispatch failed: "..tostring(why));return true end
        r=records[1];ground.records[r.id]=r;checkpointRequested=true
        ground.say("Deployed M113 #"..r.id.." at Rayak for "..cost.." supplies; movement order pending")
        -- One native mutation per poll. Reuse the purchased vehicle on the next
        -- safe tick rather than assuming its controller is already available.
        q.vehicle=r.id;q.dispatchUntil=now+20
        table.insert(ground.queue,1,q)
        return true
    end
    local ok,result=pcall(function()
        local u=Unit.getByName(ground.name(r.id).." 1")
        if not u or not u:isExist() then return "waiting" end
        if u:getLife()<=0 or u:getCoalition()~=BLUE or
            u:getTypeName()~=ground.recipes.m113.native or u:getPlayerName() then return "invalid" end
        local group=u:getGroup()
        if not group or not group:isExist() then return "waiting" end
        if group:getName()~=ground.name(r.id) or group:getSize()~=1 then return "invalid" end
        local controllerOK,controller=pcall(group.getController,group)
        if not controllerOK or not controller then return "waiting" end
        local p=u:getPoint()
        local points=Fleet.ground.movementRoute(p,q,12,true)
        return controller:setTask({id="Mission",params={route={points=points}}})~=false and "issued" or "rejected"
    end)
    if ok and result=="waiting" then
        q.dispatchUntil=q.dispatchUntil or now+20
        table.insert(ground.queue,1,q)
        return false
    elseif ok and result=="issued" then
        ground.say("M113 #"..r.id.." ordered to "..target.name..". Hold clear ground for 20 seconds. Track on Map.")
    else
        if not ok then warn("capture route: "..tostring(result)) end
        ground.say("No confirmed route. Check M113 #"..r.id.." is unoccupied, then retry with capture "..r.id)
    end
    return true
end

function ground.closeDraft(id)
    local draft=ground.drafts[id]
    if not draft then return end
    ground.drafts[id]=nil
    for _,mark in ipairs(draft.marks) do
        ground.draftMarks[mark]=nil
        ground.consume(mark)
    end
end
function ground.expireDrafts(now)
    for id,draft in pairs(ground.drafts) do
        if now>=draft.expires then ground.closeDraft(id);ground.say("Construction plan "..id.." expired") end
    end
end
function ground.openDraft(q)
    local count=0
    for _ in pairs(ground.drafts) do count=count+1 end
    if count>=4 then ground.say("Four construction plans already open; confirm or cancel one");return end
    ground.draftSerial=ground.draftSerial+1
    if ground.draftSerial>10000 then ground.say("Construction plan ID limit reached");return end
    local id=ground.draftSerial
    local draft={q=q,expires=timer.getTime()+180,marks={}}
    q.spacing=70;q.radius=300;q.heading=0
    ground.drafts[id]=draft
    local function add(offset,text)
        local mark=790000+id*2+#draft.marks
        draft.marks[#draft.marks+1]=mark
        ground.draftMarks[mark]=id
        local ok,err=pcall(trigger.action.markToCoalition,mark,text,{x=q.x+offset,y=0,z=q.z},BLUE,false,"")
        if not ok then warn("construction settings marker: "..tostring(err)) end
    end
    add(-40,"build "..id.." spacing=70 radius=300 heading=0")
    add(40,"build "..id.." action=review")
    ground.say("Plan "..id.." for "..q.recipe..": edit the settings marker, then change action=review to action=confirm; or action=cancel. No supplies spent yet. Expires in 180 seconds.")
    ground.say("Fallback: create a new Blue marker with build "..id.." spacing=70 radius=300 heading=0 or build "..id.." action=confirm")
end
function ground.editDraft(id,text)
    local draft=ground.drafts[id]
    if not draft then ground.say("Construction plan missing or expired");return end
    local action=text:match("^action=(%w+)$")
    if action=="review" then return end
    if action=="cancel" then ground.closeDraft(id);ground.say("Construction plan cancelled");return end
    if action=="confirm" then
        if ground.blocked or #ground.queue>=8 then ground.say("Construction unavailable; retry confirmation");return end
        ground.queue[#ground.queue+1]=draft.q
        ground.closeDraft(id)
        ground.say("Queued configured deployment; awaiting safe mission tick")
        return
    end
    local spacing,radius,heading=text:match("^spacing=(%d+)%s+radius=(%d+)%s+heading=(%d+)$")
    spacing,radius,heading=tonumber(spacing),tonumber(radius),tonumber(heading)
    if not spacing or spacing<20 or spacing>200 or not radius or radius<0 or radius>500 or not heading or heading>359 then
        ground.say("Use spacing=20-200 radius=0-500 heading=0-359 in that order, or action=confirm/cancel")
        return
    end
    draft.q.spacing=spacing;draft.q.radius=radius;draft.q.heading=heading
    ground.say("Plan "..id.." settings: spacing "..spacing.." m, search "..radius.." m, heading "..heading.." degrees")
end
-- Collect only unspawned surviving air-defence records. Rehost restores a
-- single native group per supply site without deleting live groups or merging
-- damage/ammo in an active session. Ordinary groups use their original batches.
function ground.restoreRecords(first,records)
    if first.zone then
        local out={}
        for _,r in ipairs(ground.records) do
            if r.alive and not r.spawned and r.site==first.site and r.zone==first.zone then out[#out+1]=r end
        end
        return out
    end
    if ground.recipes[first.recipe].airDefence then
        local out={}
        for _,r in ipairs(ground.records) do
            if r.alive and not r.spawned and r.site==first.site and not r.zone and ground.recipes[r.recipe].airDefence then out[#out+1]=r end
        end
        return out
    end
    local out={}
    for _,r in ipairs(records) do
        if not ground.recipes[r.recipe].airDefence and not r.spawned then out[#out+1]=r end
    end
    return out
end
-- Paid neutral-site game charters. The temporary vehicle is not a fleet asset.
-- Only a verified native arrival produces the persistent four-unit team.
ground.captureJobs={}
ground.resumeJobs={}
function ground.buildLimit()
    local free=ground.limit
    for _ in pairs(ground.resumeJobs) do free=free-4 end
    for _ in pairs(ground.captureJobs) do free=free-4 end
    return free
end

function ground.splitCharters(raw)
    local cargo,jobs=(raw or ""):match("^([^~]+)~([^~]+)$")
    if not cargo then return nil end
    local queue={}
    if jobs~="none" then
        for row in jobs:gmatch("[^|]+") do
            local request,site,mode,age,coords=row:match("^([a-f0-9]+):(%d+):(%a+):(%d+):(.+)$")
            site,age=tonumber(site),tonumber(age)
            if not site or #request~=32 or not territoryCapture.byId[site] or queue[site] or age>14400 or (mode~="ground" and mode~="air") then return nil end
            local points={}
            for x,z in coords:gmatch("(%-?%d+):(%-?%d+)") do
                points[#points+1]={x=tonumber(x),z=tonumber(z)}
            end
            if #points<1 or #points>13 then return nil end
            queue[site]={request=request,charter=site,air=mode=="air",age=age,origin=table.remove(points,1),via=points,wire=row}
        end
    end
    return cargo,queue
end

function ground.charterSnapshot(now)
    local rows={}
    for _,q in pairs(ground.resumeJobs) do rows[#rows+1]=q.wire end
    for id,j in pairs(ground.captureJobs) do
        local age=math.floor(now-j.started)+(j.age or 0)
        if (j.confirmed or j.resuming) and j.position and not j.deployed and not j.missing and age<=14400 then
            local row={j.request,id,j.air and "air" or "ground",age}
            local function append(p)
                row[#row+1]=math.floor(p.x+0.5)
                row[#row+1]=math.floor(p.z+0.5)
            end
            append(j.position)
            if j.air and j.plan then
                for i=j.nextPoint,#j.plan-1 do append(j.plan[i]) end
            end
            rows[#rows+1]=table.concat(row,":")
        end
    end
    table.sort(rows)
    return #rows>0 and table.concat(rows,"|") or "none"
end

-- Non-combat game charter route, using sampled native simulator terrain.
function ground.charterRoute(start,dest,via)
    local nodes={{x=start.x,z=start.z,y=start.y}}
    if via==nil then
        local n=math.max(1,math.min(13,math.ceil(math.sqrt(distance(start,dest))/20000)))
        for i=1,n-1 do nodes[#nodes+1]={x=start.x+(dest.x-start.x)*i/n,z=start.z+(dest.z-start.z)*i/n} end
    else
        for _,p in ipairs(via) do nodes[#nodes+1]={x=p.x,z=p.z} end
    end
    nodes[#nodes+1]={x=dest.x,z=dest.z,y=dest.y}
    local cruise=math.max(start.y or 0,dest.y or 0)
    for i=1,#nodes-1 do
        local a,b=nodes[i],nodes[i+1]
        local n=math.max(1,math.min(100,math.ceil(math.sqrt(distance(a,b))/2000)))
        for k=0,n do
            local f=k/n
            local y=land.getHeight({x=a.x+(b.x-a.x)*f,y=a.z+(b.z-a.z)*f})
            if not finite(y) then return nil end
            cruise=math.max(cruise,y+300)
        end
    end
    local hold={id="WrappedAction",number=1,enabled=true,auto=false,params={action={id="Option",params={name=AI.Option.Air.id.ROE,value=AI.Option.Air.val.ROE.WEAPON_HOLD}}}}
    local route={}
    for i,p in ipairs(nodes) do
        local tasks={hold}
        if i==#nodes then tasks[2]={id="Land",number=2,enabled=true,auto=false,params={point={x=dest.x,y=dest.z},durationFlag=true,duration=300}} end
        p.y=cruise
        route[i]={x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=55,type="Turning Point",action="Turning Point",task={id="ComboTask",params={tasks=tasks}}}
    end
    return route,nodes
end
function ground.editCharterRoute(q)
    local j=ground.captureJobs[q.routeSite]
    if not j or not j.air or not j.confirmed or j.deployed or j.request~=q.job or j.revision~=q.revision or j.nextPoint~=q.nextPoint then
        debugAck(q.request,"rejected","Charter route changed or no longer active; refresh route");return false
    end
    local u,_,_,g=Fleet.aircraft.lookup(j.group,j.name,j.model,BLUE)
    if not u or u:getID()~=j.unitId or g:getID()~=j.groupId or not u:inAir() or distance(u:getPoint(),j.dest)<500^2 then
        debugAck(q.request,"rejected","Charter unavailable or already landing");return false
    end
    local p=u:getPoint()
    local route,nodes=ground.charterRoute(p,j.dest,q.waypoints)
    if not route then debugAck(q.request,"rejected","Game terrain route unavailable");return false end
    route[1].alt=p.y;nodes[1].y=p.y
    local c=g:getController()
    if not c or c:setTask({id="Mission",params={route={points=route}}})==false then
        debugAck(q.request,"rejected","Native flight controller refused route");return false
    end
    j.plan=nodes;j.position=p;j.nextPoint=2;j.revision=j.revision+1
    debugAck(q.request,"applied","Live charter waypoints updated; original landing retained")
    return true
end
function ground.publishCharterRoutes(now)
    if now<(ground.charterReportAt or 0) then return end
    ground.charterReportAt=now+5
    local seconds=campaignOffset+math.floor(now-started)
    local journeys={}
    local ids={}
    local function xyz(p)return table.concat({math.floor(p.x+0.5),math.floor(p.z+0.5),math.floor(p.y or 0)},":") end
    for id,j in pairs(ground.captureJobs) do
        if j.position then
            local phase=j.deployed and "deployed" or j.missing and "missing" or not j.confirmed and "pending" or j.landing and "landing" or "moving"
            journeys[#journeys+1]=table.concat({id,j.air and "air" or "ground",phase,math.floor(j.position.x),math.floor(j.position.z)},":")
        end
        if j.air and j.plan and j.position then
            local nodes={}
            for _,p in ipairs(j.plan) do nodes[#nodes+1]=xyz(p) end
            local status=not j.confirmed and "pending" or j.missing and "missing" or j.landing and "landing" or "flying"
            log("capture route "..debugSession.." "..seconds.." "..id.." "..j.request.." "..j.revision.." "..status.." "..j.nextPoint.." "..xyz(j.position).." "..table.concat(nodes,","))
            ids[#ids+1]=j.request
        end
    end
    log("blue journeys "..debugSession.." "..seconds.." "..(#journeys>0 and table.concat(journeys,"|") or "none"))
    log("capture routes "..debugSession.." "..seconds.." "..(#ids>0 and table.concat(ids,",") or "none"))
end
-- Depart from an eligible friendly staging point. An airborne charter
-- needs an airfield. A ground charter can also use a held outpost.
function ground.charterSource(target,air)
    local best,closest=nil,math.huge
    for _,site in ipairs(territoryMap.sites) do
        if site.owner=="blue" and (site.kind=="airbase" or (not air and site.kind=="outpost"))
            and not (Fleet and Fleet.services and Fleet.services.closed(site.id,"w")) then
            local d=distance(site,target)
            if d<closest or (d==closest and site.id<best.id) then best=site;closest=d end
        end
    end
    return best
end

function ground.captureCharter(b,q,now)
    local function reject(message)
        if q.origin then
            if not q.warned then ground.say("Paid capture waiting: "..message);q.warned=true end
        else debugAck(q.request,"rejected",message) end
    end
    local s=territoryCapture.byId[q.charter]
    if not s or s.owner~="neutral" or ground.captureJobs[q.charter] or (not q.origin and ground.resumeJobs[q.charter]) then
        reject("Select an unassigned neutral site");return false
    end
    local active=0
    for _ in pairs(ground.captureJobs) do active=active+1 end
    for id in pairs(ground.resumeJobs) do if id~=q.charter then active=active+1 end end
    if active>=4 then reject("Capture charter capacity reached; wait for an arrival");return false end
    if #ground.records+4*(active+1)>ground.limit then reject("No ground record slots");return false end
    local rs,ps=garrison.airfield(s)
    local dest=rs and garrison.position({site=s},1,{},rs,ps)
    if not dest then reject("No suitable game arrival point at this site");return false end
    local source=ground.charterSource(s,q.air)
    if not source and not q.origin then reject("No staging warehouse available");return false end
    local home=q.origin or (source.id==ground.hq and b:getPoint() or {x=source.x,z=source.z})
    local name="Stasi Blue Capture "..q.charter.." "..q.request:sub(1,12)
    local unit=name.." 1"
    local model=q.air and "UH-1H" or ground.recipes.m113.native
    local info=Unit.getDescByName(model)
    if not info then reject("Charter model unavailable");return false end
    local ok,result,plan,position
    if q.air then
        -- Hired helicopter is not a player airframe or native warehouse slot.
        -- Begin as an already airborne charter and land at the game point.
        local p={x=home.x,y=math.max(home.y or 0,land.getHeight({x=home.x,y=home.z}))+300,z=home.z}
        local route
        route,plan=ground.charterRoute(p,dest,q.via)
        if not route then reject("Game terrain route unavailable");return false end
        p.y=route[1].alt;position=p
        local speed=55
        ok,result=Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.HELICOPTER,{name=name,x=p.x,y=p.z,task="Transport",route={points=route},
            units={{name=unit,type=model,x=p.x,y=p.z,alt=p.y,speed=speed,heading=math.atan2(dest.z-p.z,dest.x-p.x),skill="Excellent",
                payload={pylons={},fuel=info.fuelMassMax or 500,flare=0,chaff=0,gun=0}}}})
    else
        local rec
        if q.origin then
            rec=ground.planPositions(b,{x=home.x,z=home.z,radius=100},ground.hq,ground.packages.m113,true)
        end
        if not q.origin then
            for attempt=1,2 do
                local offset=math.min(1200,(source.radius or 1000)*0.6)
                for i=0,3 do
                    local a=i*math.pi/2
                    rec=ground.planPositions(b,{x=home.x+offset*math.cos(a),z=home.z+offset*math.sin(a),radius=60},source.id,ground.packages.m113)
                    if rec then break end
                end
                if rec or source.id==ground.hq or (Fleet and Fleet.services and Fleet.services.closed(ground.hq,"w")) then break end
                source=territoryCapture.byId[ground.hq];home=b:getPoint()
            end
        end
        if not rec then reject("No clear game departure point");return false end
        local p={x=rec[1].x,z=rec[1].z};p.y=land.getHeight({x=p.x,y=p.z})
        position=p
        ok,result=Fleet.ground.spawn(country.id.CJTF_BLUE,name,{{name=unit,type=model,x=p.x,y=p.z,heading=0,skill="Average",playerCanDrive=false}},p,dest,12)
    end
    ground.captureJobs[q.charter]={request=q.request,site=q.charter,group=name,name=unit,model=model,air=q.air,dest=dest,started=now,accepted=ok and result~=nil,plan=plan,position=position,revision=1,nextPoint=2,resuming=q.origin~=nil,age=q.age or 0,source=source and source.name or "Resumed"}
    log("game capture charter "..q.charter.." pending")
    -- Native addGroup can be asynchronous. Do not charge or query handles here.
    return true
end
function ground.capturePoll(b,now)
    for id,q in pairs(ground.resumeJobs) do
        if territoryCapture.byId[id].owner~="neutral" then
            ground.resumeJobs[id]=nil;checkpointRequested=true
            ground.say("Capture cancelled: "..territoryCapture.byId[id].name.." is no longer neutral")
        elseif now>=(q.retry or 0) then
            q.retry=now+30
            if ground.captureCharter(b,q,now) then ground.resumeJobs[id]=nil;return true end
        end
    end
    for id,j in pairs(ground.captureJobs) do
        local s=territoryCapture.byId[id]
        if now-j.started>=5 then
            local checked,u,why,absent,g=pcall(Fleet.aircraft.lookup,j.group,j.name,j.model,BLUE)
            if not checked then return false end
            if not j.confirmed then
                if u then
                    j.confirmed=true;j.unitId=u:getID();j.groupId=g:getID()
                    j.position=u:getPoint()
                    if j.resuming then
                        checkpointRequested=true
                        ground.say("Paid capture resumed for "..s.name)
                    else debugAck(j.request,"applied","Capture charter from "..j.source.." to "..s.name.."; charge pending save") end
                    log("game capture charter "..id.." travelling")
                    return true
                elseif now-j.started>=40 then
                    if j.resuming then
                        ground.say("Could not verify restored capture at "..s.name..". Check DCS before reordering.")
                        checkpointRequested=true
                    else debugAck(j.request,j.accepted and absent and "rejected" or "review","Capture charter native launch not verified") end
                    ground.captureJobs[id]=nil
                    return true
                end
            elseif not u or u:getID()~=j.unitId or g:getID()~=j.groupId or u:getLife()<=0 then
                j.missing=j.missing or now
                if now-j.missing>=10 then
                    ground.captureJobs[id]=nil
                    checkpointRequested=true
                    ground.say("Capture charter "..id.." no longer present")
                end
            else
                j.missing=nil
                local p=u:getPoint()
                j.position=p
                if j.air and j.plan then
                    j.position=p;j.landing=not u:inAir() or distance(p,j.dest)<500^2
                    while j.nextPoint<#j.plan and distance(p,j.plan[j.nextPoint])<750^2 do j.nextPoint=j.nextPoint+1 end
                end
                if j.deployed or not s or s.owner=="red" or now-j.started+j.age>14400 then
                    -- Only retire the same verified, unoccupied temporary group.
                    -- If airborne, leave it alone until native landing/loss.
                    if not u:inAir() and Fleet.aircraft.stationary(u,2) and #g:getUnits()==1 then
                        g:destroy();ground.captureJobs[id]=nil;return true
                    end
                elseif garrison.inside(s,p) and distance(p,j.dest)<150^2 and Fleet.aircraft.stationary(u,2) then
                    if #ground.records+4<=ground.limit then
                        local rec=ground.planPositions(b,{x=p.x,z=p.z,radius=100,spacing=30},ground.hq,ground.packages.capture_team,true)
                        local inside=rec~=nil
                        for _,r in ipairs(rec or {}) do if not garrison.inside(s,r) then inside=false end end
                        if inside then
                            local ok=ground.spawn(b,rec,false,true)
                            if ok then
                                for _,r in ipairs(rec) do ground.records[r.id]=r end
                                j.deployed=true;checkpointRequested=true
                                ground.say("Capture team arrived at "..s.name.."; normal capture rules apply")
                                g:destroy();ground.captureJobs[id]=nil
                                return true
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end
function ground.poll(b,now,mutate)
    -- Construction and control are exclusively Commander requests.
    if #ground.guides>0 and now>=(ground.guideExpiry or 0) then
        if not ground.clearGuides() then ground.guideExpiry=now+10 end
    end
    if ground.pendingZone then return ground.zoneMergePoll(now,mutate or ground.pendingZone.phase~="prepare") end
    if ground.finishRecovery(now) then return true end
    ground.observe()
    if ground.blocked then
        if #ground.queue>0 then ground.say("Queued deployment cancelled: construction paused after native verification failure") end
        if ground.groupService then
            debugAck(ground.groupService.request,"review","Group servicing paused")
            ground.groupService=nil
        end
        for _,q in ipairs(ground.queue) do if q.request then ground.recoveryReply(q,"rejected","Construction paused") end end
        ground.queue={};return false
    end
    if not mutate then return false end
    if ground.capturePoll(b,now) then return true end
    local i=1
    while i<=#ground.records do
        local first=ground.records[i]
        local count=ground.recordCount(first)
        local records,missing={},false
        for j=1,count do
            local r=ground.records[i+j-1]
            records[j]=r
            if r.alive and not r.spawned then missing=missing or r end
        end
        if missing then
            if now>=(first.retry or 0) then
                local restore=ground.restoreRecords(missing,records)
                local ok,why=ground.spawn(b,restore,true)
                if not ok then first.retry=now+30;ground.say("Restore "..first.id..": "..why) end
                return true
            end
            return false
        end
        i=i+count
    end
    if ground.groupService then
        local batch=ground.groupService
        local q={recover=batch.ids[batch.done+1],request=batch.request,batch=true}
        if batch.action=="repair" then return ground.repair(b,q) end
        return ground.recover(b,q,now)
    end
    if #ground.queue==0 then return false end
    local q=table.remove(ground.queue,1)
    if q.zone or q.manual or q.move or q.relocate or q.charter or q.routeSite or q.fireUnit then
        local ok,result=pcall(function()
            if q.zone then return ground.zoneDeploy(b,q) elseif q.fireUnit then return ground.fireOrder(q) elseif q.routeSite then return ground.editCharterRoute(q) elseif q.charter then return ground.captureCharter(b,q,now) elseif q.manual then return ground.manualDeploy(b,q) elseif q.relocate then return ground.manualRelocate(b,q) else return ground.manualMove(q) end
        end)
        if not ok then
            debugAck(q.request,"review","Native map command outcome uncertain; inspect the map before retrying")
            warn("Commander ground request: "..tostring(result));return true
        end
        return result
    end
    if q.unitCargo then
        if ground.unloadUnitCargo then return ground.unloadUnitCargo(b,q) end
        return false
    end
    if q.capture then
        local ok,result=pcall(ground.captureOrder,b,q,now)
        if not ok then warn("capture dispatch: "..tostring(result));ground.say("Dispatch error. Check Ground forces before retrying");return true end
        return result
    end
    if q.group then return ground.startGroupService(b,q) end
    if q.recover then
        if q.action=="repair" then return ground.repair(b,q) end
        return ground.recover(b,q,now)
    end
    if not q.farp and q.recipe~="farp" and distance(q,b:getPoint())>ground.radius^2 then
        ground.say("Deployment outside Rayak construction area (2 km); use local FARP supplies or move the marker");ground.guideRejected(b,q);return false
    end
    if q.recipe=="farp" and q.farp then ground.say("New FARPs require field deposits or HQ construction");ground.guideRejected(b,{recipe="farp",x=q.x,z=q.z});return false end
    if q.recipe=="farp" and distance(q,b:getPoint())>ground.radius^2 then
        if ground.buildFieldFarp then return ground.buildFieldFarp(b,q) end
        return false
    end
    local site=ground.hq
    if q.farp then
        local origin=ground.liveFarp(q.farp)
        if not origin or distance(q,origin)>1000^2 or distance(q,origin)<150^2 then
            ground.say("Select a registered friendly FARP and place the marker 150-1000 m from it");ground.guideRejected(b,q);return false
        end
        site=5000+q.farp
    end
    local package=ground.packages[ground.build[q.recipe]]
    local cost=ground.recipes[package[1]].points
    if #ground.records+#package>ground.buildLimit() then ground.say("Construction record limit reached");ground.guideRejected(b,q);return false end
    local available=ground.siteAvailable(site)
    if available<cost then
        ground.say("Insufficient verified supplies: need "..cost..", available "..available.." at "..(site==ground.hq and "Rayak" or ("FARP "..(site-5000))))
        ground.guideRejected(b,q);return false
    end
    local records,reason=ground.planPositions(b,q,site,package)
    if not records then ground.say("Deployment refused: "..reason);ground.guideRejected(b,q);return false end
    local ok,why=ground.spawn(b,records,false)
    if not ok then ground.say("Deployment refused: "..why);ground.guideRejected(b,q);return true end
    for _,r in ipairs(records) do ground.records[#ground.records+1]=r end
    checkpointRequested=true
    ground.say("Deployed "..q.recipe.." #"..records[1].id.." | "..cost.." supplies from "..(site==ground.hq and "Rayak" or "FARP "..(site-5000)))
    return true
end
-- Only coalition markers or public/group markers with a verified Blue author.
function ground.markerBlue(e)
    if e.coalition==BLUE then return true end
    if e.coalition==coalition.side.RED then return false end
    if e.initiator then
        local ok,side=pcall(function()return e.initiator:getCoalition()end)
        if ok and side==BLUE then return true end
    end
    if type(e.groupID)=="number" and e.groupID>0 then
        local ok,blue=pcall(function()
            for _,g in pairs(coalition.getGroups(BLUE) or {}) do
                if g:isExist() and g:getID()==e.groupID then return true end
            end
            return false
        end)
        if ok and blue then return true end
    end
    return false
end
-- DCS can still be creating the marker during MARK_ADDED. Check again after the callback.
function ground.consume(id)
    ground.seen[id]=true
    local ok=pcall(trigger.action.removeMark,id)
    ground.cleanup=ground.cleanup or {}
    ground.cleanup[id]={tries=0,failed=not ok}
end
function ground.cleanMarkers(now)
    if not ground.cleanup or now<(ground.nextCleanup or 0) then return end
    ground.nextCleanup=now+1
    local ok,panels=pcall(world.getMarkPanels)
    local visible={}
    if ok and type(panels)=="table" then
        for _,m in pairs(panels) do if m.idx then visible[m.idx]=true end end
    end
    for id,item in pairs(ground.cleanup) do
        if visible[id] or item.failed then
            item.failed=not pcall(trigger.action.removeMark,id)
        end
        item.tries=item.tries+1
        if item.tries>=3 then ground.cleanup[id]=nil end
    end
    if not next(ground.cleanup) then ground.cleanup=nil end
end
function ground.marker(e)
    if not e or (e.id~=E.S_EVENT_MARK_ADDED and e.id~=E.S_EVENT_MARK_CHANGE) or type(e.text)~="string" then return end
    local text=e.text:lower():match("^%s*(.-)%s*$")
    local draftId,draftText=text:match("^build%s+(%d+)%s+(.+)$")
    local capture=text=="capture" or text:match("^capture%s+%d+$")
    if not capture and not draftId and not text:match("^plan%f[%W]") and text~="plan" and not text:match("^deploy%f[%W]") and text~="deploy" and not text:match("^recover%f[%W]") and text~="recover" then return end
    -- Our own scripted MARK_ADDED events are not user edits.
    if ground.draftMarks[e.idx] and e.id==E.S_EVENT_MARK_ADDED then return end
    if not ground.markerBlue(e) then
        if e.coalition~=coalition.side.RED then
            ground.say("Marker ignored: select Blue coalition visibility, or use a verified Blue player marker")
        end
        return
    end
    if type(e.idx)~="number" then ground.say("Marker identity unavailable; create a new F10 marker");return end
    if draftId then
        if not ready or terminal then ground.say("Campaign not ready");return end
        local id=tonumber(draftId)
        local owner=ground.draftMarks[e.idx]
        if owner and owner~=id then ground.say("Do not change the plan ID");return end
        if not owner then
            if ground.seen[e.idx] then return end
            ground.consume(e.idx)
        end
        ground.editDraft(id,draftText);return
    end
    if ground.draftMarks[e.idx] then ground.say("Keep the build plan ID and edit its settings or action");return end
    if ground.seen[e.idx] then return end
    -- Consume authorised command markers on both acceptance and rejection.
    -- Set seen first to prevent duplicate MARK_CHANGE events from deploying twice.
    ground.consume(e.idx)
    if not ready or terminal then ground.say("Campaign not ready: wait for Campaign READY, then create a new marker");return end
    if not point(e.pos) then ground.say("Marker position unavailable; create a new F10 marker");return end
    if capture then
        if ground.blocked or #ground.queue>=8 then ground.say("Dispatch unavailable; retry later");return end
        ground.queue[#ground.queue+1]={capture=true,vehicle=tonumber(text:match("%d+$") or ""),x=e.pos.x,z=e.pos.z}
        ground.say("Queued capture order; awaiting safe mission tick")
        return
    end
    local recovery=tonumber(text:match("^recover%s+(%d+)$"))
    local configure=text:match("^plan%s+")~=nil
    if configure then text=text:gsub("^plan%s+","deploy ",1) end
    local recipe,farp=text:match("^deploy%s+([%w_]+)%s+farp%s+(%d+)$")
    if not recipe then recipe=text:match("^deploy%s+([%w_]+)$") end
    farp=tonumber(farp)
    if recipe=="help" and not farp then
        local keys={};for k in pairs(ground.build) do keys[#keys+1]=k end;table.sort(keys)
        ground.say("deploy <recipe> [farp <ID>]: "..table.concat(keys,", ").."; recover <ID>; capture [M113 ID]")
        ground.seen[e.idx]=true;return
    end
    if not recipe and not recovery then ground.say("Invalid marker: use deploy m113, deploy m113 farp 1, or deploy help");return end
    if farp and (farp<1 or farp>ground.limit) then ground.say("Invalid FARP ID");return end
    if recipe and not ground.build[recipe] then ground.say("Unknown or unavailable recipe: "..recipe..". Use deploy help");return end
    if ground.blocked then ground.say("Construction paused: host must check DCS log for native verification failure");return end
    if #ground.queue>=8 then ground.say("Construction queue full; retry with a new marker");return end
    ground.seen[e.idx]=true
    local q={recipe=recipe,farp=farp,recover=recovery,x=e.pos.x,z=e.pos.z}
    if configure and recipe=="farp" then ground.say("FARP foundation uses its fixed pad footprint; use deploy farp");return end
    if configure and recipe then ground.openDraft(q);return end
    ground.queue[#ground.queue+1]=q
    ground.say("Queued "..(recovery and ("recovery "..recovery) or ("deployment "..recipe)).."; awaiting safe mission tick")
end
-- DEPLOY_ZONES
function ground.manualDeploy(b,q)
    local site=q.actualSite or (q.site==0 and ground.hq or 5000+q.site)
    if site<5000 and Fleet and Fleet.services and Fleet.services.closed(site,"w") then
        debugAck(q.request,"rejected","Warehouse under repair");return false
    end
    local records,cost={},0
    local services={}
    for _,r in ipairs(ground.records) do if r.site==site and ground.recipes[r.recipe].farpSupport then services[r.recipe]=true end end
    if site==ground.hq and #q.items==1 and q.items[1].recipe=="farp" and not garrison.inside(territoryCapture.byId[ground.hq],q.items[1]) then
        local item=q.items[1]
        if ground.buildFieldFarp then return ground.buildFieldFarp(b,{x=item.x,z=item.z,heading=item.heading,recipe="farp",request=q.request}) end
    end
    local defenceDraft=nil
    for i,item in ipairs(q.items) do
        local recipe=ground.recipes[item.recipe]
        if not recipe or not ground.manual[item.recipe] or (recipe.staticFarp and (#q.items~=1 or site~=ground.hq)) then
            debugAck(q.request,"rejected","Invalid individual item");return false
        end
        if recipe.fireSupport and #q.items~=1 then
            debugAck(q.request,"rejected","Place each game fire support unit individually");return false
        end
        local isDefence=recipe.airDefence==true
        if not q.deployZone and defenceDraft~=nil and defenceDraft~=isDefence then
            debugAck(q.request,"rejected","Deploy air defence separately from other ground equipment");return false
        end
        defenceDraft=isDefence
        if recipe.farpSupport then
            if site<5000 or services[item.recipe] then debugAck(q.request,"rejected","One included service item per FARP");return false end
            services[item.recipe]=true
        end
        if site<5000 then
            local location=territoryCapture.byId[site]
            if not location or location.owner~="blue" or not garrison.inside(location,item) then
                debugAck(q.request,"rejected","Outside friendly location boundary");return false
            end
        end
        if site>=5000 and not ground.liveFarp(site-5000) then
            debugAck(q.request,"rejected","FARP is unavailable");return false
        end
        cost=cost+recipe.points
        records[i]={id=#ground.records+i,site=site,recipe=item.recipe,alive=true,x=item.x,z=item.z,
            heading=math.floor(item.heading*math.pi/180*5000+0.5),health=10000,manualGroup=#ground.records+1,zone=not recipe.staticFarp and q.deployZone or nil}
    end
    if #ground.records+#records>ground.buildLimit() or ground.siteAvailable(site)<cost then
        debugAck(q.request,"rejected","Insufficient supplies or construction slots");return false
    end
    -- Keep all purchased positions fixed while planning zone support.
    local merged,waiting=nil,nil
    local toSpawn=records
    local zone=records[1].zone
    if zone then
        local fire=false
        for _,r in ipairs(records) do fire=fire or ground.recipes[r.recipe].fireSupport end
        local existing=0
        for _,r in ipairs(ground.records) do
            if r.alive and r.site==site and r.zone==zone then
                if r.recipe~="ammo_truck" then existing=existing+1 end;fire=fire or ground.recipes[r.recipe].fireSupport
            end
        end
        local selected=0
        for _,r in ipairs(records) do if r.recipe~="ammo_truck" then selected=selected+1 end end
        if fire and existing+selected>1 then
            debugAck(q.request,"rejected","Dedicated fire-support equipment requires its own deploy zone");return false
        end
    end
    if zone or defenceDraft then
        local merge,reason=ground.siteMerge(site,zone)
        if zone and merge then
            local covered,why=ground.coverZone(b,q.vertices,site,zone,records,merge)
            if not covered then debugAck(q.request,"rejected",why);return false end
        end
        if merge and #merge.records>0 then
            merged=merge;toSpawn={}
            for _,r in ipairs(merge.records) do toSpawn[#toSpawn+1]=r end
            for _,r in ipairs(records) do toSpawn[#toSpawn+1]=r end
        elseif not merge then
            if zone then
                debugAck(q.request,"rejected","Zone expansion deferred; existing group unchanged: "..tostring(reason));return false
            end
            waiting=reason
        end
    end
    local stage=zone and {request=q.request,additions=records} or nil
    local ok,reason=ground.spawn(b,toSpawn,false,false,merged,stage)
    if ok and reason=="pending" then
        debugAck(q.request,"queued","Updating shared zone group; waiting for native verification");return true
    end
    if not ok then debugAck(q.request,ground.blocked and "review" or "rejected",reason);return true end
    for _,r in ipairs(records) do ground.records[r.id]=r end
    checkpointRequested=true
    local detail=zone and ("; shared deploy zone "..zone.." group") or waiting and "; separate group until save/rehost: "..waiting or defenceDraft and "; expanded shared site group" or ""
    debugAck(q.request,"applied","Placed "..#records.." selected items"..detail)
    return true
end
ground.fireOrders={}
function ground.fireOrder(q)
    local r=ground.records[q.fireUnit]
    local recipe=r and ground.recipes[r.recipe]
    local u=r and Unit.getByName(ground.name(r.id).." 1")
    if not recipe or not recipe.fireSupport or not r.alive or not r.spawned or r.recovering
        or not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or u:getTypeName()~=recipe.native
        or (u.getPlayerName and u:getPlayerName()) then
        debugAck(q.request,"rejected","Select a live player-owned game fire support unit");return false
    end
    local g=u:getGroup()
    local c=g and g:isExist() and g:getController()
    if c then
        for _,member in ipairs(g:getUnits()) do
            if member:getName()~=u:getName() and (not r.zone or member:getTypeName()~=ground.recipes.ammo_truck.native) then
                c=nil;break
            end
        end
    end
    if not c then debugAck(q.request,"rejected","Dedicated native game group unavailable");return false end
    if #q.firePoints==0 then
        if c:resetTask()==false then debugAck(q.request,"rejected","Native game order could not be cancelled");return false end
        ground.fireOrders[r.id]=nil
        debugAck(q.request,"applied","Game fire order cancelled");return true
    end
    local ammo=u:getAmmo()
    local count=0
    for _,a in pairs(ammo or {}) do count=count+(a.count or 0) end
    if count<1 then debugAck(q.request,"rejected","No native game ammunition remaining");return false end
    local tasks={}
    for i,p in ipairs(q.firePoints) do
        tasks[i]={id="FireAtPoint",number=i,enabled=true,auto=false,params={point={x=p.x,y=p.z},expendQty=1,expendQtyEnabled=true}}
    end
    if c:setTask({id="ComboTask",params={tasks=tasks}})==false then
        debugAck(q.request,"rejected","Native game task refused");return false
    end
    ground.fireOrders[r.id]={points=q.firePoints,request=q.request}
    debugAck(q.request,"applied","Assigned "..#tasks.." game firing point(s); native AI controls actual shots")
    return true
end
function ground.publishFireOrders(now)
    if now<(ground.fireReportAt or 0) then return end
    ground.fireReportAt=now+5
    local seconds=campaignOffset+math.floor(now-started)
    local prefix=debugSession.." "..seconds.." "
    local ids={}
    for id,order in pairs(ground.fireOrders) do
        local r=ground.records[id]
        if not r or not r.alive or not r.spawned then ground.fireOrders[id]=nil
        else
            local pts={}
            for _,p in ipairs(order.points) do pts[#pts+1]=p.x..":"..p.z end
            log("fire order "..prefix..id.." "..table.concat(pts,","))
            ids[#ids+1]=id
        end
    end
    log("fire orders "..prefix..(#ids>0 and table.concat(ids,",") or "none"))
end
function ground.manualMove(q)
    local r=ground.records[q.move]
    local group=r and Group.getByName(r.zone and ground.zoneGroupName(r.site,r.zone) or ground.name(q.move))
    if r and r.zone then
        for _,member in ipairs(ground.records) do
            if member.alive and member.site==r.site and member.zone==r.zone and (ground.recipes[member.recipe].airDefence or ground.recipes[member.recipe].fireSupport) then
                debugAck(q.request,"rejected","Air defence or dedicated fire support zone cannot be moved as a group");return false
            end
        end
    end
    if not group or not group:isExist() or ground.recipes[r.recipe].staticFarp or ground.recipes[r.recipe].airDefence then
        debugAck(q.request,"rejected","Group is unavailable");return false
    end
    local surface=land.getSurfaceType({x=q.x,y=q.z})
    if surface~=1 and surface~=4 then debugAck(q.request,"rejected","Choose a land destination");return false end
    local units=group:getUnits()
    local u
    for _,v in pairs(units or {}) do
        if v:getCoalition()~=BLUE or (v.getPlayerName and v:getPlayerName()) then
            debugAck(q.request,"rejected","Not an unoccupied Blue group");return false
        end
        if v:isExist() and v:getLife()>0 then u=u or v end
    end
    if not u then debugAck(q.request,"rejected","No surviving group members");return false end
    local p=u:getPoint()
    local points={}
    for _,v in ipairs({{x=p.x,z=p.z},{x=q.x,z=q.z}}) do
        points[#points+1]={x=v.x,y=v.z,speed=8,type="Turning Point",action="Off Road",task={id="ComboTask",params={tasks={}}}}
    end
    local controller=group:getController()
    if not controller or controller:setTask({id="Mission",params={route={points=points}}})==false then
        debugAck(q.request,"rejected","Native movement not accepted");return false
    end
    ground.fireOrders[q.move]=nil
    debugAck(q.request,"applied","Group destination assigned")
    return true
end
-- A single unit's exact new layout is staged until normal restoration.
-- Never destroy or recreate an active unit to alter its position.
function ground.manualRelocate(b,q)
    local r=ground.records[q.relocate]
    local recipe=r and ground.recipes[r.recipe]
    local u=r and Unit.getByName(ground.name(r.id).." 1")
    if not recipe or recipe.staticFarp or recipe.farpSupport or not r.alive or not r.spawned or r.recovering
        or not u or not u:isExist() or u:getLife()<=0 or u:getCoalition()~=BLUE or u:getTypeName()~=recipe.native
        or (u.getPlayerName and u:getPlayerName()) then
        debugAck(q.request,"rejected","Select a live individual constructed ground unit");return false
    end
    local desc=Unit.getDescByName(recipe.native)
    if not desc or not ground.sitePosition(b,{x=q.x,z=q.z},desc,false,r.site,false,false,true) then
        debugAck(q.request,"rejected","Destination outside site or unsuitable terrain/runway/parking");return false
    end
    if q.drive then
        local g=u:getGroup()
        if recipe.airDefence or not g or not g:isExist() or #g:getUnits()~=1 then
            debugAck(q.request,"rejected","Drive now requires a single ordinary mobile unit; use planned relocation");return false
        end
        local p=u:getPoint()
        local route={}
        for _,v in ipairs({p,{x=q.x,z=q.z}}) do route[#route+1]={x=v.x,y=v.z,speed=8,type="Turning Point",action="Off Road",task={id="ComboTask",params={tasks={}}}} end
        local c=g:getController()
        if not c or c:setTask({id="Mission",params={route={points=route}}})==false then debugAck(q.request,"rejected","Native movement unavailable");return false end
        r.relocation=nil;ground.fireOrders[r.id]=nil;checkpointRequested=true
        debugAck(q.request,"applied","Native drive assigned; final heading and arrival depend on DCS");return true
    end
    r.relocation={x=q.x,z=q.z,heading=math.floor(q.heading*math.pi/180*5000+0.5)}
    checkpointRequested=true
    debugAck(q.request,"applied","Relocation staged for next saved rehost; live equipment unchanged")
    return true
end
function StasiDebug.commanderGround(session,id,action,cargo)
    if not ready or terminal or session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "invalid" end
    if debugSeen[id] then return "duplicate" end
    if type(cargo)~="string" or #cargo>3000 or (action~="place" and action~="move" and action~="relocate" and action~="capture" and action~="capture_route" and action~="fire_order" and action~="resupply" and action~="zone_edit") then return "invalid" end
    local q={request=id}
    if action=="resupply" then
        local unit,value=cargo:match("^A(%d+):([01])$")
        unit=tonumber(unit)
        if not unit or unit<1 or unit>ground.limit then return "invalid" end
        debugSeen[id]=true
        local ok,detail=Fleet.services.setAuto(unit,value=="1")
        local result=ok and "applied" or "rejected"
        debugAck(id,result,detail)
        return result
    end
    if action=="zone_edit" then
        local zone,revision,body=cargo:match("^Z(%d+):(%d+);(.+)$")
        zone,revision=tonumber(zone),tonumber(revision)
        if not zone or zone<1 or zone>128 or revision>1000000000 then return "invalid" end
        local points={}
        if body~="none" then
            for row in body:gmatch("[^;]+") do
                local x,z=row:match("^(-?%d+):(-?%d+)$")
                x,z=tonumber(x),tonumber(z)
                if not x or not z or math.abs(x)>1000000 or math.abs(z)>1000000 or #points>=16 then return "invalid" end
                points[#points+1]={x=x,z=z}
            end
            if #points==0 then return "invalid" end
        end
        debugSeen[id]=true
        local ok,detail=ground.editDeployZone(zone,revision,points)
        debugAck(id,ok and "applied" or "rejected",detail)
        return ok and "applied" or "rejected"
    elseif action=="place" then
        if cargo:sub(1,2)=="PZ" then
            local zone,revision,site,body=cargo:match("^PZ(%d+):(%d+):(%d+);(.+)$")
            q.zone,q.zoneRevision,q.zoneSite=tonumber(zone),tonumber(revision),tonumber(site)
            if not q.zone or q.zone<1 or q.zone>128 or q.zoneRevision<1 or q.zoneSite>5000+ground.limit then return "invalid" end
            q.zoneItems={}
            for row in body:gmatch("[^;]+") do
                local recipe,count=row:match("^([%w_]+):(%d+)$");count=tonumber(count)
                if not recipe or not ground.manual[recipe] or not count or count<1 or #q.zoneItems+count>24 then return "invalid" end
                for _=1,count do q.zoneItems[#q.zoneItems+1]=recipe end
            end
            if #q.zoneItems==0 then return "invalid" end
        else
        local site,body=cargo:match("^P(%d+);(.+)$")
        q.site=tonumber(site);q.items={};q.manual=true
        if not q.site or q.site>ground.limit then return "invalid" end
        for row in body:gmatch("[^;]+") do
            local recipe,x,z,heading=row:match("^([%w_]+):(-?%d+):(-?%d+):(%d+)$")
            x,z,heading=tonumber(x),tonumber(z),tonumber(heading)
            if not recipe or not ground.manual[recipe] or not x or not z or not heading or math.abs(x)>1000000 or math.abs(z)>1000000 or heading>=360 or #q.items>=24 then return "invalid" end
            q.items[#q.items+1]={recipe=recipe,x=x,z=z,heading=heading}
        end
        if #q.items==0 then return "invalid" end
        end
    elseif action=="fire_order" then
        local unit,body=cargo:match("^F(%d+);(.+)$")
        q.fireUnit=tonumber(unit);q.firePoints={}
        if not q.fireUnit or q.fireUnit<1 or q.fireUnit>ground.limit then return "invalid" end
        if body~="none" then
            for row in body:gmatch("[^;]+") do
                local x,z=row:match("^(-?%d+):(-?%d+)$")
                x,z=tonumber(x),tonumber(z)
                if not x or not z or math.abs(x)>1000000 or math.abs(z)>1000000 or #q.firePoints>=8 then return "invalid" end
                q.firePoints[#q.firePoints+1]={x=x,z=z}
            end
            if #q.firePoints==0 then return "invalid" end
        end
    elseif action=="capture_route" then
        local site,job,revision,nextPoint,body=cargo:match("^W(%d+):([a-f0-9]+):(%d+):(%d+);(.+)$")
        q.routeSite,q.job,q.revision,q.nextPoint=tonumber(site),job,tonumber(revision),tonumber(nextPoint)
        if not q.routeSite or not territoryCapture.byId[q.routeSite] or #job~=32 or q.revision<1 or q.nextPoint<2 or q.nextPoint>14 then return "invalid" end
        q.waypoints={}
        if body~="none" then
            for row in body:gmatch("[^;]+") do
                local x,z=row:match("^(-?%d+):(-?%d+)$")
                x,z=tonumber(x),tonumber(z)
                if not x or not z or math.abs(x)>1000000 or math.abs(z)>1000000 or #q.waypoints>=12 then return "invalid" end
                q.waypoints[#q.waypoints+1]={x=x,z=z}
            end
        end
    elseif action=="capture" then
        local site,mode=cargo:match("^C(%d+):([AG])$")
        q.charter=tonumber(site);q.air=mode=="A"
        if not q.charter or not territoryCapture.byId[q.charter] or not mode then return "invalid" end
    elseif action=="relocate" then
        local unit,x,z,h,drive=cargo:match("^R(%d+):(-?%d+):(-?%d+):(%d+):([01])$")
        q.relocate,q.x,q.z,q.heading=tonumber(unit),tonumber(x),tonumber(z),tonumber(h)
        q.drive=drive=="1"
        if not q.relocate or not q.x or not q.z or not q.heading or not drive or q.relocate<1 or q.relocate>ground.limit or math.abs(q.x)>1000000 or math.abs(q.z)>1000000 or q.heading>=360 then return "invalid" end
    else
        local group,x,z=cargo:match("^M(%d+):(-?%d+):(-?%d+)$")
        q.move,q.x,q.z=tonumber(group),tonumber(x),tonumber(z)
        if not q.move or q.move<1 or q.move>ground.limit or math.abs(q.x)>1000000 or math.abs(q.z)>1000000 then return "invalid" end
    end
    debugSeen[id]=true
    if ground.blocked or #ground.queue>=8 then debugAck(id,"rejected","Construction unavailable");return "limit" end
    ground.queue[#ground.queue+1]=q
    debugAck(id,"queued","Commander request awaiting safe mission poll")
    return "queued"
end

-- Authenticated typed host request. The actual live unit, not a browser
-- coordinate, is authoritative for recovery eligibility.
function StasiDebug.recoverFromMap(session,id,kind,action)
    action=action or 'recover'
    if action~='recover' and action~='repair' then return 'invalid' end
    if not ready or terminal or session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "invalid" end
    if debugSeen[id] then return "duplicate" end
    if type(kind)~="string" or not kind:match("^g?%d+$") then return "invalid" end
    local grouped=kind:sub(1,1)=="g"
    local n=tonumber(grouped and kind:sub(2) or kind)
    if not n or n~=math.floor(n) or n<1 or n>ground.limit then return "invalid" end
    debugSeen[id]=true
    local r=ground.records[n]
    if ground.blocked or #ground.queue>=8 or not r or (grouped and (ground.recipes[r.recipe].airDefence or ground.recipes[r.recipe].member~=1 or ground.recordCount(r)==0)) or
        (not grouped and (not r.alive or not r.spawned)) then
        debugAck(id,"rejected","Equipment not available for recovery");return "limit"
    end
    ground.queue[#ground.queue+1]=grouped and {group=n,request=id,action=action} or {recover=n,request=id,action=action}
    debugAck(id,"queued","Recovery awaiting safe mission poll")
    return "queued"
end

-- Read-only census of native game objects, not dormant strategic sites.
-- Bounded, checksummed chunks keep the existing log bridge usable.
function ground.mapHex(value)
    return tostring(value or ""):sub(1,160):gsub(".",function(c)return string.format("%02x",c:byte())end)
end
function ground.publishMap(now)
    local zoneOK,zoneErr=pcall(ground.publishZones,now)
    if not zoneOK then warn("deploy zone report: "..tostring(zoneErr)) end
    if now<(ground.mapNext or 0) then return end
    ground.mapNext=now+5
    local ok,err=pcall(function()
        local rows,bytes,limited={},0,false
        local b=base()
        local repairAvailable=ground.repairAvailable()
        -- Report native aircraft globally, before ground groups of any side.
        -- The unit map has a bounded wire size; ground census must not crowd out aircraft.
        for _,entry in ipairs({{"plane",Group.Category.AIRPLANE},{"helicopter",Group.Category.HELICOPTER},{"ground",Group.Category.GROUND},{"ship",Group.Category.SHIP}}) do
            if entry[2]~=nil then
                for _,side in ipairs({BLUE,coalition.side.RED,coalition.side.NEUTRAL}) do
                    if side~=nil then
                        local groups=coalition.getGroups(side,entry[2]) or {}
                        for _,g in pairs(groups) do
                            if g:isExist() then
                                for _,u in pairs(assert(g:getUnits())) do
                                    if u:isExist() and u:getLife()>0 then
                                        local p=u:getPoint()
                                        if point(p) and math.abs(p.x)<=1000000 and math.abs(p.z)<=1000000 then
                                            local uname=u:getName()
                                            local id=tonumber(uname:match("^Stasi Blue Ground (%d+) 1$")) or 0
                                            local r=ground.records[id]
                                            if side~=BLUE or not r or not r.alive or not r.spawned or u:getTypeName()~=ground.recipes[r.recipe].native then id=0;r=nil end
                                            local health=10000
                                            local initial=u:getLife0()
                                            if finite(initial) and initial>0 then health=math.max(1,math.min(10000,math.floor(u:getLife()/initial*10000))) end
                                            if r then health=math.min(health,r.health) end
                                            local refund,repair=0,0
                                            if r and b and not ground.blocked and not r.recovering then
                                                local eligible,value=ground.recoveryCheck(b,r,{request=true})
                                                if eligible then refund=value end
                                                if repairAvailable and r.health<10000 and ground.serviceCheck(b,r,{request=true}) then repair=ground.repairValue(r.recipe,r.health) end
                                            end
                                            local row=table.concat({side,entry[1],ground.mapHex(g:getName()),ground.mapHex(uname),ground.mapHex(u:getTypeName()),
                                                math.floor(p.x+0.5),math.floor(p.z+0.5),health,id,refund,repair},":")
                                            if #rows>=5000 or bytes+#row+1>420000 then limited=true;break end
                                            rows[#rows+1]=row;bytes=bytes+#row+1
                                        end
                                    end
                                end
                            end
                            if limited then break end
                        end
                    end
                    if limited then break end
                end
            end
            if limited then break end
        end
        local raw=#rows>0 and table.concat(rows,"|") or "none"
        ground.mapSequence=(ground.mapSequence or 0)+1
        local prefix="unitmap "..debugSession.." "..ground.mapSequence.." "
        local n=math.ceil(#raw/700)
        for i=1,n do log(prefix..i.." "..raw:sub((i-1)*700+1,i*700).."!") end
        log(prefix.."end "..n.." "..(campaignOffset+math.floor(now-started)).." "..checksum(raw).." "..(limited and 1 or 0))
    end)
    if not ok then warn("unit map unavailable: "..tostring(err)) end
end

