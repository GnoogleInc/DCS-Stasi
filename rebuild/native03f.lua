-- Rayak fleet integration: native dynamic slots + legacy uncontrolled ramp groups.
-- All native mutations happen in the regular poll, never in a world event callback.
local fleet=Fleet.new()
local BLUE=coalition.side.BLUE
local started=timer.getTime()
local lastReport=-100
local active={}
local losses={}
local rampDisabled=false
local sequence=0
local pauseSyncUntil=0
local nextRamp=started+5
local warned={}
local retryAt={}
local lastRampReport=""
local function log(s) env.info("[STASI-03f] "..s) end
local function warn(s)
    if not warned[s] then warned[s]=true;env.warning("[STASI-03f] "..s) end
end
local function base()
    local b=Airbase.getByName("Rayak")
    if b and b:getID()==32 and b:getCoalition()==BLUE then return b end
end
local function key(u) return u:getName().."#"..tostring(u:getID()) end
local function distance(p,q)
    return (p.x-q.x)^2+(p.z-q.z)^2
end
-- Use the previous fleet's bounding-box radii and conservative fallbacks.
local radii={["Su-25T"]=12,["A-10A"]=12.45,["MiG-21Bis"]=9.61,["AH-64D_BLK_II"]=13.6,["C-130J-30"]=28}
local function footprint(desc,fallback)
    local b=desc and desc.box
    if not b or not b.min or not b.max then return fallback end
    return math.max(fallback,math.sqrt(math.max(math.abs(b.min.x),math.abs(b.max.x))^2+
        math.max(math.abs(b.min.z),math.abs(b.max.z))^2))
end
local function spec(kind)
    local ok,d=pcall(Unit.getDescByName,kind)
    if not ok or not d then return nil end
    local mode=d.category==Unit.Category.HELICOPTER and "helicopter" or
        d.category==Unit.Category.AIRPLANE and "plane" or nil
    if not mode then return nil end
    local rad=footprint(d,radii[kind] or 16)
    if mode=="plane" and rad>=24 then mode="large" end
    return {mode=mode,rad=rad}
end
local function rows(b)
    local list={}
    for _,s in pairs(assert(b:getParking(true),"parking unavailable")) do
        local p=s.vTerminalPos
        if p and type(p.x)=="number" and type(p.y)=="number" and type(p.z)=="number" and type(s.Term_Index)=="number" and s.TO_AC~=true and s.TO_AC~=1 and (s.Term_Type==40 or s.Term_Type==72 or s.Term_Type==104) then
            list[#list+1]={id=s.Term_Index,kind=s.Term_Type,x=p.x,y=p.y,z=p.z,free=true}
        end
    end
    return list
end
local function clear(s,rad,ignore)
    local ok=true
    local p={x=s.x,y=s.y,z=s.z}
    local cats={Object.Category.UNIT,Object.Category.STATIC}
    if Object.Category.CARGO then cats[#cats+1]=Object.Category.CARGO end
    if Object.Category.SCENERY then cats[#cats+1]=Object.Category.SCENERY end
    world.searchObjects(cats,{id=world.VolumeType.SPHERE,params={point=p,radius=rad+65}},function(o)
        if ignore and o:getName()==ignore then return true end
        if not o:isExist() then return true end
        local q=o:getPoint()
        local r=footprint(o.getDesc and o:getDesc(),18)
        if not q or (math.abs(p.y-q.y)<32 and distance(p,q)<(rad+r+4)^2) then ok=false;return false end
        return true
    end)
    return ok
end
local function blocks()
    local list={}
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d then list[#list+1]={x=d.stand.x,z=d.stand.z,rad=d.rad} end
    end
    return list
end
local function reserve(b)
    local list=rows(b)
    local keep,reserved=Parking.reserve(list,blocks(),clear)
    return list,keep,reserved
end
local function failDisplay(r,why)
    -- Uncertain native mutations are not retried; never manufacture stock.
    if r.state=="available" then r.state="held" end
    rampDisabled=true
    warn(r.id.." "..why.."; ramp changes suspended")
end
local function create(b,r,now,list,keep,reserved)
    local info=spec(r.kind)
    if not info then r.noDisplay=true;warn("no model descriptor "..r.kind);return false end
    if not reserved.plane and not reserved.large then return false,"no arrival reserve" end
    local excluded={}
    for _,v in ipairs(list) do
        if (retryAt[r.kind..":"..v.id] or 0)>now then excluded[v.id]=true end
    end
    local s=Parking.choose(list,keep,info.mode,info.rad,clear,excluded)
    if not s then return false,"no clear compatible stand" end
    local fresh=false
    for _,v in ipairs(rows(b)) do
        if v.id==s.id and v.kind==s.kind and distance(s,v)<1 then fresh=true end
    end
    if not fresh or not clear(s,info.rad) then return false,"stand changed" end
    sequence=sequence+1
    local name="AS-PARK-"..r.id.."-"..sequence
    local d={name=name,stand=s,rad=info.rad,phase="creating",since=now}
    r.display=d
    local p={type="TakeOffParking",action="From Parking Area",airdromeId=b:getID(),
        x=s.x,y=s.z,alt=s.y,alt_type="BARO",speed=0,task={id="ComboTask",params={tasks={}}}}
    local data={name=name.."-GROUP",task="Nothing",uncontrolled=true,lateActivation=false,
        route={points={p}},units={{name=name,type=r.kind,skill="High",parking=s.id,x=s.x,y=s.z,
        alt=s.y,speed=0,heading=0,psi=0,callsign={1,1,1,name="Enfield11"},
        onboard_num=string.format("%03d",sequence%999+1),payload={pylons={},fuel=0,flare=0,chaff=0,gun=0}}}}
    local cat=info.mode=="helicopter" and Group.Category.HELICOPTER or Group.Category.AIRPLANE
    log("BEFORE addGroup "..r.id.." "..r.kind.." stand="..s.id)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,cat,data)
    if not ok or not g then failDisplay(r,"addGroup uncertain");return true end
    log("AFTER addGroup "..r.id)
    return true
end
local function retire(r,d,now)
    if d.phase=="retiring" then return false end
    local u=Unit.getByName(d.name)
    if not u or not u:isExist() then
        failDisplay(r,"display absent before retirement");return false
    end
    if d.unitId~=u:getID() or u:getPlayerName() then
        failDisplay(r,"display identity changed");return false
    end
    local g=Group.getByName(d.name.."-GROUP")
    if not g or not g:isExist() or g:getID()~=d.groupId then
        failDisplay(r,"display group identity changed");return false
    end
    d.phase="retiring";d.since=now
    log("BEFORE retire "..r.id)
    local ok=pcall(g.destroy,g)
    if not ok then failDisplay(r,"retirement uncertain") else log("AFTER retire "..r.id) end
    -- No further access to this native handle.
    return true
end
local function updateDisplays(now,players)
    -- Observe existing representations before allowing any new native operation.
    local pending=false
    local removeR,removeD
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d then
            local u=Unit.getByName(d.name)
            if d.phase=="retiring" then
                if not u or not u:isExist() then r.display=nil
                elseif now-d.since>8 then failDisplay(r,"retirement still present")
                else pending=true end
            elseif d.phase=="creating" then
                if u and u:isExist() then
                    local g=Group.getByName(d.name.."-GROUP")
                    local p=u:getPoint()
                    if g and g:isExist() and u:getTypeName()==r.kind and not u:getPlayerName() then
                        d.unitId=u:getID();d.groupId=g:getID();d.phase="visible"
                        if u:inAir() or distance(p,d.stand)>16^2 or not clear(p,d.rad,d.name) then
                            retryAt[r.kind..":"..d.stand.id]=now+60
                            log("postcheck blocked "..r.id.." stand="..d.stand.id.."; cooling down stand")
                            d.blocked=true;removeR,removeD=r,d
                        else log("parked "..r.id.." "..r.kind.." stand="..d.stand.id) end
                    else failDisplay(r,"post-spawn identity not confirmed") end
                elseif now-d.since>8 then failDisplay(r,"display not observed")
                else pending=true end
            elseif d.phase=="visible" then
                if not u or not u:isExist() or u:getID()~=d.unitId then
                    if losses[d.name.."#"..tostring(d.unitId)] then
                        if r.state=="available" then Fleet.loss(r) end
                        r.display=nil
                    else failDisplay(r,"display disappeared without verified loss") end
                elseif u:getLife()<=0 then
                    if r.state=="available" then Fleet.loss(r) end
                    r.display=nil
                elseif r.state~="available" or d.blocked then
                    removeR,removeD=r,d
                else
                    for _,p in pairs(players) do
                        if not p.airborne and distance(p.point,d.stand)<(p.rad+d.rad+4)^2 then
                            removeR,removeD=r,d;break
                        end
                    end
                end
            end
        end
    end
    if removeR and not pending and not rampDisabled then
        retire(removeR,removeD,now);return true
    end
    return pending or removeR~=nil
end
local function roster(b)
    local list=coalition.getPlayers(BLUE)
    assert(type(list)=="table","roster unavailable")
    local out={}
    for _,u in pairs(list) do
        local id=key(u)
        local kind=u:getTypeName()
        local info=spec(kind)
        if info then
            local p=u:getPoint()
            local air=u:inAir()
            assert(type(air)=="boolean" and p,"invalid player observation")
            -- DCS may report the same multicrew unit more than once.
            out[id]={kind=kind,point=p,airborne=air,rad=info.rad,
                near=not air and distance(p,b:getPoint())<=4000^2}
        end
    end
    return out
end
local function reconcile(b,players)
    local unknown=false
    for id,p in pairs(players) do
        local r=active[id]
        if not r then
            if p.near and not losses[id] then
                r=Fleet.claim(fleet,p.kind,id)
                if r then
                    active[id]=r
                    log("checkout "..r.id.." "..r.kind)
                end
            end
        end
        if r and r.kind==p.kind then r.missing=0
        else
            unknown=true
            warn("unclaimed native aircraft "..p.kind.."; stock writes paused until resolved")
        end
    end
    for id,r in pairs(active) do
        if losses[id] then
            Fleet.loss(r);active[id]=nil
            log("confirmed loss "..r.id)
        elseif not players[id] then
            -- A roster absence is not a loss or permission to duplicate a live unit.
            local name=id:match("^(.*)#%d+$")
            assert(name,"invalid active identity")
            local u=Unit.getByName(name)
            if u and u:isExist() and key(u)==id then
                r.missing=0 -- native AI/disconnected entity still exists
            else
                r.missing=(r.missing or 0)+1
                if r.missing>=2 and not r.display then
                    Fleet.release(r,id);active[id]=nil
                    log("return/recover to Rayak "..r.id)
                end
            end
        end
    end
    return not unknown
end
local function publish(b,stock)
    local w=assert(b:getWarehouse(),"warehouse unavailable")
    local types={}
    for k in pairs(stock) do types[#types+1]=k end
    table.sort(types)
    for _,k in ipairs(types) do
        local before=w:getItemCount(k)
        assert(type(before)=="number","native stock unavailable "..k)
        if before~=stock[k] then
            w:setItem(k,stock[k])
            if w:getItemCount(k)~=stock[k] then error("native stock not verified "..k) end
            log("warehouse "..k.." "..before.." -> "..stock[k])
        end
    end
end
local function status(event)
    local stock,sum=Fleet.counts(fleet)
    local parts={}
    for k,n in pairs(stock) do parts[#parts+1]=k..":"..n end
    table.sort(parts)
    local line=string.format("[STASI-03f] elapsed=%.1f %s Rayak | stock=%s | occupied=%d | parked=%d | held=%d | lost=%d",
        timer.getTime()-started,event,table.concat(parts,","),sum.occupied,sum.parked,sum.held,sum.lost)
    env.info(line);return line
end
-- Internal delivery receipt entry point. Only a future delivery adapter may call
-- this AFTER physical arrival and handoff are verified; not a public purchase command.
StasiFleet={}
function StasiFleet.acceptDelivered(receipt,kind,destination)
    if destination~="Rayak" or not base() then return nil,"destination unavailable" end
    if type(kind)~="string" then return nil,"invalid aircraft" end
    local ok,info=pcall(spec,kind)
    if not ok or not info then return nil,"unsupported aircraft" end
    local r,result=Fleet.credit(fleet,receipt,kind)
    if not r then return nil,result end
    if result=="accepted" then log("delivery credited "..r.id.." "..kind) end
    return r.id,result
end
local E=world.event
world.addEventHandler({onEvent=function(_,e)
    if not e.initiator then return end
    if e.id==E.S_EVENT_BIRTH or e.id==E.S_EVENT_PLAYER_ENTER_UNIT then
        -- Defer stock sync after native entry; do not mutate the world in callbacks.
        local ok,name=pcall(function()return e.initiator:getName()end)
        if ok and type(name)=="string" and not name:match("^AS%-PARK%-") then pauseSyncUntil=timer.getTime()+3 end
    elseif e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_EJECTION or
        (E.S_EVENT_UNIT_LOST and e.id==E.S_EVENT_UNIT_LOST) then
        local ok,id=pcall(key,e.initiator)
        if ok and (active[id] or id:match("^AS%-PARK%-")) then losses[id]=true end
    end
end})
local function tick(_,now)
    local ok,err=pcall(function()
        local b=assert(base(),"Rayak unavailable")
        local players=roster(b)
        local safe=reconcile(b,players)
        local busy=updateDisplays(now,players)
        busy=debugPoll(b,now,safe and now>=pauseSyncUntil,busy)
        if safe and now>=pauseSyncUntil then
            local stock=Fleet.counts(fleet);publish(b,stock)
            if not busy and not rampDisabled and now>=nextRamp then
                nextRamp=now+15
                local list,keep,reserved=reserve(b)
                local tried,waiting,reasons={},{},{}
                for _,r in ipairs(fleet.records) do
                    if r.state=="available" and not r.display and not r.noDisplay and not tried[r.kind] then
                        tried[r.kind]=true
                        local info=spec(r.kind)
                        if info then waiting[#waiting+1]={r=r,rad=info.rad}
                        else r.noDisplay=true;warn("no model descriptor "..r.kind) end
                    end
                end
                -- Legacy refreshRamp allocated the largest airframes first.
                table.sort(waiting,function(a,b)
                    if a.rad~=b.rad then return a.rad>b.rad end
                    return a.r.id<b.r.id
                end)
                local spawned=false
                for _,v in ipairs(waiting) do
                    local made,why=create(b,v.r,now,list,keep,reserved)
                    if made then nextRamp=now+2;spawned=true;lastRampReport="";break end
                    reasons[#reasons+1]=v.r.kind..": "..tostring(why or "unavailable")
                end
                if not spawned and #waiting>0 then
                    local report="ramp waiting: free compatible stands="..#list..
                        " large reserve="..tostring(reserved.large and reserved.large.id or "-")..
                        " plane reserve="..tostring(reserved.plane and reserved.plane.id or "-")..
                        " | "..table.concat(reasons,"; ")
                    if report~=lastRampReport then log(report);lastRampReport=report end
                end
            end
        end
        if now-lastReport>=15 then status("heartbeat");lastReport=now end
    end)
    if not ok then rampDisabled=true;warn("poll error: "..tostring(err)) end
    return now+2
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Shared fleet",nil,function()
    local ok,line=pcall(status,"status")
    if ok then trigger.action.outText(line,15) end
end)
timer.scheduleFunction(tick,{},started+2)
log("ready; native dynamic slots and automatic ramp")
