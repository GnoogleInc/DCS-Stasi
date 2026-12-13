-- Host debug controls, called via typed hook messages. Native operations run on mission tick.
local debugSession=""
for i=1,8 do debugSession=debugSession..string.format("%04x",math.random(0,65535)) end
local debugQueue={}
local debugSeen={}
local debugTotal=0
local debugFlights={}
local debugFlightSerial=0
local debugLastReport=-100
local function debugAck(id,state,detail)
    detail=tostring(detail or ""):gsub("[\r\n|]"," "):sub(1,180)
    log("debug ack session="..debugSession.." id="..id.." result="..state.." detail="..detail)
end
StasiDebug={}
function StasiDebug.submit(session,id,action,kind,quantity)
    if session~=debugSession or type(id)~="string" or #id~=32 or not id:match("^[a-f0-9]+$") then return "wrong session" end
    if debugSeen[id] then return "duplicate" end
    if type(kind)~="string" or #kind<1 or #kind>80 or not kind:match("^[%w _/%-%.]+$") or
        type(quantity)~="number" or quantity~=math.floor(quantity) or quantity<1 or quantity>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier") then return "invalid" end
    if debugTotal>=500 or #debugQueue>=8 then debugAck(id,"rejected","debug command limit");return "limit" end
    debugSeen[id]=true;debugTotal=debugTotal+1
    debugQueue[#debugQueue+1]={id=id,action=action,kind=kind,quantity=quantity}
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
    log("debug flight session="..debugSession.." id="..f.id.." type="..f.kind.." state="..state)
end
local function startSupplier(b,q,now)
    if q.quantity~=1 or not supplierTypes[q.kind] then return false,"invalid supplier type" end
    if not spec(q.kind) then return false,"aircraft model unavailable" end
    for _,f in pairs(debugFlights) do if not f.finished then return false,"one debug supplier at a time" end end
    debugFlightSerial=debugFlightSerial+1
    local bp=b:getPoint()
    -- Legacy supplier diagnostic route, adapted to the current simulator airbase.
    local start={x=bp.x-22000,y=bp.y+2500,z=bp.z-5000}
    start.y=math.max(start.y,land.getHeight({x=start.x,y=start.z})+1800)
    local name="STASI-DEBUG-SUPPLY-"..debugFlightSerial
    local first=flightPoint(start)
    for n,cmd in ipairs({"SetImmortal","SetInvisible"}) do
        first.task.params.tasks[n]={enabled=true,auto=false,id="WrappedAction",number=n,params={action={id=cmd,params={value=true}}}}
    end
    local stop=flightPoint(bp);stop.type="Land";stop.action="Landing";stop.airdromeId=b:getID();stop.speed=85
    local f={id=q.id,kind=q.kind,name=name,started=now,deadline=now+1800,state="spawning"}
    debugFlights[name]=f
    flightReport(f,"spawning")
    log("BEFORE debug supplier addGroup "..name)
    local ok,g=pcall(coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,{
        name=name,task="Transport",route={points={first,stop}},units={{name=name.."_1",type=q.kind,
        x=start.x,y=start.z,alt=start.y,speed=155,heading=0,skill="High",
        payload={pylons={},fuel=18000,flare=0,chaff=0,gun=0}}}})
    log("AFTER debug supplier addGroup "..name.." returned="..tostring(ok and g~=nil))
    if not ok or not g then
        -- Keep uncertain flights blocking another dispatch until mission restart.
        flightReport(f,"uncertain_spawn");return false,"native spawn uncertain; restart before another supplier"
    end
    flightReport(f,"inbound")
    return true,"supplier dispatched; no stock credit"
end
local function debugPoll(b,now,safe,busy)
    -- Observe only after settling; never interrogate a freshly created controller.
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state~="uncertain_spawn" and f.state~="review" and now-f.started>=60 then
            local ok,err=pcall(function()
                local g=Group.getByName(f.name)
                local u=g and g:isExist() and g:getUnit(1)
                if f.state=="retiring" then
                    if not u or not u:isExist() then f.finished=true;flightReport(f,"complete")
                    elseif now-f.retireAt>10 then flightReport(f,"review") end
                    return
                end
                if not u or not u:isExist() or u:getLife()<=0 then f.finished=true;flightReport(f,"lost");return end
                if not f.unitId then f.unitId=u:getID();f.groupId=g:getID() end
                if u:getID()~=f.unitId or g:getID()~=f.groupId or u:getPlayerName() then flightReport(f,"review");return end
                if now>f.deadline then flightReport(f,"review");return end
                local airborne=u:inAir()
                local parked=false
                if f.landed and not airborne then
                    local v,p=u:getVelocity(),u:getPoint()
                    if v.x^2+v.z^2<0.25 then
                        for _,s in pairs(b:getParking(false) or {}) do
                            if s.Term_Type~=16 and s.vTerminalPos and distance(p,s.vTerminalPos)<65^2 then parked=true;break end
                        end
                    end
                end
                if parked then
                    f.stopped=f.stopped or now
                    if f.state~="parked" then flightReport(f,"parked") end
                    if now-f.stopped>=20 and safe and not busy then
                        f.retireAt=now;flightReport(f,"retiring")
                        log("BEFORE debug supplier retire "..f.name)
                        g:destroy()
                        log("AFTER debug supplier retire "..f.name)
                        busy=true
                    end
                else
                    f.stopped=nil
                    if f.landed and f.state~="taxiing" then flightReport(f,"taxiing") end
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
    local q=table.remove(debugQueue,1)
    local ok,success,why=pcall(function()
        if q.action=="supplier" then return startSupplier(b,q,now) end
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
        if #fleet.records+q.quantity>250 then return false,"debug fleet limit" end
        if not spec(q.kind) then return false,"aircraft model unavailable" end
        for i=1,q.quantity do
            local r,reason=Fleet.credit(fleet,"debug-"..q.id.."-"..i,q.kind)
            assert(r,reason)
        end
        return true,(q.action=="receipt" and "simulated delivery receipt: " or "debug stock added: ")..q.quantity
    end)
    if not ok then debugAck(q.id,"review",success)
    else debugAck(q.id,success and "applied" or "rejected",why) end
    return true
end
world.addEventHandler({onEvent=function(_,e)
    if e.id~=world.event.S_EVENT_LAND or not e.initiator or not e.place then return end
    local ok,name,place=pcall(function()return e.initiator:getName(),e.place:getName() end)
    if ok and place=="Rayak" then
        for _,f in pairs(debugFlights) do if name==f.name.."_1" then f.landed=true end end
    end
end})
