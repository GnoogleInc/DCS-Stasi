-- Session-local native objects, persistent campaign receipts and repair clocks.
Fleet.services={}
do
local S=Fleet.services
local function clock() return campaignOffset+math.floor(timer.getTime()-started) end
local function count(rows) local n=0;for _ in pairs(rows) do n=n+1 end;return n end
local function round(x)return math.floor(x+0.5)end
local function notify(text)
    log("services "..text)
    pcall(trigger.action.outTextForCoalition,BLUE,"Stasi | "..text,12)
end
local function empty()
    return {blue=0,red=0,saved=0,expired=0,serial=0,nextRun=0,last=0,regroup=0,
        repairs={},pilots={},auto={},losses={},sead={}}
end
S.state=empty()
function S.restoreFlight(s,rows,records)
    local function farp(id)
        local r=records[id]
        return r and ground.recipes[r.recipe].staticFarp
    end
    for id in pairs(s.auto) do if not farp(id) then return false end end
    local f=s.flight
    if not f then return true end
    local r=rows[f.cargo]
    if not r or not r.wasLoaded or r.amount~=250 or not farp(f.site) then return false end
    r.state="l"
    return true
end
function S.split(raw)
    if not raw then return nil end
    local body,wire=raw:match("^(.+)~(v:[^~]+)$")
    if not body then return nil end
    local data=empty()
    local header=false
    for row in wire:gmatch("[^|]+") do
        local tag=row:sub(1,1)
        local v={}
        for n in row:gmatch(":(%-?%d+)") do v[#v+1]=tonumber(n) end
        if tag=="v" and not header and #v==8 then
            data.blue,data.red,data.saved,data.expired,data.serial,data.nextRun,data.last,data.regroup=unpack(v)
            header=true
        elseif tag=="r" or tag=="w" then
            if #v~=2 or not territoryCapture.byId[v[1]] or territoryCapture.byId[v[1]].kind~="airbase" then return nil end
            data.repairs[tag..v[1]]=v[2]
        elseif tag=="s" and #v==2 then
            if not territoryCapture.byId[v[1]] or data.sead[v[1]] then return nil end
            data.sead[v[1]]=v[2]
        elseif tag=="a" and #v==1 then data.auto[v[1]]=true
        elseif tag=="p" and #v==5 then
            -- A player aircraft cannot survive rehosting. Put its passenger
            -- at the last verified position so another helicopter can collect.
            data.pilots[v[1]]={x=v[2],z=v[3],finish=v[4]}
        elseif tag=="f" and #v==5 then
            data.flight={cargo=v[1],site=v[2],x=v[3],z=v[4],departed=v[5]}
        elseif tag=="l" and #v==1 then data.losses[#data.losses+1]=v[1]
        else return nil end
    end
    if header then return body,data end
end
function S.snapshot()
    local s=S.state
    local rows={table.concat({"v",s.blue,s.red,s.saved,s.expired,s.serial,s.nextRun,s.last,s.regroup},":")}
    for k,v in pairs(s.repairs) do rows[#rows+1]=k:sub(1,1)..":"..k:sub(2)..":"..v end
    for id,p in pairs(s.pilots) do
        rows[#rows+1]=table.concat({"p",id,round(p.x),round(p.z),p.finish,p.carrier and 1 or 0},":")
    end
    for id,finish in pairs(s.sead) do
        if finish>clock() then rows[#rows+1]="s:"..id..":"..finish end
    end
    for id in pairs(s.auto) do rows[#rows+1]="a:"..id end
    for _,at in ipairs(s.losses) do rows[#rows+1]="l:"..at end
    local f=s.flight
    if f then rows[#rows+1]=table.concat({"f",f.cargo,f.site,round(f.x),round(f.z),f.departed},":") end
    return table.concat(rows,"|")
end
function S.closed(id,kind)
    return (S.state.repairs[kind..id] or 0)>clock()
end
function S.bill(site,amount)
    if site.owner=="blue" or site.owner=="red" then
        S.state[site.owner]=S.state[site.owner]+amount
    end
    checkpointRequested=true
end
function S.damage(site,kind)
    if S.closed(site.id,kind) then return end
    S.state.repairs[kind..site.id]=clock()+(kind=="r" and 900 or 1200)
    S.bill(site,kind=="r" and 20000 or 10000)
    if site.owner=="blue" then notify(site.name..(kind=="r" and " runway closed for 15 minutes" or " warehouse offline for 20 minutes")) end
end
function S.redLoss()
    local s,now=S.state,clock()
    if now<s.regroup then return end
    local recent={}
    for _,t in ipairs(s.losses) do if now-t<=600 then recent[#recent+1]=t end end
    recent[#recent+1]=now
    if #recent>=3 then
        s.regroup=now+600;recent={}
        log("red regroup until "..s.regroup)
    end
    s.losses=recent;checkpointRequested=true
end
function S.resting(role)
    return clock()<S.state.regroup and (role=="strike" or role=="bomber")
end

-- Record only low-level impact observations within native runway rectangles.
local runways,stores,watch,seen={},{},{},{}
function S.runwayAt(p)
    for _,r in ipairs(runways) do
        local x,z=p.x-r.x,p.z-r.z
        if math.abs(x*r.c+z*r.d)<=r.length/2 and math.abs(z*r.c-x*r.d)<=r.width/2 then return r.site end
    end
end
function S.indexFields()
    runways={}
    for _,site in ipairs(territoryMap.sites) do
        if site.kind=="airbase" then
            local ok,rs=pcall(garrison.airfield,site)
            if ok then for _,r in pairs(rs or {}) do
                runways[#runways+1]={site=site,x=r.position.x,z=r.position.z,c=math.cos(-r.course),d=math.sin(-r.course),length=r.length,width=r.width}
            end end
        end
    end
end
local function sample(_,now)
    if not ready or terminal then watch={};return end
    for weapon,row in pairs(watch) do
        local ok,p=pcall(function()if weapon:isExist() then return weapon:getPoint() end end)
        if not ok or not p then
            if row.site and row.at and now-row.at<0.3 then S.damage(row.site,"r") end
            watch[weapon]=nil
        elseif now>row.untilTime then watch[weapon]=nil
        else
            row.site=S.runwayAt(p)
            if row.site and math.abs(p.y-land.getHeight({x=p.x,y=p.z}))<25 then row.at=now
            else row.at=nil end
        end
    end
    if next(watch) then return now+0.05 end
end
local function incident(e)
    if not ready or terminal then return end
    local w=e.weapon
    if e.id==E.S_EVENT_SHOT and w and count(watch)<64 then
        local desc=w:getDesc()
        if not desc or desc.category~=Weapon.Category.BOMB then return end
        local now=timer.getTime()
        if not next(watch) then timer.scheduleFunction(sample,{},now+0.05) end
        watch[w]={untilTime=now+300}
    elseif e.id==E.S_EVENT_HIT and w and watch[w] then
        local p=e.pos or w:getPoint()
        if point(p) and p.y and math.abs(p.y-land.getHeight({x=p.x,y=p.z}))<10 then
            local site=S.runwayAt(p)
            if site then S.damage(site,"r");watch[w]=nil end
        end
    elseif e.id==E.S_EVENT_EJECTION and e.initiator then
        local id=key(e.initiator)
        if not active[id] or seen[id]==active[id] or count(S.state.pilots)>=12 then return end
        local p=e.initiator:getPoint()
        if not point(p) then return end
        for _,s in ipairs(territoryMap.sites) do
            if s.owner=="blue" and garrison.inside(s,p) then return end
        end
        seen[id]=active[id]
        local s=S.state
        s.serial=s.serial+1
        s.pilots[s.serial]={x=round(p.x),z=round(p.z),finish=clock()+3600}
        checkpointRequested=true
        notify("Pilot "..s.serial.." needs rescue. Check Commander or F10.")
    end
end
world.addEventHandler({onEvent=function(_,e)
    local ok,err=pcall(incident,e)
    if not ok then warn("Field service event: "..tostring(err)) end
end})

-- A warehouse is a mission static, separate from DCS's native inventories.
function S.depots(players,now,mutate)
    for _,site in ipairs(territoryMap.sites) do
        if site.kind=="airbase" then
            local store=stores[site.id]
            if store and store.confirmed then
                local o=StaticObject.getByName(store.name)
                if o and o:isExist() then
                    store.missing=nil
                    if o.getLife and o:getLife()<=0 then
                        store.confirmed=false;S.damage(site,"w")
                    end
                else
                    -- A transient lookup failure is not a destruction receipt.
                    store.missing=store.missing or now
                    if now-store.missing>=10 then
                        store.confirmed=false;S.damage(site,"w")
                    end
                end
            elseif mutate and not S.closed(site.id,"w") and now>=(store and store.retry or 0) then
                local near=false
                for _,u in pairs(players) do if distance(u.point,site)<30000^2 then near=true;break end end
                if near and site.owner~="neutral" then
                    local row={retry=now+90,name="Stasi Depot "..site.id.." "..now}
                    stores[site.id]=row
                    local rs,ps=garrison.airfield(site)
                    local p=rs and garrison.position({site=site},95,{},rs,ps)
                    if p and clear(p,30) then
                        local id=garrison.sceneCountry(site)
                        if not id then return false end
                        local o=coalition.addStaticObject(id,{name=row.name,type="Small werehouse 1",shape_name="s1",
                            category="Fortifications",x=p.x,y=p.z,heading=0,dead=false})
                        row.confirmed=o and o:isExist() and StaticObject.getByName(row.name)~=nil
                    end
                    return true
                end
            end
        end
    end
end

local function unmark(p)
    if p.mark then pcall(trigger.action.removeMark,p.mark);p.mark=nil end
end
local function refuge(p)
    for _,s in ipairs(territoryMap.sites) do
        if s.kind=="airbase" and s.owner=="blue" and garrison.inside(s,p) then return true end
    end
    for _,r in ipairs(ground.records) do
        if r.alive and ground.recipes[r.recipe].staticFarp and distance(r,p)<250^2 and ground.liveFarp(r.id) then return true end
    end
    return false
end
function S.rescue(players,now)
    local s=S.state
    for id,p in pairs(s.pilots) do
        local rider=p.carrier and players[p.carrier]
        if now>=p.finish then
            s.expired=s.expired+1;s.pilots[id]=nil;unmark(p);checkpointRequested=true
            notify("Pilot "..id.." rescue window expired")
        elseif rider then
            p.x,p.z=round(rider.point.x),round(rider.point.z)
            if not rider.airborne and refuge(p) then
                local u=Unit.getByName(p.carrier:match("^(.*)#%d+$"))
                if u and key(u)==p.carrier and transport.stationary(u) then
                    s.saved=s.saved+1;s.pilots[id]=nil;checkpointRequested=true
                    notify("Pilot "..id.." rescued. $5,000 credited on save.")
                end
            end
        else
            if p.carrier then p.carrier=nil;checkpointRequested=true end
            if not p.mark then
                local mark=2200000+id
                local ok,result=pcall(trigger.action.markToCoalition,mark,"Rescue pilot "..id,
                    {x=p.x,y=0,z=p.z},BLUE,true,"Hold within 100 m below 30 m for 15 seconds")
                if ok and result~=false then p.mark=mark end
            end
            local candidate
            for k,u in pairs(players) do
                local info=spec(u.kind)
                if active[k] and active[k].state=="occupied" and info and info.mode=="helicopter" and distance(p,u.point)<=100^2 then
                    local height=u.point.y-land.getHeight({x=u.point.x,y=u.point.z})
                    if height<=30 and (not candidate or k<candidate) then candidate=k end
                end
            end
            if candidate~=p.candidate then p.candidate,p.since=candidate,now end
            if candidate and now-p.since>=15 then
                p.carrier=candidate;p.candidate=nil;unmark(p);checkpointRequested=true
                notify("Pilot "..id.." aboard. Land and stop at a Blue airbase or FARP.")
            end
        end
    end
end

function S.setAuto(id,on)
    if on and not ground.liveFarp(id) then return false,"Select a live FARP" end
    S.state.auto[id]=on or nil
    checkpointRequested=true
    return true,on and "Automatic resupply enabled" or "Automatic resupply disabled. Flights already dispatched will finish."
end
local function nextBase()
    local s=S.state
    local ids={}
    for id in pairs(s.auto) do
        if not ground.records[id] or not ground.records[id].alive then
            s.auto[id]=nil;checkpointRequested=true
        elseif ground.liveFarp(id) and transport.stock(id)<500 then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do if id>s.last then return id end end
    return ids[1]
end
local function launch(f,now)
    local site=ground.liveFarp(f.site)
    if not site then return false end
    local dest
    for i=1,12 do
        local a=i*math.pi/6
        local p={x=site.x+190*math.cos(a),z=site.z+190*math.sin(a)}
        if ground.remoteFarpPosition(base(),p,20,false) then dest=p;break end
    end
    if not dest then return false end
    local start={x=f.x,z=f.z,y=land.getHeight({x=f.x,y=f.z})+300}
    local route=ground.charterRoute(start,dest)
    local info=Unit.getDescByName("UH-1H")
    if not route or not info then return false end
    local name="Stasi Resupply "..debugSession:sub(1,8).." "..f.cargo
    local unit=name.." 1"
    local ok,g=Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.HELICOPTER,{
        name=name,x=f.x,y=f.z,task="Transport",route={points=route},
        units={{name=unit,type="UH-1H",x=f.x,y=f.z,alt=route[1].alt,speed=55,skill="Excellent",
            heading=math.atan2(dest.z-f.z,dest.x-f.x),payload={pylons={},fuel=info.fuelMassMax or 500,flare=0,chaff=0,gun=0}}}})
    if not ok or not g then return false end
    f.name=name;f.unit=unit;f.spawned=now
    return true
end
local function finish(f,success,reason)
    local r=transport.records[f.cargo]
    r.state=success and "d" or "x"
    r.destination=success and f.site or 0
    S.state.flight=nil;checkpointRequested=true
    notify("FARP "..f.site.." | "..reason)
end
function S.freight(now,dispatch)
    local s=S.state
    local f=s.flight
    if not f then
        if dispatch==false or now<s.nextRun or #transport.records>=transport.limit or ground.available()<250 or S.closed(ground.hq,"w") then return false end
        local id=nextBase()
        if not id then return false end
        local p=base():getPoint()
        f={cargo=#transport.records+1,site=id,x=round(p.x),z=round(p.z),departed=now}
        s.last=id;s.nextRun=now+60;checkpointRequested=true
        if not launch(f,now) then return false end
        transport.records[f.cargo]={id=f.cargo,amount=250,state="l",destination=0}
        s.flight=f;s.nextRun=now+600
        notify("250 supplies dispatched to FARP "..id)
        return true
    end
    local target=ground.records[f.site]
    if not target or not target.alive or now-f.departed>3600 then
        finish(f,false,"Supply flight expired or destination lost")
        if f.unitId then
            local u,_,_,g=Fleet.aircraft.lookup(f.name,f.unit,"UH-1H",BLUE)
            if u and u:getID()==f.unitId and g:getID()==f.groupId and #g:getUnits()==1 then
                g:destroy()
                return true
            end
        end
        return false
    end
    if not f.name then
        if dispatch==false or now<(f.retry or 0) then return false end
        f.retry=now+30
        return launch(f,now)
    end
    if now-f.spawned<5 then return false end
    local u,_,_,g=Fleet.aircraft.lookup(f.name,f.unit,"UH-1H",BLUE)
    if not u or u:getLife()<=0 or (f.unitId and (u:getID()~=f.unitId or g:getID()~=f.groupId)) then
        f.missing=f.missing or now
        if now-f.missing>=30 then finish(f,false,"Supply helicopter lost") end
        return false
    end
    f.unitId=u:getID();f.groupId=g:getID();f.missing=nil
    local p=u:getPoint()
    f.x=round(p.x);f.z=round(p.z)
    if distance(target,p)<=350^2 and transport.stationary(u) and ground.liveFarp(f.site) then
        if transport.stock(f.site)+250>transport.capacity then return false end
        finish(f,true,"250 supplies delivered")
        if #g:getUnits()==1 then g:destroy() end
        return true
    end
    return false
end

function S.tick(players,mutate)
    local now=clock()
    if now<(S.next or 0) then return false end
    S.next=now+2
    if not S.indexed then S.indexFields();S.indexed=true end
    for k,finish in pairs(S.state.repairs) do
        if now>=finish then
            S.state.repairs[k]=nil;checkpointRequested=true
            local site=territoryCapture.byId[tonumber(k:sub(2))]
            if site.owner=="blue" then notify(site.name..(k:sub(1,1)=="r" and " runway reopened" or " warehouse repaired")) end
        end
    end
    S.rescue(players,now)
    if mutate and S.freight(now,next(players)~=nil) then return true end
    return S.depots(players,now,mutate)
end
function S.poll(players,mutate)
    local ok,busy=pcall(S.tick,players,mutate)
    if not ok then
        if clock()>=(S.warning or 0) then warn("Field services: "..tostring(busy));S.warning=clock()+60 end
        return false
    end
    return busy
end
end
