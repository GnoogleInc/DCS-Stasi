-- A single sealed shipment per supplier. Only the order is serialised.
do
local A=Anti
local certified={}
local function flightTrace(msg)
    local line='[AS31I] '..tostring(msg)
    env.info(line)
    pcall(function()
        local f=io.open(lfs.writedir()..'AntistasiCommander031i/FlightTests.log','ab')
        if f then f:write(string.format('%.1f ',timer.getTime())..line..'\n'); f:close() end
    end)
end
local function model(o) return o.transport or (o.mass>10000 and 'IL-76MD' or 'C-130') end
local function key(typ,base) return typ..'|'..base end
local alive=AS_SHARED.exists
local function dist(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
local function save() A.requestSave() end
local function message(t) trigger.action.outTextForCoalition(coalition.side.BLUE,t,10) end
local function terminal(o,reason,exited)
    local f=A.flights[o.id]
    A.flights[o.id]=nil
    if o.action=='export' then
        A.finishExport(o,exited)
    else
        o.reason=reason
        o.status=o.deliveryReview and 'review' or (o.credited and 'delivered' or 'lost')
        if o.deliveryReview then o.reason='Inventory receipt uncertain; manual review required. '..reason end
    end
    o.position=nil
    if f then
        local g=Group.getByName(f.name)
        if alive(g) then AS_TRACE.method("crossfire:25021 destroy",g,"destroy") end
    end
    save()
end
local function point(p)
    return {x=p.x,y=p.z,alt=p.y,alt_type='BARO',speed=155,type='Turning Point',action='Turning Point',task={id='ComboTask',params={tasks={}}}}
end
-- Request protection in the spawn route itself, not through a newly created controller.
local protectionCommands={'SetImmortal','SetInvisible'}
local function protectionTasks()
    local tasks={}
    for n,id in ipairs(protectionCommands) do
        tasks[n]={enabled=true,auto=false,id='WrappedAction',number=n,
            params={action={id=id,params={value=true}}}}
    end
    return tasks
end
local function protect(g,name)
    local passed=true
    for _,id in ipairs(protectionCommands) do
        flightTrace('BEFORE delayed '..id..' '..name)
        local ok,err=pcall(function()
            local ctrl=assert(AS_TRACE.method("crossfire:25043 getController",g,"getController"),'Controller unavailable')
            AS_TRACE.method("crossfire:25044 setCommand",ctrl,"setCommand",{id=id,params={value=true}})
        end)
        flightTrace('AFTER delayed '..id..' '..name..' ok='..tostring(ok)..(ok and '' or ' error='..tostring(err)))
        if not ok then passed=false end
    end
    return passed
end
local function spawn(o,lane,diagnostic)
    local b=Airbase.getByName(o.destination)
    local source=diagnostic and diagnostic.source or scenario.resupply.blue_point
    if not b or not source then return false end
    local bp=b:getPoint()
    local start=o.position or {x=source.x,y=source.y+lane*500,z=source.z}
    local name='ANTI_SUPPLY_'..o.id
    local typ=model(o)
    local points={point(start)}
    points[1].task.params.tasks=protectionTasks()
    local outbound=o.credited or o.deliveryReview or (o.loaded and o.position)
    if not outbound and (not diagnostic or diagnostic.mode=='land' or diagnostic.mode=='roundtrip') then
        local stop=point(bp)
        stop.type='LandReFuAr'
        stop.action='LandingReFuAr'
        stop.timeReFuAr=2 -- DCS waypoint dwell in minutes
        stop.airdromeId=b:getID()
        stop.speed=85
        if diagnostic and diagnostic.mode=='land' then stop.type='Land'; stop.action='Landing'; stop.timeReFuAr=nil end
        points[#points+1]=stop
    end
    if not diagnostic or diagnostic.mode=='roundtrip' then points[#points+1]=point(source)
    elseif diagnostic.mode~='land' then points[#points+1]=point({x=start.x+10000,y=start.y,z=start.z}) end
    flightTrace('BEFORE addGroup '..name..' '..typ..' destination='..o.destination..' route points='..#points..' spawn protection=SetImmortal+SetInvisible')
    local g=AS_TRACE.call("crossfire:25075 coalition.addGroup",coalition.addGroup,country.id.CJTF_BLUE,Group.Category.AIRPLANE,{
        name=name,task='Transport',route={points=points},units={{name=name..'_1',type=typ,
        x=start.x,y=start.z,alt=start.y,speed=155,heading=o.heading or 0,skill='High',
        payload={pylons={},fuel=18000,flare=0,chaff=0,gun=0}}}})
    flightTrace('AFTER addGroup '..name..' returned='..tostring(g~=nil))
    if diagnostic then return g~=nil end
    if not g then return false end
    local now=timer.getTime()
    -- Never access a newly spawned controller in the spawn callback.
    A.flights[o.id]={name=name,last=now,guard=now+60,settle=now+60}
    o.transport=typ
    o.status=outbound and 'departing' or 'in_transit'
    o.reason=outbound and 'Outbound' or 'Inbound to '..o.destination
    o.remaining=o.remaining or 7200
    return true
end
function A.restoreImports()
    for _,o in pairs(A.state.orders) do
        if o.status=='in_transit' or o.status=='unloading' or o.status=='loading' or o.status=='departing' then
            local name='ANTI_SUPPLY_'..o.id
            if alive(Group.getByName(name)) then
                local now=timer.getTime()
                A.flights[o.id]={name=name,last=now,guard=now+60,settle=now+60,restored=true}
            elseif o.deliveryReview then
                o.status='review';o.reason='Uncertain receipt before restart; manual review required'
            elseif o.credited and not o.position then
                o.status='delivered'
                o.reason='Unloaded before restart. Ground supplier retired.'
            else
                o.status='resuming'
                o.reason='Waiting to resume supplier flight'
            end
        end
    end
end
function A.importEvent(e)
    local E=world.event
    if not e.initiator or not next(A.flights) then return end
    if e.id~=E.S_EVENT_LAND and e.id~=E.S_EVENT_CRASH and e.id~=E.S_EVENT_DEAD and e.id~=E.S_EVENT_UNIT_LOST then return end
    if not e.initiator.getName then return end
    local name=e.initiator:getName()
    for id,f in pairs(A.flights) do
        if name==f.name..'_1' then
            local o=A.state.orders[id]
            if e.id==E.S_EVENT_LAND then
                f.landed=e.place and e.place:getName()==o.destination
                f.landedAt=f.landed and timer.getTime() or nil
                f.stopped=nil
            else terminal(o,o.credited and 'Supplier lost after unloading' or 'Lost before unloading') end
            return
        end
    end
end
local PARK_TIMEOUT=600
local DEPART_TIMEOUT=600
local STOP_SECONDS=20
local function atStand(b,u,p,airborne,landed)
    if not landed or airborne then return false end
    local v=u:getVelocity()
    if v.x^2+v.z^2>=0.25 then return false end
    for _,stand in pairs(AS_TRACE.method("crossfire:25133 getParking",b,"getParking",false) or {}) do
        if stand.Term_Type~=16 and stand.vTerminalPos and dist(stand.vTerminalPos,p)<65^2 then return true end
    end
    return false
end
local function observe(o,f,now)
    if now<(f.settle or 0) then return end
    flightTrace('BEFORE observe group '..f.name)
    local g=Group.getByName(f.name)
    local u=alive(g) and g:getUnit(1)
    flightTrace('AFTER observe group '..f.name)
    -- Re-submit after the existing 60-second settling interval, never during addGroup.
    -- The initial route already carries both protection commands.
    if alive(u) and not f.protectionApplied and (f.protectionAttempts or 0)<3 and now>=(f.guard or 0) then
        f.protectionAttempts=(f.protectionAttempts or 0)+1
        f.guard=now+10
        f.protectionApplied=protect(g,f.name)
    end
    o.remaining=(o.remaining or 7200)-math.max(0,now-f.last)
    f.last=now
    if not alive(u) or u:getLife()<=0 then return terminal(o,o.credited and 'Supplier gone after unload' or 'Transport lost') end
    if o.remaining<=0 then return terminal(o,o.credited and 'Departure timed out' or 'Delivery timed out') end
    local b=Airbase.getByName(o.destination)
    if not b then return terminal(o,'Destination unavailable') end
    flightTrace('BEFORE observe aircraft state '..f.name)
    local p=u:getPoint()
    local bp=b:getPoint()
    local airborne=u:inAir()
    flightTrace('AFTER observe aircraft state '..f.name..' airborne='..tostring(airborne))
    if airborne and (not o.loaded or o.status=='departing') and p.y>bp.y+500 and dist(p,bp)>12000^2 then
        o.position={x=p.x,y=p.y,z=p.z}
        local v=u:getVelocity()
        if math.atan2 then o.heading=math.atan2(v.z,v.x) end
    end
    if o.credited or o.deliveryReview or (o.loaded and o.status=='departing') then
        if not airborne then
            f.departWait=f.departWait or now
            if now-f.departWait>=DEPART_TIMEOUT then return terminal(o,o.credited and 'Delivered; departure blocked, supplier retired' or 'Export departure blocked',false) end
        else
            f.departWait=nil
        end
        if airborne then
            o.reason=o.deliveryReview and 'Outbound; receipt requires manual review' or (o.loaded and 'Outbound with reserved cargo' or 'Outbound after unloading')
            if dist(p,bp)>12000^2 and dist(p,scenario.resupply.blue_point)<10000^2 then return terminal(o,'Supplier departed',true) end
        end
        return
    end
    if b:getCoalition()~=coalition.side.BLUE or blue_airbase.airbase_name~=o.destination then return terminal(o,'Delivery base lost') end
    if airborne then f.landed=false; f.landedAt=nil; f.restored=nil end
    if f.restored and not airborne and atStand(b,u,p,false,true) then
        f.landed=true;f.landedAt=f.landedAt or now;f.restored=nil
        flightTrace('Restored parked supplier at destination '..f.name)
    end
    if f.landed and not airborne then
        f.landedAt=f.landedAt or now
        if now-f.landedAt>=PARK_TIMEOUT then return terminal(o,'Parking timeout; no cargo transferred',false) end
    end
    local parked=atStand(b,u,p,airborne,f.landed)
    if not parked then
        f.stopped=nil
        o.status='in_transit'
        o.reason=f.landed and 'Taxiing to stand' or 'Inbound to '..o.destination
        return
    end
    f.stopped=f.stopped or now
    local sale=o.action=='export'
    o.status=sale and 'loading' or 'unloading'
    o.reason=(sale and 'Loading at ' or 'Unloading at ')..o.destination
    if now-f.stopped<STOP_SECONDS then return end
    if sale then
        o.loaded=true
    else
        local received,why=A.applyDelivery(o)
        if why=='review' then o.deliveryReview=true
        elseif not received then return terminal(o,'Warehouse unavailable')
        else o.credited=true end
    end
    o.position=nil
    o.heading=nil
    o.status='departing'
    f.departWait=now
    o.reason=o.deliveryReview and 'Receipt uncertain. Awaiting departure; manual review required' or (sale and 'Loaded. Payment pending exit' or 'Credited. Waiting for departure')
    o.remaining=math.min(o.remaining,3600)
    save()
    message((o.deliveryReview and 'Shipment needs manual review | ' or (sale and 'Export loaded | ' or 'Shipment received | '))..o.sku..' x'..o.quantity)
end
function A.monitorImports(now)
    for id,f in pairs(A.flights) do
        local ok,err=pcall(observe,A.state.orders[id],f,now)
        if not ok then env.error('Supplier '..id..' | '..tostring(err)) end
    end
    if next(A.flights) and now-(A.lastCheckpoint or 0)>=60 then
        save()
        A.lastCheckpoint=now
    end
end
function A.dispatchImports(resume)
    if A.flightTestActive then return end
    if next(A.flights) then return end -- one supplier slot; no queue scan while occupied
    local count=0
    local queue={}
    for id,o in pairs(A.state.orders) do
        if o.status==(resume and 'resuming' or 'queued') then queue[#queue+1]=id end
    end
    table.sort(queue,function(x,y)
        local a,b=A.state.orders[x].sequence or 0,A.state.orders[y].sequence or 0
        if a==b then return x<y end
        return a<b
    end)
    for _,id in ipairs(queue) do
        if count>=1 then break end
        if not resume and (A.state.moving or blue_airbase.side~=coalition.side.BLUE) then break end
        local o=A.state.orders[id]
        o.destination=o.destination or blue_airbase.airbase_name
        if not o.credited and not (o.loaded and o.position) and (o.destination~=blue_airbase.airbase_name or blue_airbase.side~=coalition.side.BLUE) then
            terminal(o,'Destination lost during restart')
        else
            flightTrace('Dispatch order '..o.id)
            local ok,result=pcall(spawn,o,count)
            if ok and result then count=count+1
            elseif o.action=='export' then A.finishExport(o,false)
            elseif o.deliveryReview then
                o.status='review';o.reason='Uncertain receipt; manual review required'
            elseif o.credited then
                o.status='delivered'
                o.reason='Outbound restoration failed after unload'
            else
                o.status='failed'
                o.reason='Dispatch failed. Refunded.'
                A.post(o.cost,'Refund',o.id)
            end
            save()
        end
    end
end
-- Concurrent diagnostics. Preflight and a quiet baseline precede eight independent jobs.
local tests,retired,seq={},{},0
local trace=flightTrace
local suite={running=false,phase='manual only',index=0,results={},pass=0,fail=0}
local plan={}
for _,mode in ipairs({'spawn','controller','land','roundtrip'}) do
    for _,typ in ipairs({'C-130','IL-76MD'}) do plan[#plan+1]={mode=mode,typ=typ} end
end
A.flightTestActive=false
local diagnosticHandler,diagnosticScheduled
local function say(msg)
    trace(msg); trigger.action.outTextForCoalition(coalition.side.BLUE,msg,15)
end
local function suiteLog(msg)
    local line='AUTO SUITE '..msg
    trace(line)
    pcall(function()
        local f=io.open(lfs.writedir():gsub('[\\/]+$','')..'/AntistasiCommander031i/TestSuite.log','ab')
        if f then f:write(string.format('%.1f ',timer.getTime())..line..'\n'); f:close() end
    end)
end
local function label(row) return row.typ..' '..row.mode end
local function record(name,result)
    suite.results[#suite.results+1]={name=name,result=result}
    if result:sub(1,4)=='PASS' then suite.pass=suite.pass+1 else suite.fail=suite.fail+1 end
    suiteLog('RESULT '..name..' | '..result)
end
local function finish(t,result)
    if not tests[t.name] then return end
    tests[t.name]=nil
    local ok,err=pcall(function()
        local g=Group.getByName(t.name)
        if alive(g) then trace('BEFORE cleanup '..t.name); AS_TRACE.method("crossfire:25293 destroy",g,"destroy"); trace('AFTER cleanup '..t.name) end
    end)
    if not ok then result='FAIL cleanup: '..tostring(err) end
    retired[t.name]={deadline=timer.getTime()+90,checkAt=timer.getTime()+20,test=t,result=result}
    if not ok then suite.blocked=true; suite.cancel=true end
    say(label(t)..' '..result..' (cleanup pending)')
end
local function preflight()
    assert(A.ready and not A.startFailed and A.state and A.state.orders,'Campaign not ready')
    local b=blue_airbase and Airbase.getByName(blue_airbase.airbase_name)
    assert(b and b:getCoalition()==coalition.side.BLUE,'No owned headquarters airfield')
    assert(A.directBridgeActive and A.directSession,'Waiting for live Commander heartbeat')
    local s=AS_SHARED.read(lfs.writedir():gsub('[\\/]+$','')..'/AntistasiCommander031i/session.txt',64)
    assert(s and s==A.directSession and #s==32,'Session invalid')
    return b:getName()
end
local function startTest(mode,typ,automatic)
    assert(A.ready and not next(A.flights),'Campaign not ready or supplier active')
    local b=blue_airbase and Airbase.getByName(blue_airbase.airbase_name)
    assert(b and b:getCoalition()==coalition.side.BLUE,'No owned headquarters airfield')
    assert(Unit.getDescByName(typ),'Aircraft model unavailable '..typ)
    local bp=b:getPoint(); seq=seq+1
    local id='DIAG_'..math.floor(timer.getTime())..'_'..seq
    local name='ANTI_SUPPLY_'..id
    -- Separate spawn lanes and stagger launch calls across simulation frames.
    local lane=(seq-1)%8
    local src={x=bp.x-22000-lane*2500,y=bp.y+2500+lane*300,z=bp.z+(lane-3.5)*3000}
    src.y=math.max(src.y,land.getHeight({x=src.x,y=src.z})+1800)
    local exit={x=src.x,y=src.y,z=src.z}
    local o={id=id,destination=b:getName(),transport=typ,mass=100,position=src,remaining=3600}
    local t={name=name,mode=mode,typ=typ,start=timer.getTime(),deadline=timer.getTime()+1800,base=b:getName(),exit=exit,auto=automatic}
    tests[name]=t; A.flightTestActive=true
    suiteLog('START '..label(t)..' group='..name..' at '..t.base)
    local ok,result=pcall(spawn,o,0,{mode=mode,source=exit,trace=trace})
    if not ok or not result then finish(t,'FAIL spawn: '..tostring(result)) end
end
local function safeStart(mode,typ,automatic)
    local ok,err=pcall(startTest,mode,typ,automatic)
    if not ok then
        if automatic then record(typ..' '..mode,'FAIL '..tostring(err)) else say('FAIL '..tostring(err)) end
    end
end
local function observeTest(t,now)
    if now-t.start<60 then return end
    if now>t.deadline then return finish(t,'FAIL overall timeout (airfield congestion possible)') end
    trace('BEFORE diagnostic observation '..t.name)
    local g=Group.getByName(t.name); local u=alive(g) and g:getUnit(1)
    trace('AFTER diagnostic observation '..t.name)
    if not alive(u) then return finish(t,'FAIL group missing') end
    if not t.observed then
        t.observed=true
        if t.mode=='spawn' then return finish(t,u:inAir() and 'PASS airborne spawn' or 'FAIL not airborne') end
        local passed=protect(g,t.name)
        if t.mode=='controller' then return finish(t,passed and 'PASS controller commands submitted' or 'FAIL controller command raised Lua error') end
        if not passed then return finish(t,'FAIL delayed protection command raised Lua error') end
    end
    local airborne=u:inAir()
    if airborne then
        t.stopped=nil
        if t.landed and not t.departed then
            if not t.stopConfirmed then return finish(t,'FAIL departure without confirmed parking and stop') end
            t.departed=true; suiteLog('PASS departure '..t.name)
        end
        if t.departed and dist(u:getPoint(),t.exit)<6000^2 then return finish(t,'PASS supplier round trip') end
    elseif t.landed then
        local b=Airbase.getByName(t.base)
        if not b then return finish(t,'FAIL base missing') end
        if t.stopConfirmed then
            if now-t.stopAt>=DEPART_TIMEOUT then return finish(t,'FAIL departure timeout') end
        elseif now-(t.landedAt or now)>=PARK_TIMEOUT then return finish(t,'FAIL parking timeout') end
        if atStand(b,u,u:getPoint(),false,true) then
            t.stopped=t.stopped or now
            if now-t.stopped>=STOP_SECONDS and not t.stopConfirmed then
                t.stopConfirmed=true; t.stopAt=now; suiteLog('PASS parked for 20 seconds '..t.name)
                if t.mode=='land' then return finish(t,'PASS landing and parking') end
            end
        else t.stopped=nil end
    end
end
local function count(t) local n=0; for _ in pairs(t) do n=n+1 end; return n end
local function sweep(now)
    for name,r in pairs(retired) do
        if now>=r.checkAt then
            local ok,exists=pcall(function()return alive(Group.getByName(name))end)
            if ok and not exists then
                retired[name]=nil
                if r.test.mode=='roundtrip' and r.result=='PASS supplier round trip' and r.test.stopConfirmed then
                    certified[key(r.test.typ,r.test.base)]=true; say('Supplier certified: '..r.test.typ..' at '..r.test.base)
                end
                if r.test.auto then record(label(r.test),r.result) end
            elseif now>=r.deadline then
                retired[name]=nil; suite.blocked=true; suite.cancel=true
                if r.test.auto then record(label(r.test),'FAIL cleanup not confirmed') end
            end
        end
    end
end
local function endSuite(reason)
    suite.running=false; suite.phase='finished'
    A.flightTestActive=not not suite.blocked or next(tests)~=nil or next(retired)~=nil
    suiteLog('SUMMARY '..reason..' | pass='..suite.pass..' fail='..suite.fail..' recorded='..#suite.results..'/10')
    say('Auto diagnostics '..reason..': '..suite.pass..' passed, '..suite.fail..' failed. See TestSuite.log.')
end
local function advance(now)
    if not suite.running then return end
    if suite.cancel then
        for _,t in pairs(tests) do finish(t,'CANCELLED') end
        if not next(retired) then endSuite(suite.blocked and 'ABORTED (cleanup failure)' or 'CANCELLED') end
        return
    end
    if suite.phase=='waiting' then
        if not A.ready then return end
        suite.readyAt=suite.readyAt or now
        if next(A.flights) then
            if now-suite.readyAt>1800 then record('Preflight','FAIL existing flights did not clear'); endSuite('ABORTED') end
            return
        end
        local ok,base=pcall(preflight)
        if not ok then
            if now-suite.readyAt>=120 then record('Preflight','FAIL '..tostring(base)); endSuite('ABORTED') end
            return
        end
        suite.base=base; suiteLog('BEGIN HQ='..base..' session='..A.directSession..' | 10 checks')
        record('Preflight','PASS campaign, HQ and live bridge')
        suite.phase='baseline'; suite.nextAt=now+300
        suiteLog('START baseline (300 simulation seconds without supplier flights)')
        return
    end
    if not blue_airbase or blue_airbase.airbase_name~=suite.base then suite.cancel=true; return end
    if suite.phase=='baseline' and now>=suite.nextAt then
        local ok,err=pcall(preflight)
        record('Baseline',ok and 'PASS five-minute stability and live bridge' or 'FAIL '..tostring(err))
        if not ok then endSuite('ABORTED'); return end
        suite.phase='parallel'; suite.nextAt=now
    end
    if suite.phase=='parallel' and now>=suite.nextAt and suite.index<#plan then
        suite.index=suite.index+1
        local row=plan[suite.index]
        safeStart(row.mode,row.typ,true)
        suite.nextAt=now+4
    end
    if suite.phase=='parallel' and suite.index==#plan and not next(tests) and not next(retired) then
        endSuite(suite.fail==0 and 'COMPLETE' or 'COMPLETE WITH FAILURES')
    end
end
local function step(_,now)
    if MISSION_ENDED then diagnosticScheduled=false; return end
    local ok,err=pcall(function()
        AS_TRACE.call("test cleanup",sweep,now); AS_TRACE.call("test scheduler",advance,now)
        for _,t in pairs(tests) do
            local worked,why=AS_TRACE.pcall("test observation "..t.name,observeTest,t,now)
            if not worked then finish(t,'FAIL observation: '..tostring(why)) end
        end
        if not suite.running then A.flightTestActive=not not suite.blocked or next(tests)~=nil or next(retired)~=nil end
    end)
    if not ok then suiteLog('ERROR '..tostring(err)); suite.blocked=true; suite.cancel=true; A.flightTestActive=true end
    if not suite.running and not next(tests) and not next(retired) then
        diagnosticScheduled=false
        if diagnosticHandler then
            local removed,why=pcall(world.removeEventHandler,diagnosticHandler)
            if removed then diagnosticHandler=nil else env.warning('Manual diagnostic handler cleanup: '..tostring(why)) end
        end
        return nil
    end
    return now+2
end
local function diagnosticEvent(_,e)
    if not next(tests) or e.id~=world.event.S_EVENT_LAND or not e.initiator then return end
    pcall(function()
        local name=e.initiator:getName(); local t=tests[name:sub(1,-3)]
        if t and name==t.name..'_1' and e.place and e.place:getName()==t.base then
            t.landed=true; t.landedAt=timer.getTime(); suiteLog('PASS landing event '..t.name)
        end
    end)
end
local function startManual(mode,typ)
    if suite.running or A.flightTestActive or next(A.flights) then return say('WAIT: supplier, test or cleanup active') end
    if not diagnosticHandler then
        local h={onEvent=diagnosticEvent}
        local ok,why=pcall(AS_TRACE.event,"crossfire:25451 manual diagnostic",h)
        if not ok then return say('FAIL diagnostic event registration: '..tostring(why)) end
        diagnosticHandler=h
    end
    if not diagnosticScheduled then
        local ok,why=pcall(AS_TRACE.schedule,"crossfire:25486 manual diagnostic",step,{},timer.getTime()+2)
        if not ok then
            local removed=pcall(world.removeEventHandler,diagnosticHandler)
            if removed then diagnosticHandler=nil end
            return say('FAIL diagnostic scheduler: '..tostring(why))
        end
        diagnosticScheduled=true
    end
    safeStart(mode,typ,false)
end
local function installTests(_,now)
    if MISSION_ENDED then return end
    if not A.ready then return now+5 end
    local blue=coalition.side.BLUE
    local menu=missionCommands.addSubMenuForCoalition(blue,'Antistasi diagnostics')
    missionCommands.addCommandForCoalition(blue,'Manual diagnostics status',menu,function()
        say('Automatic tests OFF | '..count(tests)..' active | '..count(retired)..' cleanup')
    end)
    missionCommands.addCommandForCoalition(blue,'1 - Check HQ and bridge files',menu,function()
        local ok,err=pcall(preflight); say(ok and 'PASS campaign, HQ and live bridge' or 'FAIL '..tostring(err))
    end)
    for _,typ in ipairs({'C-130','IL-76MD'}) do
        local sub=missionCommands.addSubMenuForCoalition(blue,typ,menu)
        for _,row in ipairs({{'2 - Spawn only','spawn'},{'3 - Delayed controller','controller'},{'4 - Land at HQ','land'},{'5 - Land, depart, exit','roundtrip'}}) do
            local m,t=row[2],typ
            missionCommands.addCommandForCoalition(blue,row[1],sub,function()
                startManual(m,t)
            end)
        end
    end
    missionCommands.addCommandForCoalition(blue,'Cancel manual test',menu,function() for _,t in pairs(tests) do if not t.auto then finish(t,'CANCELLED') end end end)
    env.info('[AS31T] Automatic diagnostics OFF; manual tests available; supplier certification gate bypassed')
    AS_TRACE.mark('MARK','automatic flight tests','disabled; normal orders enabled')
end
AS_TRACE.schedule("crossfire:25485",installTests,{},timer.getTime()+5)

function A.awaitingInbound()
    for _,o in pairs(A.state.orders) do
        if not o.credited and (o.status=='loading' or o.status=='resuming' or o.status=='unloading' or o.status=='in_transit') then return true end
    end
    return false
end
end

do
local A=Anti
local function physical(u,part)
    if part.squad_id then
        local def=InfantrySquads.getDef(part.squad_id)
        return def and InfantrySquads.spawnInactive(def,u)
    end
    if part.type==ctld.AssetTypes.TROOPS then return ctld.spawnTroop(u,part) end
    return ctld.spawnCargoCrate(u,part)
end
function A.issuePhysical(u,z,part)
    if not A.takePart(z,part.name) then return false,'No local stock' end
    local ok,result=pcall(physical,u,part)
    if not ok or not result then
        local stock=A.state.depots[z.name]
        stock[part.name]=stock[part.name]+1
        if not ok then env.error('CTLD issue '..tostring(result)) end
        return false,'Placement failed. Stock restored.'
    end
    A.cargoChanged=true
    return true,part.desc..' placed. Local stock '..A.state.depots[z.name][part.name]
end
function A.showDepot(u)
    local lines={}
    for _,z in ipairs(zones) do
        local stock=A.state.depots[z.name]
        if stock and z.side==coalition.side.BLUE and z:isPointInsideZone(u:getPoint()) then
            for name in pairs(A.catalogParts) do lines[#lines+1]=name..' x'..(stock[name] or 0) end
            table.sort(lines)
            table.insert(lines,1,z.name..' | Depot')
            break
        end
    end
    trigger.action.outTextForUnit(u:getID(),#lines>0 and table.concat(lines,'\n') or 'No friendly depot here',15)
end
function A.restoreCrate(a)
    local partName=a.part_name or ctld.getPackedPartName(a.unit_name)
    local part=ctld.findPartByName(partName)
    if not part or not a.point or not a.unit_name then return false end
    local suffix=tonumber(a.unit_name:match('_(%d+)$')) or 0
    ctld.nextGroupId=math.max(ctld.nextGroupId,suffix)
    local obj=StaticObject.getByName(a.unit_name)
    if obj and obj:isExist() then return false end
    local placed=AS_TRACE.call("crossfire:25539 mist.dynAddStatic",mist.dynAddStatic,{type=a.asset_name,name=a.unit_name,category='Cargos',
        country=a.coalition==coalition.side.BLUE and country.id.CJTF_BLUE or country.id.CJTF_RED,
        x=a.point.x,y=a.point.z,heading=a.heading or 0,mass=part.weight})
    if not placed then return false end
    a.part_name=partName
    table.insert(ctld.placed_assets,a)
    return true
end
function A.bindCargo(id,u,r)
    ctld.users[id]=nil
    if ctld.isDynamicCargoCapable(u) or not r.manifest then return end
    local parts={}
    for _,name in ipairs(r.manifest) do
        local part=ctld.findPartByName(name)
        if part then parts[#parts+1]=part end
    end
    ctld.users[id]={unit=u,parts=parts,is_dynamic_cargo=false}
end
function A.recordCargo(id,r)
    local user=ctld.users[id]
    if not user or user.is_dynamic_cargo then return end
    local names={}
    for _,part in ipairs(user.parts) do names[#names+1]=part.name end
    r.manifest=names
end
end

