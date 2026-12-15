-- Shared native sensor adapter. Coalition knowledge is never populated
-- from the host's unrestricted object census.
Fleet.intel={contacts={},nextBlue=0,cursor=0,incoming={}}
function Fleet.intel.detect(u,targetSide)
    local result={}
    local ok,raw=pcall(function()
        local c=u:getController()
        if not c then return nil end
        return c:getDetectedTargets()
    end)
    if not ok or type(raw)~="table" then return nil end
    for _,entry in pairs(raw) do
        local o=entry.object
        local checked,valid=pcall(function()
            return o and o:isExist() and o:getCategory()==Object.Category.UNIT and o:getCoalition()==targetSide
        end)
        if checked and valid then result[#result+1]=entry end
    end
    return result
end
function Fleet.intel.note(side,entry,now)
    local store=Fleet.intel.contacts[side] or {}
    Fleet.intel.contacts[side]=store
    local id=entry.object:getID()
    local prior=store[id]
    if not prior and (store.count or 0)>=512 then return end
    if not prior then store.count=(store.count or 0)+1 end
    store[id]={at=now,located=entry.visible==true and entry.distance==true,
        identified=entry.type==true}
end
function Fleet.intel.summary(side,now)
    local store=Fleet.intel.contacts[side] or {}
    local n,located,identified=0,0,0
    for id,row in pairs(store) do
        if id~="count" then
            if now-row.at>60 then store[id]=nil;store.count=math.max(0,(store.count or 1)-1)
            else
                n=n+1
                if row.located then located=located+1 end
                if row.identified then identified=identified+1 end
            end
        end
    end
    return n,located,identified
end
-- A hit is direct evidence of an engagement, not evidence of the exact
-- shooter's position or type. A targeted shot may not expose a target in DCS.
function Fleet.intel.event(e)
    local ev=world.event
    if e.id~=ev.S_EVENT_HIT and e.id~=ev.S_EVENT_SHOT then return end
    pcall(function()
        local target=e.target
        if not target and e.id==ev.S_EVENT_SHOT and e.weapon and e.weapon.getTarget then target=e.weapon:getTarget() end
        local source=e.initiator
        if not source or not target or not target:isExist() or target:getCategory()~=Object.Category.UNIT then return end
        local a,b=source:getCoalition(),target:getCoalition()
        if a==b or not ((a==coalition.side.BLUE and b==coalition.side.RED) or (a==coalition.side.RED and b==coalition.side.BLUE)) then return end
        local bucket=Fleet.intel.incoming[b] or {shots=0,hits=0}
        Fleet.intel.incoming[b]=bucket
        local key=e.id==ev.S_EVENT_HIT and "hits" or "shots"
        bucket[key]=math.min(1000000,bucket[key]+1)
        bucket.at=timer.getTime()
    end)
end
function Fleet.intel.pollBlue(now,session,elapsed)
    if now<Fleet.intel.nextBlue then return end
    Fleet.intel.nextBlue=now+10
    local ok,err=pcall(function()
        local side=coalition.side.BLUE
        local observers,seen={},{}
        local function add(u)
            if u and u:isExist() and u:getLife()>0 and u:getCoalition()==side then
                local id=u:getID()
                if not seen[id] then seen[id]=true;observers[#observers+1]=u end
            end
        end
        for _,u in pairs(coalition.getPlayers(side) or {}) do add(u) end
        local playerCount=#observers
        for _,category in ipairs({Group.Category.GROUND,Group.Category.AIRPLANE,Group.Category.HELICOPTER}) do
            for _,g in pairs(coalition.getGroups(side,category) or {}) do
                if g:isExist() then for _,u in pairs(g:getUnits() or {}) do add(u) end end
            end
        end
        local checked,available=0,0
        local function scan(u)
            checked=checked+1
            local rows=Fleet.intel.detect(u,coalition.side.RED)
            if rows then
                available=available+1
                for _,entry in ipairs(rows) do pcall(Fleet.intel.note,side,entry,now) end
            end
        end
        -- Scan players first, then a rotating bounded sample of friendly AI.
        for i=1,math.min(playerCount,16) do scan(observers[i]) end
        local others=#observers-playerCount
        if others>0 then
            for i=1,math.min(others,16) do
                Fleet.intel.cursor=Fleet.intel.cursor%others+1
                scan(observers[playerCount+Fleet.intel.cursor])
            end
        end
        local total,located,identified=Fleet.intel.summary(side,now)
        local incoming=Fleet.intel.incoming[side] or {}
        log(string.format("blue intel %s %d %d %d %d %d %d %d %d",
            session,elapsed,checked,available,total,located,identified,incoming.shots or 0,incoming.hits or 0))
    end)
    if not ok and now>=(Fleet.intel.warning or 0) then Fleet.intel.warning=now+60;warn("Blue intelligence: "..tostring(err)) end
end
world.addEventHandler({onEvent=function(_,e)Fleet.intel.event(e)end})
