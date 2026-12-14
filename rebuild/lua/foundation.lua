-- Pure session fleet. Adapted from legacy fleet.lua's serial records.
local Fleet={}
local opening={["A-10A"]=4,["AH-64D_BLK_II"]=2,["C-130J-30"]=1,["MiG-21Bis"]=4,["Su-25T"]=4}
local function add(s,kind)
    s.next=s.next+1
    local r={id=string.format("AS-%03d",s.next),kind=kind,state="available"}
    s.records[#s.records+1]=r;s.types[kind]=true
    return r
end
function Fleet.new()
    local s={records={},types={},receipts={},next=0}
    local kinds={}
    for k in pairs(opening) do kinds[#kinds+1]=k end
    table.sort(kinds)
    for _,k in ipairs(kinds) do for i=1,opening[k] do add(s,k) end end
    return s
end
function Fleet.credit(s,receipt,kind)
    if type(receipt)~="string" or #receipt==0 or #receipt>128 or type(kind)~="string" or
        #kind==0 or #kind>80 or not kind:match("^[%w _/%-%.]+$") then return nil,"invalid" end
    local prior=s.receipts[receipt]
    if prior then
        if prior.kind~=kind then return nil,"conflict" end
        return prior,"replay"
    end
    local r=add(s,kind);s.receipts[receipt]=r
    return r,"accepted"
end
function Fleet.claim(s,kind,key)
    for _,r in ipairs(s.records) do
        if r.key==key and r.state=="occupied" then
            if r.kind~=kind then return nil,"identity conflict" end
            return r,"existing"
        end
    end
    for _,r in ipairs(s.records) do
        if r.kind==kind and r.state=="available" then
            r.state="occupied";r.homeStand=nil;r.key=key;r.missing=0;return r,"claimed"
        end
    end
    return nil,"no stock"
end
function Fleet.release(r,key)
    if r.state~="occupied" or r.key~=key then return false end
    r.state="available";r.key=nil;r.missing=nil
    return true
end
function Fleet.loss(r)
    if r.state=="lost" then return false end
    r.state="lost";r.key=nil;r.missing=nil
    return true
end
function Fleet.counts(s)
    local stock={};for k in pairs(s.types) do stock[k]=0 end
    local summary={available=0,occupied=0,held=0,lost=0,parked=0,removed=0}
    for _,r in ipairs(s.records) do
        summary[r.state]=summary[r.state]+1
        if r.state=="available" then
            stock[r.kind]=stock[r.kind]+1
            if r.display and r.display.phase=="visible" then summary.parked=summary.parked+1 end
        end
    end
    return stock,summary
end

-- Capacity-aware selection from legacy fleet.lua layout/park.
local Parking={}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function Parking.separated(a,b)
    return point(a) and point(b) and finite(a.rad) and finite(b.rad) and a.rad>0 and b.rad>0
        and distance(a,b)>=(a.rad+b.rad+4)^2
end
function Parking.fits(s,mode)
    return s.kind==104 or (mode=="plane" and s.kind==72) or (mode=="helicopter" and s.kind==40)
end
function Parking.choose(rows,blocks,mode,rad,clear,excluded,preferred)
    local candidates={}
    if not finite(rad) or rad<=0 then return nil end
    for _,s in ipairs(rows) do
        if point(s) and finite(s.id) and s.free and Parking.fits(s,mode) and not (excluded and excluded[s.id]) then
            local p={x=s.x,z=s.z,rad=rad}
            local ok=true
            for _,b in ipairs(blocks) do if not Parking.separated(p,b) then ok=false;break end end
            if ok then
                local cost=0
                for _,other in ipairs(rows) do
                    if other.id~=s.id and point(other) and other.free and distance(s,other)<(rad+14.6)^2 then
                        local usable=true
                        for _,b in ipairs(blocks) do
                            if not Parking.separated({x=other.x,z=other.z,rad=10.6},b) then usable=false;break end
                        end
                        if usable then cost=cost+1 end
                    end
                end
                candidates[#candidates+1]={s=s,cost=cost}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if preferred and (a.s.id==preferred)~=(b.s.id==preferred) then return a.s.id==preferred end
        if a.cost~=b.cost then return a.cost<b.cost end
        -- Prefer dedicated terminals over the scarce universal stands.
        if a.s.kind~=b.s.kind then return a.s.kind<b.s.kind end
        return a.s.id<b.s.id
    end)
    for _,c in ipairs(candidates) do if clear(c.s,rad)==true then return c.s end end
end
function Parking.reserve(rows,blocks,clear)
    local keep={}
    for _,b in ipairs(blocks) do keep[#keep+1]=b end
    local function take(mode,rad)
        local s=Parking.choose(rows,keep,mode,rad,clear)
        if s then keep[#keep+1]={x=s.x,z=s.z,rad=rad} end
        return s
    end
    local large=take("large",28)
    local plane
    if not large or #rows>=6 then plane=take("plane",12) end
    return keep,{large=large,plane=plane}
end

-- Rayak fleet integration: native dynamic slots + legacy uncontrolled ramp groups.
-- All native mutations happen in the regular poll, never in a world event callback.
local fleet=Fleet.new()
local BLUE=coalition.side.BLUE
local campaignOffset=0
local terminal=false
local terminalTime=nil
local nextIncome=600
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
local function log(s) env.info("[STASI-05h] "..s) end
local function warn(s)
    if not warned[s] then warned[s]=true;env.warning("[STASI-05h] "..s) end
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
    return {mode=mode,rad=rad,desc=d}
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
    -- A ramp-display fault holds the airframe for this session only. The display
    -- layer is rebuilt from nothing at the next host, so the fault must not be saved.
    if r.state=="available" then r.state="held";r.fault=true end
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
    for _,other in ipairs(fleet.records) do
        if other~=r and other.state=="available" and not other.display and other.homeStand then
            excluded[other.homeStand]=true
        end
    end
    local s=Parking.choose(list,keep,info.mode,info.rad,clear,excluded,r.homeStand)
    if not s then return false,"no clear compatible stand" end
    local fresh=false
    for _,v in ipairs(rows(b)) do
        if v.id==s.id and v.kind==s.kind and distance(s,v)<1 then fresh=true end
    end
    if not fresh or not clear(s,info.rad) then return false,"stand changed" end
    sequence=sequence+1
    local name="AS-PARK-"..r.id.."-"..sequence
    local d={name=name,stand=s,rad=info.rad,phase="creating",since=now}
    r.display=d;r.homeStand=s.id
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
local terminalCache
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
        if r and r.kind==p.kind then
            r.missing=0
            if not p.near then r.lastStand=nil;r.lastParkPoint=nil
            elseif not r.lastParkPoint or distance(p.point,r.lastParkPoint)>4^2 then
                -- Remember only a nearby terminal. Never use an arbitrary player position as a spawn.
                r.lastParkPoint=p.point;r.lastStand=nil
                local best=12^2
                if not terminalCache then terminalCache=b:getParking(false) or {} end
                for _,spot in pairs(terminalCache) do
                    if spot.Term_Type~=16 and spot.vTerminalPos and spot.Term_Index then
                        local d=distance(p.point,spot.vTerminalPos)
                        if d<best then r.lastStand=spot.Term_Index;best=d end
                    end
                end
            end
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
                    r.homeStand=r.lastStand;r.lastStand=nil;r.lastParkPoint=nil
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
    local line=string.format("[STASI-05h] elapsed=%.1f %s Rayak | stock=%s | occupied=%d | parked=%d | held=%d | lost=%d",
        (terminalTime or timer.getTime()-started+campaignOffset),event,table.concat(parts,","),sum.occupied,sum.parked,sum.held,sum.lost)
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
-- Host debug controls, called via typed hook messages. Native operations run on mission tick.
local debugSession=""
for i=1,8 do debugSession=debugSession..string.format("%04x",math.random(0,65535)) end
local debugQueue={}
local debugSeen={}
local debugTotal=0
local debugFlights={}
local debugFlightSerial=0
local debugLastReport=-100
local checkpointRequested=false
local outcomes={}
local paid={}
-- Physical airframe orders never use the guaranteed cargo ledger.
local aircraftPending={}
local function aircraftCount()
    local n=0
    for _ in pairs(aircraftPending) do n=n+1 end
    return n
end
local function debugAck(id,state,detail)
    local order=paid[id]
    if order and (state=="rejected" or state=="review") then
        order.reason=detail;state="applied";detail="cargo guaranteed without transport"
    end
    if state~="queued" then outcomes[id]=state;checkpointRequested=true end
    detail=tostring(detail or ""):gsub("[\r\n|]"," "):sub(1,180)
    log("debug ack session="..debugSession.." id="..id.." result="..state.." detail="..detail)
end
-- Four configured DCS warehouse entries. Keep the wire order stable.
local depot={items={"weapons.missiles.AIM_120C","weapons.missiles.AIM_9X","weapons.bombs.GBU_12","weapons.bombs.Mk_82"},mass={160,90,280,250},ready=false,blocked=false,last=-100}
function depot.parse(raw,carrier)
    local a,b,c,d=raw:match("^(%d+):(%d+):(%d+):(%d+)$")
    if not a then return nil end
    local result={tonumber(a),tonumber(b),tonumber(c),tonumber(d)}
    local weight=0
    for i,n in ipairs(result) do
        if n>1000000 then return nil end
        weight=weight+depot.mass[i]*n
    end
    if carrier and weight>(carrier=="C-130" and 18000 or carrier=="IL-76MD" and 40000 or 0) then return nil end
    return result
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        local n=w:getItemCount(item)
        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count")
        stock[i]=n
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local current=depot.read(w)
        if not depot.ready then
            for i,n in ipairs(depot.desired) do
                if current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch")
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        log("depot "..debugSession.." "..table.concat(current,":"))
    end)
    if not ok then
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        warn("warehouse paused: "..tostring(err))
    end
end
function depot.deliver(b,f,now)
    if not f.cargo then return true end
    if f.checked then return false end
    f.checked=true
    if not depot.ready or depot.blocked then return false end
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        local before=depot.read(w)
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch")
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- A paid manifest belongs to the campaign. Aircraft tracking cannot cancel it.
local function promise(q,now)
    paid[q.id]={id=q.id,kind=q.kind,cargo=q.cargo,due=now+900}
    outcomes[q.id]="applied"
    checkpointRequested=true
end

local function settle(b,order,now,reason,canWrite)
    if order.done then return end
    local before=depot.stock or depot.desired
    local target={}
    if canWrite and depot.ready and not depot.blocked then
        local ok,current=pcall(function() return depot.read(b:getWarehouse()) end)
        if ok then before=current end
    end
    for i,n in ipairs(order.cargo) do target[i]=before[i]+n end
    order.done=true
    local ok,credited=false,false
    if canWrite then ok,credited=pcall(depot.deliver,b,order,now) end
    if not ok or not credited then
        -- Never replay an additive write after an ambiguous result. The next
        -- host restores the absolute post-receipt inventory from this checkpoint.
        depot.stock=target
        depot.blocked=true
        log("depot "..debugSession.." blocked")
        log("cargo recorded for warehouse restore "..order.id)
    end
    outcomes[order.id]="complete"
    checkpointRequested=true
    log("guaranteed delivery "..order.id.." "..reason)
    log("debug flight session="..debugSession.." id="..order.id.." type="..order.kind.." state=complete")
end

local function supplierSlot()
    local used={}
    for _,f in pairs(debugFlights) do
        if not f.finished and f.slot then used[f.slot]=true end
    end
    for i=1,3 do if not used[i] then return i end end
end
StasiDebug={}
function StasiDebug.submit(session,id,action,kind,quantity,manifest)
    if session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "wrong session" end
    if terminal then return "invalid" end
    if debugSeen[id] then return "duplicate" end
    if type(kind)~="string" or #kind<1 or #kind>80 or not kind:match("^[%w _/%-%.]+$") or
        type(quantity)~="number" or quantity~=math.floor(quantity) or quantity<1 or quantity>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier" and action~="aircraft") then return "invalid" end
    if action=="aircraft" then
        if quantity~=1 or (manifest and manifest~="") then return "invalid" end
        local info=spec(kind)
        if not info or info.mode=="helicopter" then debugAck(id,"rejected","fixed-wing delivery model unavailable");return "limit" end
        local pending=aircraftCount()
        for _,o in pairs(paid) do if not o.done then pending=pending+1 end end
        if pending>=3 or #fleet.records+aircraftCount()>=250 then debugAck(id,"rejected","delivery or fleet limit");return "limit" end
    end
    local cargo=nil
    if manifest and manifest~="" then
        if action~="supplier" then return "invalid" end
        local pending=aircraftCount()
        for _,o in pairs(paid) do if not o.done then pending=pending+1 end end
        if pending>=3 then debugAck(id,"rejected","three pending deliveries");return "limit" end
        cargo=depot.parse(manifest,kind)
        if not cargo then return "invalid" end
        if not depot.ready or depot.blocked then debugAck(id,"rejected","warehouse unavailable");return "limit" end
    end
    if debugTotal>=500 or #debugQueue>=8 then debugAck(id,"rejected","debug command limit");return "limit" end
    debugSeen[id]=true;debugTotal=debugTotal+1
    debugQueue[#debugQueue+1]={id=id,action=action,kind=kind,quantity=quantity,cargo=cargo}
    if cargo then promise(debugQueue[#debugQueue],timer.getTime()) end
    if action=="aircraft" then
        aircraftPending[id]=true;outcomes[id]="restart";checkpointRequested=true
    end
    debugAck(id,"queued","awaiting mission poll")
    return "queued"
end
local supplierTypes={["C-130"]=true,["C-130J-30"]=true,["C-17A"]=true,["IL-78M"]=true,["IL-76MD"]=true}
local function flightPoint(p)
    return {x=p.x,y=p.z,alt=p.y,alt_type="BARO",speed=155,type="Turning Point",action="Turning Point",
        task={id="ComboTask",params={tasks={}}}}
end
local function flightReport(f,state)
    f.state=state
    if f.slot then log("transport "..debugSession.." "..f.id.." "..f.kind.." "..state) end
    local order=paid[f.id]
    if order then
        if order.done then return end
        if state=="lost" or state=="review" or state=="uncertain_spawn" or state=="complete" then
            order.reason=state
            return
        end
    end
    if state=="complete" or state=="lost" or state=="review" or state=="uncertain_spawn" then
        outcomes[f.id]=state=="uncertain_spawn" and "review" or state
        aircraftPending[f.id]=nil;checkpointRequested=true
    end
    log("debug flight session="..debugSession.." id="..f.id.." type="..f.kind.." state="..state)
end
-- Do not let a ramp refresh claim a taxi destination during an arrival.
local function arrivalActive()
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="review" and f.state~="uncertain_spawn" then return true end
    end
    return false
end

local function arrivalStand(b,u,f)
    local p,v=u:getPoint(),u:getVelocity()
    if v.x^2+v.z^2>=0.25 then return nil,p,"moving" end
    if not f.runways then
        local ok,list=pcall(b.getRunways,b)
        if not ok or type(list)~="table" or not next(list) then return nil,p,"runway data unavailable" end
        f.runways=list
    end
    for _,r in pairs(f.runways) do
        if not (r.position and r.position.x and r.position.z and r.course and
            r.width and r.width>0 and r.length and r.length>0) then return nil,p,"invalid runway data" end
        local dx,dz=p.x-r.position.x,p.z-r.position.z
        local c,s=math.cos(-r.course),math.sin(-r.course)
        if math.abs(dx*c+dz*s)<=r.length/2+25 and math.abs(dz*c-dx*s)<=r.width/2+15 then
            return nil,p,"runway stop"
        end
    end
    local best,stand=12^2,nil
    for _,t in pairs(b:getParking(false) or {}) do
        if (t.Term_Type==104 or t.Term_Type==72) and t.Term_Index and t.vTerminalPos then
            local d=distance(p,t.vTerminalPos)
            if d<=best then best=d;stand=t.Term_Index end
        end
    end
    if stand then return stand,p,"stand "..stand end
    return nil,p,"off stand"
end

-- Release only our verified display groups, one per safe poll. Never touch
-- player slots, campaign ownership or third-party units.
local function prepareArrival(b,now,q)
    if not supplierSlot() then return false,"three transports active" end
    if rampDisabled then return false,"ramp checks unavailable" end
    for _,r in ipairs(fleet.records) do
        local d=r.display
        if d then
            if d.phase~="visible" or r.state~="available" then return false,"ramp not ready" end
            log("clearing display for arrival "..r.id.." stand="..d.stand.id)
            r.homeStand=d.stand.id
            if not retire(r,d,now) then return false,"could not clear ramp" end
            return nil
        end
    end
    local _,_,reserved=reserve(b)
    local info=q and q.action=="aircraft" and spec(q.kind)
    local stand=info and info.mode=="plane" and (reserved.plane or reserved.large) or reserved.large
    if not stand then return false,"no clear compatible arrival stand at Rayak" end
    log("arrival ramp clear stand="..stand.id)
    return true
end

local compactEnabled=true
-- Cinematic game effects only. No new controller calls or threat simulation.
local visualArrivalFlares=true
local function startSupplier(b,q,now)
    local delivery=q.action=="aircraft"
    if q.quantity~=1 or (not delivery and not supplierTypes[q.kind]) then return false,"invalid supplier type" end
    local info=spec(q.kind)
    if not info or info.mode=="helicopter" then return false,"fixed-wing model unavailable" end
    local slot=supplierSlot()
    if not slot then return false,"three transports active" end
    debugFlightSerial=debugFlightSerial+1
    local bp=b:getPoint()
    -- Short Mediterranean arrival west of Beirut. Never substitute a land start.
    local origin=coord.LLtoLO(33.90+(slot-1)*0.04,35.30,3800+(slot-1)*400)
    local start=origin
    local surface=land.getSurfaceType({x=start.x,y=start.z})
    if surface~=3 and surface~=2 then return false,"offshore supplier origin not water" end
    local speed=155
    -- Clamp the inherited game route to the model's declared flight envelope.
    local vmax=tonumber(info.desc and info.desc.speedMax)
    if vmax and vmax>0 then speed=math.min(speed,vmax*0.7) end
    local candidate=q.resumePoint
    if candidate then
        -- Only resume an observed airborne transport in the arrival region.
        local dist2=(candidate.x-bp.x)^2+(candidate.z-bp.z)^2
        if dist2>=12000^2 and dist2<=95000^2 and candidate.y<=7500 and
           candidate.y>=land.getHeight({x=candidate.x,y=candidate.z})+750 then
            start=candidate
            speed=math.min(speed,math.max(45,candidate.speed))
            log("resuming supplier "..q.id)
        else
            log("supplier "..q.id.." position unsuitable; restarting offshore")
        end
    end
    local dx,dz=bp.x-start.x,bp.z-start.z
    local length=math.sqrt(dx*dx+dz*dz)
    local heading=math.atan2(dz,dx)
    local approach={x=bp.x-28000*dx/length,y=bp.y+2350,z=bp.z-28000*dz/length}
    approach.y=math.max(approach.y,land.getHeight({x=approach.x,y=approach.z})+1100)
    -- Compact game approach. DCS chooses runway, final circuit and touchdown.
    local compact=false
    if compactEnabled and length>20000 then
        local gate={x=bp.x-16000*dx/length,z=bp.z-16000*dz/length}
        local terrain=land.getHeight({x=gate.x,y=gate.z})
        gate.y=math.max(bp.y+1700,terrain+1100)
        if gate.y<=start.y and gate.y<=bp.y+2400 then
            approach=gate;compact=true
        end
    end
    local name="STASI-DEBUG-SUPPLY-"..debugFlightSerial
    local first=flightPoint(start);first.speed=speed
    for n,cmd in ipairs({"SetImmortal","SetInvisible","SetUnlimitedFuel"}) do
        first.task.params.tasks[n]={enabled=true,auto=false,id="WrappedAction",number=n,params={action={id=cmd,params={value=true}}}}
    end
    local stop=flightPoint(bp);stop.type="Land";stop.action="Landing";stop.airdromeId=b:getID();stop.speed=85
    local gate=flightPoint(approach)
    if compact then gate.speed=125 end
    local route=(compact or length>32000) and {first,gate,stop} or {first,stop}
    -- A short, lower offshore visual segment is opt-in through the existing
    -- compact approach switch. Preserve the terrain-checked inland route.
    if compactEnabled and start==origin then
        local low={x=origin.x,y=450,z=origin.z}
        local water=land.getSurfaceType({x=low.x,y=low.z})
        local safeLow=(water==2 or water==3) and route[2]==gate
        -- The lower visual start is abandoned if sampled terrain is too high.
        -- Do not change the stock AI landing task or the fallback route.
        if safeLow then
            for i=1,64 do
                local t=i/64
                local x,z=low.x+(approach.x-low.x)*t,low.z+(approach.z-low.z)*t
                if low.y+(approach.y-low.y)*t < land.getHeight({x=x,y=z})+300 then safeLow=false;break end
            end
        end
        if safeLow then first.alt=low.y;start=low;log("cinematic low offshore start") end
    end
    for _,wp in ipairs(route) do
        wp.speed=math.min(wp.speed,speed)
    end
    if q.cargo then
        stop.type="LandReFuAr";stop.action="LandingReFuAr";stop.timeReFuAr=2
        route[#route+1]=flightPoint(origin)
    end
    log("supplier approach "..(compact and "compact" or "standard"))
    local f={id=q.id,kind=q.kind,cargo=q.cargo,aircraft=delivery,name=name,started=now,deadline=now+math.ceil(length/110)+2700,state="spawning"}
    f.resumePoint=start==candidate and candidate or nil
    f.slot=slot
    if q.cargo then f.origin=origin end
    debugFlights[name]=f
    if paid[q.id] then paid[q.id].flight=f end
    log(string.format("supplier %s x=%.0f z=%.0f altitude=%.0f route=%.1fkm",name,start.x,start.z,start.y,length/1000))
    flightReport(f,"spawning")
    log("BEFORE debug supplier addGroup "..name)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,{
        name=name,task="Transport",route={points=route},units={{name=name.."_1",type=q.kind,
        x=start.x,y=start.z,alt=start.y,speed=speed,heading=heading,psi=-heading,skill="High",
        payload={pylons={},fuel=math.min(18000,tonumber(info.desc and info.desc.fuelMassMax) or 18000),flare=0,chaff=0,gun=0}}}})
    log("AFTER debug supplier addGroup "..name.." returned="..tostring(ok and g~=nil))
    if not ok or not g then
        -- Keep uncertain flights blocking another dispatch until mission restart.
        flightReport(f,"uncertain_spawn");return false,"native spawn uncertain; restart before another supplier"
    end
    flightReport(f,"inbound")
    return true,delivery and "aircraft dispatched; awaiting verified handoff" or q.cargo and "supplier dispatched; cargo guaranteed" or "supplier dispatched; no stock credit"
end
local function transition(f,state)
    if state~=f.state then flightReport(f,state) end
end
local function trackFlight(b,now,safe,busy)
    -- Observe only after settling; never interrogate a freshly created controller.
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="uncertain_spawn" and f.state~="review" and (f.destroyed or now-f.started>=60) then
            local ok,err=pcall(function()
                if f.destroyed then
                    f.finished=true;flightReport(f,"lost");return
                end
                local g=Group.getByName(f.name)
                local u=g and g:isExist() and g:getUnit(1)
                if f.state=="retiring" then
                    if (f.aircraft and (not g or not g:isExist())) or (not f.aircraft and (not u or not u:isExist())) then
                        if busy or not safe then return end
                        f.finished=true
                        local credited
                        if f.aircraft then
                            if f.handoff and #fleet.records<250 then
                                local serial=Fleet.credit(fleet,"arrival-"..f.id,f.kind)
                                credited=serial~=nil
                                if serial and f.standId then
                                    local taken=false
                                    for _,r in ipairs(fleet.records) do
                                        if r~=serial and (r.homeStand==f.standId or r.lastStand==f.standId) then taken=true end
                                    end
                                    if not taken then serial.homeStand=f.standId end
                                end
                                if serial then log("aircraft handoff "..f.id.." "..serial.id) end
                            end
                        else credited=paid[f.id] or depot.deliver(b,f,now) end
                        flightReport(f,credited and "complete" or "review")
                        busy=true
                    elseif now-f.retireAt>10 then flightReport(f,"review") end
                    return
                end
                -- Missing handles during rollout are not evidence of destruction.
                if not u or not u:isExist() then
                    f.stopped=nil;f.zeroSince=nil
                    if not f.missing then log("arrival missing without Stasi retirement "..f.name.." last="..tostring(f.groundReason or f.state)) end
                    f.missing=f.missing or now
                    if (f.landed or f.origin) and now-f.missing>=60 then
                        log("transport missing 60s "..f.name)
                        f.finished=true;flightReport(f,"review");return
                    end
                    if now-f.missing>=60 then
                        transition(f,f.landed and "parking_unconfirmed" or f.touched and "touchdown_unconfirmed" or "tracking_unconfirmed")
                    else
                        transition(f,f.landed and "landed_rechecking" or f.touched and "touchdown_rechecking" or "rechecking")
                    end
                    if now>f.deadline then transition(f,"review") end
                    return
                end
                f.missing=nil
                if not f.unitId then f.unitId=u:getID();f.groupId=g:getID() end
                if u:getID()~=f.unitId or g:getID()~=f.groupId or u:getPlayerName() then flightReport(f,"review");return end
                if u:getLife()<=0 then
                    f.stopped=nil
                    f.zeroSince=f.zeroSince or now
                    if now-f.zeroSince>=6 then f.finished=true;flightReport(f,(f.landed or f.touched) and "review" or "lost")
                    else transition(f,"checking_condition") end
                    return
                end
                f.zeroSince=nil
                if now>f.deadline then flightReport(f,"review");return end
                local airborne=u:inAir()
                if airborne then
                    local pos,velocity=u:getPoint(),u:getVelocity()
                    f.resumePoint={x=pos.x,y=pos.y,z=pos.z,speed=math.sqrt(velocity.x^2+velocity.z^2)}
                    -- Signal flares are cosmetic simulator effects, not aircraft
                    -- countermeasures. Bound them to four per inbound cargo flight.
                    if not f.aircraft and not f.landed and visualArrivalFlares and (f.flareCount or 0)<4 and
                        distance(pos,b:getPoint())<12000^2 and now>=(f.nextFlare or 0) then
                        f.nextFlare=now+5;f.flareCount=(f.flareCount or 0)+1
                        if trigger.action.signalFlare and trigger.flareColor then
                            pcall(trigger.action.signalFlare,pos,trigger.flareColor.White,0)
                        end
                    end
                else f.resumePoint=nil end
                if f.origin and f.landed and airborne then
                    f.stopped=nil
                    transition(f,"outbound")
                    if safe and not busy and distance(f.resumePoint,f.origin)<10000^2 then
                        f.retireAt=now;flightReport(f,"retiring")
                        busy=true
                        log("supplier offshore retirement "..f.id)
                        g:destroy()
                    end
                    return
                end
                local stand,point,why
                if f.landed and not airborne then
                    stand,point,why=arrivalStand(b,u,f)
                    if why~=f.groundReason then
                        f.groundReason=why
                        log(string.format("arrival %s %s x=%.1f z=%.1f",f.name,why,point.x,point.z))
                    end
                end
                -- Stock-only handoff is permitted only after confirmed landing,
                -- a stationary observation outside the runway, and a verified
                -- clear local position. Never credit a vanished inbound unit.
                local reserveStop=f.aircraft and f.landed and not airborne and why=="off stand" and point and
                    distance(point,b:getPoint())<1500^2 and clear(point,spec(f.kind).rad,u:getName())
                if stand or reserveStop then
                    if not f.stopped or stand~=f.standId or distance(point,f.anchor)>2^2 then
                        f.stopped=now;f.standId=stand;f.anchor=point
                    end
                    if f.state~="parked" then flightReport(f,"parked") end
                    if now-f.stopped>=(f.origin and 600 or 20) and safe and not busy then
                        if f.aircraft then f.handoff=true end
                        f.retireAt=now;flightReport(f,"retiring")
                        log("BEFORE debug supplier retire "..f.name)
                        g:destroy()
                        log("AFTER debug supplier retire "..f.name)
                        busy=true
                    end
                else
                    f.stopped=nil
                    if airborne then
                        f.landed=nil;f.touched=nil;transition(f,"inbound")
                    elseif f.landed then transition(f,"taxiing")
                    elseif f.touched then transition(f,"touchdown")
                    else transition(f,"on_ground") end
                end
            end)
            if not ok then flightReport(f,"review");warn("debug supplier observation: "..tostring(err)) end
        end
    end
    if now-debugLastReport>=5 then
        log("debug ready session="..debugSession)
        debugLastReport=now
    end
    if #debugQueue==0 or not safe or busy then return busy end
    if debugQueue[1].action=="supplier" or debugQueue[1].action=="aircraft" then
        if not supplierSlot() then return busy end
        local ok,ready,why=pcall(prepareArrival,b,now,debugQueue[1])
        if not ok or ready==false then
            local rejected=table.remove(debugQueue,1)
            aircraftPending[rejected.id]=nil
            debugAck(rejected.id,"rejected",ok and why or "parking check failed")
            if not ok then warn("arrival preflight "..tostring(ready)) end
            return true
        end
        if not ready then return true end
    end
    local q=table.remove(debugQueue,1)
    local ok,success,why=pcall(function()
        if q.action=="supplier" or q.action=="aircraft" then return startSupplier(b,q,now) end
        if q.action=="remove" then
            local eligible={}
            for _,r in ipairs(fleet.records) do
                if r.kind==q.kind and r.state=="available" and
                    (not r.display or (not rampDisabled and r.display.phase=="visible")) then eligible[#eligible+1]=r end
            end
            table.sort(eligible,function(a,b)
                if (a.display==nil)~=(b.display==nil) then return a.display==nil end
                return a.id<b.id
            end)
            if #eligible<q.quantity then return false,"insufficient removable unoccupied stock" end
            for i=1,q.quantity do eligible[i].state="removed" end
            return true,"removed "..q.quantity.." available aircraft; ramp retirement follows"
        end
        if #fleet.records+q.quantity+aircraftCount()>250 then return false,"debug fleet limit" end
        if not spec(q.kind) then return false,"aircraft model unavailable" end
        for i=1,q.quantity do
            local r,reason=Fleet.credit(fleet,"debug-"..q.id.."-"..i,q.kind)
            assert(r,reason)
        end
        return true,(q.action=="receipt" and "simulated delivery receipt: " or "debug stock added: ")..q.quantity
    end)
    if q.action=="aircraft" and (not ok or not success) then
        aircraftPending[q.id]=nil
        if not ok or outcomes[q.id]=="review" then debugAck(q.id,"review",why or success)
        else debugAck(q.id,"rejected",why) end
    elseif not ok then debugAck(q.id,"review",success)
    else debugAck(q.id,success and "applied" or "rejected",why) end
    return true
end
local function debugPoll(b,now,safe,busy)
    local active=trackFlight(b,now,safe,busy)
    for _,order in pairs(paid) do
        if not order.done then
            local f=order.flight
            local reason=order.reason
            if f and f.landed then reason="landed"
            elseif f and f.missing and now-f.missing>=60 then reason="missing"
            elseif now>=order.due then reason="timeout" end
            if reason and ((safe and not busy) or now>=order.due) then
                for i=#debugQueue,1,-1 do
                    if debugQueue[i].id==order.id then
                        table.remove(debugQueue,i)
                        debugAck(order.id,"applied","cargo guaranteed without transport")
                    end
                end
                settle(b,order,now,reason,safe and not busy)
                return true
            end
        end
    end
    return active
end
world.addEventHandler({onEvent=function(_,e)
    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH
    local death=e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_DEAD
    if not e.initiator or not (touch or death or e.id==E.S_EVENT_LAND) then return end
    local ok,name=pcall(function() return e.initiator:getName() end)
    if not ok then return end
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="retiring" and name==f.name.."_1" then
            if f.unitId then
                local valid,id=pcall(function() return e.initiator:getID() end)
                if not valid or id~=f.unitId then return end
            end
            if death then
                log("arrival event "..e.id.." "..f.name.." last="..tostring(f.groundReason or f.state))
                if e.id==E.S_EVENT_DEAD and (f.landed or f.touched) and not f.destroyed then
                    f.finished=true;flightReport(f,"review")
                else f.destroyed=true end
                return
            end
            local known,place=pcall(function() return e.place:getName() end)
            if known and place=="Rayak" then
                if touch then f.touched=true else f.landed=true end
            elseif touch and not e.place then f.touched=true end
            return
        end
    end
end})

-- Data-only transport. Record position is the stable AS serial number.
local worldStamp="template"
local function captureWorld()
    local stands,flight,weather={}, {}, ""
    local used={}
    for i,r in ipairs(fleet.records) do
        local stand=r.display and r.display.phase=="visible" and r.display.stand.id or r.homeStand
        if r.state=="occupied" then stand=r.lastStand end
        if (r.state=="available" or r.state=="occupied") and stand and not used[stand] then
            used[stand]=true
            stands[#stands+1]=i..":"..stand
        end
    end
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state=="inbound" and f.resumePoint then
            local p=f.resumePoint
            flight[#flight+1]=string.format("%s:%.0f:%.0f:%.0f:%.0f",f.id,p.x,p.y,p.z,p.speed)
        end
    end
    local w=env.mission and env.mission.weather
    if w and w.wind and w.clouds and w.visibility and w.season then
        local a,b,c=w.wind.atGround or {},w.wind.at2000 or {},w.wind.at8000 or {}
        weather=table.concat({w.season.temperature or 29,w.qnh or 760,w.visibility.distance or 80000,w.groundTurbulence or 0,
            a.speed or 0,a.dir or 0,b.speed or 0,b.dir or 0,c.speed or 0,c.dir or 0,w.clouds.base or 2500,w.clouds.thickness or 200,w.clouds.density or 0},":")
    end
    return table.concat(stands,"|")..";"..table.concat(flight,"|")..";"..weather
end
local ready=false
local boot=debugSession
local nextSave,sequenceNo=60,0

local savedStates={a="available",o="occupied",h="held",l="lost",r="removed"}
local function checksum(s)
    local a,b=1,0
    for i=1,#s do a=(a+s:byte(i))%65521;b=(b+a)%65521 end
    return string.format("%08x",b*65536+a)
end
function StasiDebug.restore(packet)
    if ready then return "loaded" end
    local key,session,seconds,rows,flight,stands,position,inventory,manifest,carry,defeated,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);(%d+):([01]);(%x+)$")
    if not key or tonumber(carry)>=600 then return "invalid" end
    if key~=boot or #session~=32 or checksum(packet:sub(1,-10))~=hash then return "invalid" end
    local supplies=depot.parse(inventory)
    if not supplies then return "invalid" end
    local restored=Fleet.new()
    if rows~="new" then
        restored={records={},types={},receipts={},next=0}
        for row in rows:gmatch("[^|]+") do
            local code,kind=row:match("^([aohlr]):([%w _/%-%.]+)$")
            if not code or #kind>80 or restored.next>=250 then return "invalid" end
            local r=add(restored,kind)
            -- DCS player slots cannot survive a server restart.
            r.state=code=="o" and "available" or savedStates[code]
        end
        if restored.next<1 then return "invalid" end
    end
    if stands~="none" then
        for item in stands:gmatch("[^|]+") do
            local index,stand=item:match("^(%d+):(%d+)$")
            local r=restored.records[tonumber(index)]
            if not r or r.state~="available" then return "invalid" end
            r.homeStand=tonumber(stand)
        end
    end
    if flight~="none" and defeated~="1" then
        local queue,byId,cargoes={},{},{}
        for raw in manifest:gmatch("[^|]+") do cargoes[#cargoes+1]=raw end
        for row in flight:gmatch("[^|]+") do
            local id,kind=row:match("^(%x+):([%w _/%-%.]+)$")
            if not id or #id~=32 or byId[id] or #queue>=3 or #kind>80 then return "invalid" end
            local raw=cargoes[#queue+1] or ""
            local q={id=id,kind=kind,quantity=1}
            if raw=="aircraft" then
                q.action="aircraft"
            else
                if kind~="C-130" and kind~="IL-76MD" then return "invalid" end
                q.action="supplier";q.cargo=depot.parse(raw,kind)
                if not q.cargo then return "invalid" end
            end
            queue[#queue+1]=q;byId[id]=q
        end
        if #queue==0 or #queue~=#cargoes then return "invalid" end
        if position~="none" then
            for item in position:gmatch("[^|]+") do
                local token,x,y,z,speed=item:match("^(%x+):(%-?%d+):(%d+):(%-?%d+):(%d+)$")
                local q=byId[token]
                if not q or q.resumePoint then return "invalid" end
                q.resumePoint={x=tonumber(x),y=tonumber(y),z=tonumber(z),speed=tonumber(speed)}
            end
        end
        local incoming=0
        for _,q in ipairs(queue) do if q.action=="aircraft" then incoming=incoming+1 end end
        if #restored.records+incoming>250 then return "invalid" end
        for i,q in ipairs(queue) do
            debugQueue[i]=q;debugSeen[q.id]=true
            if q.action=="aircraft" then aircraftPending[q.id]=true else promise(q,timer.getTime()) end
            outcomes[q.id]="restart"
        end
    end
    depot.desired=supplies
    fleet=restored
    debugSession=session
    campaignOffset=tonumber(seconds)
    started=timer.getTime()
    nextIncome=600-tonumber(carry)
    terminal=defeated=="1"
    if terminal then
        terminalTime=campaignOffset
        log("campaign defeated: bankruptcy (restored)")
        if trigger and trigger.action and trigger.action.outText then
            pcall(trigger.action.outText,"Campaign defeated: bankruptcy. Start a new campaign or load an earlier save in Commander.",30)
        end
    end
    nextRamp=started+5
    ready=true
    log("restored "..session.." seconds="..seconds)
    return "loaded"
end
function StasiDebug.defeat(session,seconds)
    if not ready or session~=debugSession or type(seconds)~="number" or seconds~=math.floor(seconds) or seconds<campaignOffset or seconds>campaignOffset+math.floor(timer.getTime()-started) then return "invalid" end
    if not terminal then
        terminal=true;terminalTime=seconds
        log("campaign defeated: bankruptcy")
        if trigger and trigger.action and trigger.action.outText then
            pcall(trigger.action.outText,"Campaign defeated: bankruptcy. End this mission or load an earlier save in Commander.",30)
        end
    end
    return "defeated"
end
local requestId,lastRequest
function StasiDebug.saveNow(session,id)
    if ready and not terminal and session==debugSession and #id==32 and id:match("^%x+$") and id~=lastRequest then
        requestId=id;lastRequest=id;checkpointRequested=true
    end
    return "requested"
end
local function checkpoint(now)
    local elapsed=math.floor(now-started)
    if terminal or (elapsed<nextSave and elapsed<nextIncome and not checkpointRequested) then return end
    local rows,results={},{}
    for i,r in ipairs(fleet.records) do
        assert(r.id==string.format("AS-%03d",i),"serial mismatch")
        local code=r.state:sub(1,1)
        if r.state=="held" and r.fault then code="a" end
        rows[i]=code..":"..r.kind
    end
    for id,state in pairs(outcomes) do results[#results+1]=id..":"..state end
    local data=table.concat(rows,"|")..";"..table.concat(results,"|")..";"..captureWorld()..";"..table.concat(depot.stock or depot.desired,":")
    sequenceNo=sequenceNo+1
    local prefix="save "..debugSession.." "..sequenceNo.." "
    local n=math.ceil(#data/700)
    for i=1,n do log(prefix..i.." "..data:sub((i-1)*700+1,i*700).."!") end
    log(prefix.."end "..n.." "..(campaignOffset+elapsed).." "..checksum(data)..(requestId and " "..requestId or ""))
    requestId=nil
    if elapsed>=nextSave then nextSave=(math.floor(elapsed/60)+1)*60 end
    if elapsed>=nextIncome then nextIncome=nextIncome+600*(math.floor((elapsed-nextIncome)/600)+1) end
    checkpointRequested=false
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Save campaign",nil,function()
    if ready and not terminal then checkpointRequested=true end
end)

local function tick(_,now)
    if not ready then
        log("resume "..boot.." "..worldStamp)
        return now+2
    end
    if terminal then
        if now-lastReport>=15 then
            log("debug ready session="..debugSession)
            status("heartbeat");lastReport=now
        end
        return now+2
    end
    local ok,err=pcall(function()
        local b=assert(base(),"Rayak unavailable")
        depot.sync(b,now,false)
        local players=roster(b)
        local safe=reconcile(b,players)
        local busy=updateDisplays(now,players)
        busy=debugPoll(b,now,safe and now>=pauseSyncUntil,busy)
        if safe and now>=pauseSyncUntil then
            local stock=Fleet.counts(fleet);publish(b,stock)
            if not busy and not rampDisabled and now>=nextRamp and not arrivalActive() then
                nextRamp=now+15
                local list,keep,reserved=reserve(b)
                local tried,waiting,reasons={},{},{}
                for _,r in ipairs(fleet.records) do
                    if r.state=="available" and not r.display and not r.noDisplay and (r.homeStand or not tried[r.kind]) then
                        tried[r.kind]=true
                        local info=spec(r.kind)
                        if info then waiting[#waiting+1]={r=r,rad=info.rad}
                        else r.noDisplay=true;warn("no model descriptor "..r.kind) end
                    end
                end
                -- Legacy refreshRamp allocated the largest airframes first.
                table.sort(waiting,function(a,b)
                    if (a.r.homeStand~=nil)~=(b.r.homeStand~=nil) then return a.r.homeStand~=nil end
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
        if checkpointRequested or math.floor(now-started)>=math.min(nextSave,nextIncome) then depot.sync(b,now,true) end
        checkpoint(now)
        if now-lastReport>=15 then status("heartbeat");lastReport=now end
    end)
    if not ok then rampDisabled=true;warn("poll error: "..tostring(err)) end
    return now+2
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle supplier approach",nil,function()
    compactEnabled=not compactEnabled
    trigger.action.outTextForCoalition(BLUE,"Next supplier approach: "..(compactEnabled and "Compact" or "Standard"),10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Toggle visual arrival flares",nil,function()
    visualArrivalFlares=not visualArrivalFlares
    trigger.action.outTextForCoalition(BLUE,"Visual signal flares: "..tostring(visualArrivalFlares),10)
end)
missionCommands.addCommandForCoalition(BLUE,"Stasi | Shared fleet",nil,function()
    local ok,line=pcall(status,"status")
    if ok then trigger.action.outText(line,15) end
end)
timer.scheduleFunction(tick,{},started+2)
log("resume "..boot.." "..worldStamp)
