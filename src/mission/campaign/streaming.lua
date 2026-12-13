-- AS_GROUND_STREAM_BEGIN
-- Managed RED regular garrisons only. No cached DCS userdata across callbacks.
AS_GROUND_STREAM={}
do
    local S=AS_GROUND_STREAM
    local C={enabled=true,allowSleep=false,buffer=25000,exitExtra=15000,quiet=180,interval=2,
        wakeBudget=6,sleepBudget=2,retry=20,clearance=8,
        -- Conservative GAME activation estimates, not authoritative weapon specifications.
        engagement={INFANTRY=5000,INFANTRY_AT=5000,TRUCK=5000,SUPPLY_TRUCK=5000,TANK=8000,APC=8000,IFV=8000,
            AAA=8000,MANPADS=10000,SAM_IR=20000,SAM_EM=20000,SAM_SR=45000,
            SAM_MR=85000,SAM_LR=180000,ARTILLERY=60000},
        byType={}} -- optional DCS unit-type-specific engagement estimates in metres
    Config.ground_streaming=C
    S.config=C
    local red,blue=coalition.side.RED,coalition.side.BLUE
    local countryIdRed=country.id.CJTF_RED
    local records,byUnit,byZone,pins={},{},{},{}
    local roles,parts
    local alive=AS_SHARED.exists
    local function dist2(x,z,a,b) return (x-a)^2+(z-b)^2 end
    local function log(s) env.info('[AS-STREAM] '..s) end
    local function classify()
        roles,parts={},{}
        for _,v in pairs(Stocks.GroundUnits or {}) do
            if v.type then roles[v.type]=v.role end
            for k,t in pairs(v.sam_parts or {}) do
                if type(t)=='string' then
                    parts[t]=true
                    if k=='launcher' then roles[t]=v.role end
                end
            end
        end
    end
    -- Each group stays intact; the highest applicable range wins.
    function S.radius(gt,zone,role)
        if not roles then classify() end
        local n=0
        for _,u in ipairs(gt.units or {}) do
            local r=roles[u.type]
            local e=C.byType[u.type] or C.engagement[r]
            if r=='EWR' or r=='ARTILLERY' or r=='MORTAR' then return nil end -- strategic sensors and indirect fire stay live
            if not e and not parts[u.type] then return nil end -- unknown types stay live
            n=math.max(n,e or 0)
        end
        if zone.zone_type==ZoneTypes.SAMSITE then
            local floor=({SHORTRANGE=C.engagement.SAM_SR,MEDIUMRANGE=C.engagement.SAM_MR,
                LONGRANGE=C.engagement.SAM_LR})[zone.sam_classification] or C.engagement.SAM_LR
            n=math.max(n,floor)
        elseif role=='airbase_sam' then n=math.max(n,C.engagement.SAM_MR) end
        return math.max(n,5000)+C.buffer
    end
    local function add(z,gt,country,radius)
        local r={zone=z,gt=mist.utils.deepCopy(gt),country=country,radius=radius,state='dormant',retryAt=0}
        records[gt.name]=r
        byZone[z]=byZone[z] or {};byZone[z][gt.name]=r
        for _,u in ipairs(r.gt.units) do byUnit[u.name]=r end
        return r
    end
    function S.register(z,gt,country,role,siteRadius)
        if AS_ISOLATE_NO_STREAM or not C.enabled or z.side~=red or records[gt.name] or country~=countryIdRed then return false end
        local radius=S.radius(gt,z,role)
        if not radius or z.zone_type==ZoneTypes.EWSITE then return false end
        radius=math.max(radius,siteRadius or 0)
        add(z,gt,country,radius)
        return true
    end
    function S.dormantCount(z,name)
        local r=records[name]
        if r and r.zone==z and (r.state=='dormant' or r.state=='retiring') then return #r.gt.units end
    end
    function S.hasDormant(z)
        for _,r in pairs(byZone[z] or {}) do
            if r.state=='dormant' or r.state=='retiring' then return true end
        end
        return false
    end
    local function forget(r)
        records[r.gt.name]=nil
        local b=byZone[r.zone];if b then b[r.gt.name]=nil end
        for _,u in ipairs(r.gt.units) do if byUnit[u.name]==r then byUnit[u.name]=nil end end
    end
    function S.forgetZone(z)
        local b=byZone[z]
        if b then
            local list={};for _,r in pairs(b) do list[#list+1]=r end
            for _,r in ipairs(list) do forget(r) end
        end
        byZone[z],pins[z]=nil,nil
    end
    function S.pinAll()
        S.fullSimulation=true
        for _,r in pairs(records) do r.retryAt=0 end
        log("Full ground simulation requested; waking all dormant groups in bounded batches")
    end
    function S.pinZone(z)
        if z and byZone[z] then pins[z]=math.huge;return not S.hasDormant(z) end
        return true
    end
    function S.snapshot(z,row)
        if z.side~=red then return end
        row.regularNames={}
        for name in pairs(z._redRegular or {}) do row.regularNames[#row.regularNames+1]=name end
        table.sort(row.regularNames)
        row.streamGround={}
        for _,r in pairs(byZone[z] or {}) do
            if r.state=='dormant' then
                row.streamGround[#row.streamGround+1]={gt=r.gt,country=r.country,radius=r.radius}
            end
        end
    end
    -- Native checkpoints already contain live DCS groups. Restore only absent virtual groups.
    function S.restore(z,row)
        if z.side~=red then return end
        z._redRegular={}
        if row.regularNames then
            for _,name in pairs(row.regularNames) do z._redRegular[name]=true end
        else
            local prefix='RED '..tostring(z.zone_type)..' '..z.name..' '
            for _,name in ipairs(z.linked_groups) do if name:sub(1,#prefix)==prefix then z._redRegular[name]=true end end
        end
        for _,v in pairs(row.streamGround or {}) do
            local gt=v.gt
            if type(gt)=='table' and type(gt.name)=='string' and type(gt.units)=='table' and #gt.units>0
               and v.country==countryIdRed and type(v.radius)=='number' and v.radius>0 then
                z._redRegular[gt.name]=true
                local linked=false;for _,n in ipairs(z.linked_groups) do if n==gt.name then linked=true;break end end
                if not linked then z.linked_groups[#z.linked_groups+1]=gt.name end
                if not alive(Group.getByName(gt.name)) then add(z,gt,v.country,v.radius) end
            end
        end
    end
    local function anchors()
        local a={}
        local function point(p) if p and type(p.x)=='number' and type(p.z)=='number' then a[#a+1]={x=p.x,z=p.z} end end
        local home=Anti.state and ZoneHandler.getFromName(Anti.state.hq) or blue_airbase
        if home and home.zone then point(home.zone.point) end
        local seen={}
        local function unit(u)
            if alive(u) and u:isActive() then
                local id=u:getID()
                if not seen[id] then seen[id]=true;point(u:getPoint()) end
            end
        end
        -- Every occupied player slot (both sides), and all active BLUE units including AI.
        for _,side in ipairs({red,blue}) do for _,u in pairs(coalition.getPlayers(side) or {}) do unit(u) end end
        for _,cat in ipairs({Group.Category.AIRPLANE,Group.Category.HELICOPTER,Group.Category.GROUND,Group.Category.SHIP}) do
            for _,g in pairs(coalition.getGroups(blue,cat) or {}) do
                if alive(g) then for _,u in pairs(g:getUnits() or {}) do unit(u) end end
            end
        end
        return a
    end
    function S.nearest(r,a)
        local best=math.huge
        for _,u in ipairs(r.gt.units) do for _,p in ipairs(a) do best=math.min(best,dist2(u.x,u.y,p.x,p.z)) end end
        return math.sqrt(best)
    end
    local function clearance(gt)
        for _,u in ipairs(gt.units) do
            local p={x=u.x,y=u.y}
            local t=land.getSurfaceType(p)
            if t==land.SurfaceType.WATER or t==land.SurfaceType.SHALLOW_WATER then return false end
            local blocked=false
            local vol={id=world.VolumeType.SPHERE,params={point={x=p.x,y=land.getHeight(p),z=p.y},radius=C.clearance}}
            AS_TRACE.call('stream wake clearance',world.searchObjects,{Object.Category.UNIT,Object.Category.STATIC},vol,function() blocked=true;return false end)
            if blocked then return false end
        end
        return true
    end
    local function wake(r,now)
        if alive(Group.getByName(r.gt.name)) then -- do not adopt or replace an unrelated native group
            r.retryAt=now+C.retry;log('Wake deferred: name collision '..r.gt.name);return
        end
        for _,u in ipairs(r.gt.units) do
            if alive(Unit.getByName(u.name)) then
                r.retryAt=now+C.retry;log('Wake deferred: unit name collision '..u.name);return
            end
        end
        if not clearance(r.gt) then r.retryAt=now+C.retry;log('Wake deferred: occupied or invalid placement '..r.gt.name);return end
        local gt=mist.utils.deepCopy(r.gt)
        -- Use fresh native IDs, keeping persistent logical names unchanged.
        gt.groupId=mist.getNextGroupId()
        for _,u in ipairs(gt.units) do u.unitId=mist.getNextUnitId() end
        local g=AS_TRACE.call('stream wake '..gt.name,coalition.addGroup,r.country,Group.Category.GROUND,gt)
        if not alive(g) then r.retryAt=now+C.retry;log('Wake failed '..gt.name);return end
        r.id=g:getID();r.state='active';r.lastNear=now;r.retryAt=0
        log('Wake '..gt.name..' units='..#gt.units..' radius='..math.floor(r.radius/1000)..'km')
    end
    -- Unload ONLY an untouched stationary group in its original positions. Any uncertainty pins it.
    local function pristine(r,g)
        if not r.id or g:getID()~=r.id or g:getCoalition()~=red then return false end
        local units=g:getUnits() or {}
        if #units~=#r.gt.units then return false end
        local expected={};for _,u in ipairs(r.gt.units) do expected[u.name]=u end
        for _,u in ipairs(units) do
            if not alive(u) then return false end
            local e=expected[u:getName()]
            if not e or not u:isActive() or u:getTypeName()~=e.type or not u.getLife0
                or u:getLife()<u:getLife0()*0.999 or (u.getPlayerName and u:getPlayerName()) then return false end
            local p,v=u:getPoint(),u:getVelocity()
            if not p or not v or dist2(p.x,p.z,e.x,e.y)>25 or v.x^2+v.y^2+v.z^2>0.25 then return false end
        end
        return true
    end
    local function sleep(r,now)
        local g=Group.getByName(r.gt.name)
        if not alive(g) then forget(r);return end -- destroyed groups are NOT virtualised
        if r.zone.side~=red or g:getCategory()~=Group.Category.GROUND or not pristine(r,g) then r.pinned=true;return end
        r.state='retiring';r.retireAt=now
        AS_TRACE.method('stream sleep '..r.gt.name,g,'destroy')
        if not alive(Group.getByName(r.gt.name)) then
            r.state='dormant';r.id=nil;r.retryAt=now+C.interval
            log('Sleep '..r.gt.name..' units='..#r.gt.units)
        end
    end
    local function markUnit(u)
        -- A dead/invalid event object must not prevent the other participant being processed.
        local ok,name=pcall(function() if alive(u) and u.getName then return u:getName() end end)
        local r=ok and name and byUnit[name]
        if r and r.state=='active' then r.pinned=true end
    end
    function S.event(e)
        local E=world.event
        if e.id==E.S_EVENT_SHOT or e.id==E.S_EVENT_SHOOTING_START or e.id==E.S_EVENT_HIT or e.id==E.S_EVENT_KILL
           or e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_PLAYER_ENTER_UNIT then
            markUnit(e.initiator);markUnit(e.target)
        end
    end
    function S.summary()
        local t={dormant=0,live=0,pinned=0,groups=0,fullSimulation=S.fullSimulation==true or AS_ISOLATE_NO_STREAM==true,retirementEnabled=C.allowSleep}
        for _,r in pairs(records) do
            t.groups=t.groups+1
            if r.state=='dormant' or r.state=='retiring' then t.dormant=t.dormant+#r.gt.units
            else t.live=t.live+1;if r.pinned then t.pinned=t.pinned+1 end end
        end
        return t
    end
    local lastReport=-60
    function S.tick(now)
        if not Anti.ready or MISSION_ENDED then return end
        local ok,a=pcall(anchors)
        -- Failed position sampling: fail open (wake all in bounded batches, never unload).
        local all=AS_ISOLATE_NO_STREAM or S.fullSimulation or not C.enabled or not ok or #a==0
        if not ok then log('Anchor scan failed; loading conservatively: '..tostring(a));a={} end
        local pending,retire,remove={},{},{}
        for _,r in pairs(records) do
            if r.zone.side~=red then remove[#remove+1]=r
            else
                local near=S.nearest(r,a)
                local pin=(pins[r.zone] or 0)>now
                local wanted=all or pin or near<=r.radius
                if r.state=='retiring' then
                    local g=Group.getByName(r.gt.name)
                    if not alive(g) then r.state='dormant';r.id=nil;r.retryAt=now
                    elseif now-r.retireAt>=10 then r.state='active';r.pinned=true end
                end
                if r.state=='dormant' then
                    if wanted and now>=r.retryAt then pending[#pending+1]={r=r,priority=near-r.radius} end
                elseif r.state=='active' then
                    if not alive(Group.getByName(r.gt.name)) then remove[#remove+1]=r
                    elseif wanted or near<=r.radius+C.exitExtra then r.lastNear=now
                    elseif C.allowSleep and not r.pinned and now-(r.lastNear or now)>=C.quiet then retire[#retire+1]=r end
                end
            end
        end
        for _,r in ipairs(remove) do forget(r) end
        table.sort(pending,function(x,y) if x.priority==y.priority then return x.r.gt.name<y.r.gt.name end;return x.priority<y.priority end)
        for i=1,math.min(C.wakeBudget,#pending) do
            local r=pending[i].r;local success,err=pcall(wake,r,now)
            if not success then r.retryAt=now+C.retry;log('Wake error '..tostring(err)) end
        end
        for i=1,math.min(C.sleepBudget,#retire) do
            local r=retire[i];local success,err=pcall(sleep,r,now)
            if not success then r.pinned=true;r.state='active';log('Sleep error; will not recreate uncertain group '..tostring(err)) end
        end
        if now-lastReport>=60 then
            local t=S.summary();log('groups='..t.groups..' active='..t.live..' dormantUnits='..t.dormant..' pinned='..t.pinned..' wakeQueue='..#pending..' anchors='..#a);lastReport=now
        end
    end
    function S.start()
        if S.started or (AS_ISOLATE_NO_STREAM and not next(records)) then return end
        S.started=true
        if missionCommands and missionCommands.addCommandForCoalition and not AS_ISOLATE_NO_STREAM then
            missionCommands.addCommandForCoalition(blue,'Activate all RED ground groups',nil,function()
                S.pinAll()
                trigger.action.outTextForCoalition(blue,'Ground activation requested. Wait for dormant units to load before engaging distant targets.',20)
            end)
        end
        AS_TRACE.event('ground stream events',{onEvent=function(_,e)
            local ok,err=pcall(S.event,e);if not ok then log('Event error '..tostring(err)) end
        end})
        AS_TRACE.schedule('ground stream tick',function(_,now)
            local ok,err=pcall(S.tick,now);if not ok then log('Tick error '..tostring(err)) end
            return now+C.interval
        end,{},timer.getTime()+0.1)
    end
end
-- AS_GROUND_STREAM_END

