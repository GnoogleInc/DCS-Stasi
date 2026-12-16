-- Shared native sensor adapter. Coalition knowledge is never populated
-- from the host's unrestricted object census.
Fleet.intel={contacts={},nextBlue=0,cursor=0,incoming={},ownHits={}}
-- DCS only defines lastTime/lastPos when visible is false. For a current,
-- ranged native observation, sample the game's object position once; never
-- query a concealed or bearing-only object's position.
function Fleet.intel.validPosition(p)
    return type(p)=="table" and type(p.x)=="number" and type(p.z)=="number"
        and math.abs(p.x)<10000000 and math.abs(p.z)<10000000
end
function Fleet.intel.detect(u,targetSide)
    local result={}
    local ok,c,raw=pcall(function()
        local controller=u:getController()
        if not controller then return nil,nil end
        return controller,controller:getDetectedTargets()
    end)
    if not ok or type(raw)~="table" then return nil end
    for _,entry in pairs(raw) do
        local checked,row=pcall(function()
            local o=entry.object
            if not o or not o:isExist() or o:getCategory()~=Object.Category.UNIT or o:getCoalition()~=targetSide then return end
            local r={object=o,visible=entry.visible==true,type=entry.type==true,distance=entry.distance==true}
            if c.isTargetDetected then
                local good,detected,visible,lastTime,identified,ranged,pos=pcall(c.isTargetDetected,c,o)
                if good and type(detected)=="boolean" then
                    if not detected then return end
                    r.visible=visible==true;r.type=identified==true;r.distance=ranged==true
                    if not r.visible then
                        if type(lastTime)=="number" and lastTime==lastTime then r.lastTime=lastTime end
                        if r.distance and Fleet.intel.validPosition(pos) then r.position=pos end
                    end
                end
            end
            if r.visible and r.distance then
                -- The native controller has already confirmed both current
                -- visibility and range. lastPos is undefined in this case.
                local good,point=pcall(function()return o:getPoint()end)
                if good and Fleet.intel.validPosition(point) then r.position=point end
            end
            if r.type and o.getTypeName then r.label=o:getTypeName() end
            return r
        end)
        if checked and row then result[#result+1]=row end
    end
    return result
end
function Fleet.intel.note(side,entry,now,observer)
    local store=Fleet.intel.contacts[side] or {}
    Fleet.intel.contacts[side]=store
    local id=entry.object:getID()
    local prior=store[id]
    local at=entry.lastTime and math.min(now,entry.lastTime) or now
    if now-at>60 or (prior and (prior.at>at or
        (prior.at==at and prior.located and not entry.position))) then return end
    if not prior and (store.count or 0)>=512 then return end
    if not prior then store.count=(store.count or 0)+1 end
    store[id]={at=at,located=entry.position~=nil,identified=entry.type==true,
        visible=entry.visible==true,ranged=entry.distance==true,position=entry.position,label=entry.label,observer=observer}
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
        -- Red gets its own damage location, never the shooter's true position.
        if b==coalition.side.RED and e.id==ev.S_EVENT_HIT then
            local p=target:getPoint()
            if p and type(p.x)=="number" and type(p.z)=="number" and #Fleet.intel.ownHits<64 then
                Fleet.intel.ownHits[#Fleet.intel.ownHits+1]={point=p,at=bucket.at}
            end
        end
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
-- Independent diagnostic scan of the loaded Red sensor network. It does not
-- invent observations for virtual garrisons or inject contacts into DCS.
function Fleet.intel.pollRed(now,session,elapsed,reportSurface)
    if now<(Fleet.intel.nextRed or 0) then return end
    Fleet.intel.nextRed=now+10
    local ok,err=pcall(function()
        local side=coalition.side.RED
        local observers,seen={},{}
        for _,category in ipairs({Group.Category.AIRPLANE,Group.Category.HELICOPTER,Group.Category.GROUND,Group.Category.SHIP}) do
            for _,g in pairs(coalition.getGroups(side,category) or {}) do
                if g:isExist() then for _,u in pairs(g:getUnits() or {}) do
                    local good,id=pcall(function()
                        if u:isExist() and u:getLife()>0 and u:getCoalition()==side then return u:getID() end
                    end)
                    if good and id and not seen[id] then seen[id]=true;observers[#observers+1]=u end
                end end
            end
        end
        table.sort(observers,function(a,b)return a:getID()<b:getID() end)
        local checked,available=0,0
        local surfaceContacts={}
        for i=1,math.min(32,#observers) do
            Fleet.intel.redCursor=(Fleet.intel.redCursor or 0)%#observers+1
            local u=observers[Fleet.intel.redCursor]
            checked=checked+1
            local detected=Fleet.intel.detect(u,coalition.side.BLUE)
            if detected then
                available=available+1
                local desc=u:getDesc()
                local surface=desc and (desc.category==Unit.Category.GROUND_UNIT or desc.category==Unit.Category.SHIP)
                for _,entry in ipairs(detected) do
                    pcall(Fleet.intel.note,side,entry,now,u:getName())
                    if surface then
                        -- Own observer location is useful even when the contact
                        -- has no range/position; it is not the contact location.
                        entry.observerPoint=u:getPoint()
                        surfaceContacts[#surfaceContacts+1]=entry
                    end
                end
            end
        end
        if reportSurface then
            reportSurface(surfaceContacts,now,Fleet.intel.ownHits)
            Fleet.intel.ownHits={}
        end
        local total,located,identified=Fleet.intel.summary(side,now)
        local incoming=Fleet.intel.incoming[side] or {}
        local function label(v)
            return tostring(v or "-"):gsub("[^%w_.%-]","_"):sub(1,64)
        end
        local records={}
        for id,row in pairs(Fleet.intel.contacts[side] or {}) do
            if id~="count" then records[#records+1]={id=id,row=row} end
        end
        table.sort(records,function(a,b)
            if a.row.at==b.row.at then return a.id<b.id end
            return a.row.at>b.row.at
        end)
        local wire={}
        for i=1,math.min(100,#records) do
            local item=records[i];local r=item.row
            wire[#wire+1]=table.concat({item.id,math.max(0,math.floor(now-r.at)),r.visible and 1 or 0,
                r.identified and 1 or 0,label(r.label),label(r.observer),
                r.located and math.floor(r.position.x) or "-",r.located and math.floor(r.position.z) or "-",r.ranged and 1 or 0},":")
        end
        log(string.format("red intel %s %d %d %d %d %d %d %d %d %d %s",session,elapsed,#observers,checked,available,
            total,located,identified,incoming.shots or 0,incoming.hits or 0,#wire>0 and table.concat(wire,"|") or "none"))
    end)
    if not ok and now>=(Fleet.intel.redWarning or 0) then Fleet.intel.redWarning=now+60;warn("Red intelligence: "..tostring(err)) end
end
world.addEventHandler({onEvent=function(_,e)Fleet.intel.event(e)end})

