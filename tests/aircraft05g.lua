-- Offline exercise of the actual source; no DCS native APIs are executed.
local header=[[
timer={getTime=function()return 0 end,scheduleFunction=function()end}
coalition={side={BLUE=2},getPlayers=function()return {}end}
world={event={},addEventHandler=function()end}
env={info=function()end,warning=error}
missionCommands={addCommandForCoalition=function()end}
trigger={action={}}
]]
local test=[[
local initial=#fleet.records
local b={getID=function()return 32 end,getPoint=function()return {x=0,y=0,z=0}end}
Unit={Category={AIRPLANE=0,HELICOPTER=1},getDescByName=function(kind)return {category=kind=="AH-64D_BLK_II" and 1 or 0,speedMax0=300,speedMax=400,fuelMassMax=4000}end}
country={id={CJTF_BLUE=1}}
Group={Category={AIRPLANE=0}}
coord={LLtoLO=function(lat,lon,alt)return {x=0,y=alt,z=-64000}end}
land={getSurfaceType=function()return 3 end,getHeight=function()return 800 end}
do
    -- Coastline fixture: an isolated lake nearer the base must be rejected.
    local findOffshore=supplierOptions.offshoreOrigin
    land.getSurfaceType=function(p)
        if p.y<=-30000 or (p.x*p.x+(p.y+8000)^2<1500^2) then return 3 end
        return 1
    end
    local sea1=assert(findOffshore(b,1))
    local sea2=assert(findOffshore(b,2))
    assert(sea1.z<=-30500 and sea1.z>=-31000 and distance(sea1,sea2)>=2000^2)
    assert(distance(sea1,assert(findOffshore(b,1)))==0)
    supplierOptions.offshoreCache=nil
end
land.getSurfaceType=function()return 3 end
-- Existing flight fixture uses a fixed mock offshore origin.
supplierOptions.offshoreOrigin=function()return coord.LLtoLO(0,0,3800)end
reserve=function()return {},{},{plane={id=7},large={id=6}}end
assert(supplierOptions.runway=='22' and landingTests.runway=='22')
local created={}
coalition.addGroup=function(_,_,data)created[#created+1]=data;return {}end
local id=string.rep('a',32)
assert(StasiDebug.submit(debugSession,id,'aircraft','F-16C_50',1,'')=='queued')
assert(StasiDebug.submit(debugSession,id,'aircraft','F-16C_50',1,'')=='duplicate')
assert(StasiDebug.submit(debugSession,string.rep('b',32),'aircraft','AH-64D_BLK_II',1,'')=='limit')
assert(#fleet.records==initial and outcomes[id]=='restart')
assert(debugPoll(b,2,true,false))
assert(#created==1 and #fleet.records==initial and outcomes[id]=='applied')
local route=created[1].route.points
assert(route[#route].type=='Land' and route[#route].airdromeId==32)
local option=route[1].task.params.tasks[4].params.action
assert(option.id=='Option' and option.params.name==36 and option.params.value==0)
assert(created[1].units[1].payload.fuel==4000)
local f=debugFlights[created[1].name];assert(f.aircraft and not f.cargo)
local exists=true
local plane={isExist=function()return true end,getID=function()return 11 end,getPlayerName=function()end,
getLife=function()return 100 end,inAir=function()return not f.landed end,
getPoint=function()return {x=10,y=0,z=10}end,getVelocity=function()return {x=0,z=0}end}
local group={isExist=function()return exists end,getID=function()return 10 end,getUnit=function()return plane end,destroy=function()exists=false end}
Group.getByName=function()if exists then return group end end
arrivalStand=function()return 7,{x=10,y=0,z=10},'stand 7'end
for t=62,84,2 do debugPoll(b,t,true,false) end
assert(#fleet.records==initial and exists)
f.landed=true
for t=86,106,2 do debugPoll(b,t,true,false) end
assert(not exists and #fleet.records==initial and f.state=='retiring')
debugPoll(b,108,true,false)
assert(#fleet.records==initial+1 and outcomes[id]=='complete' and not aircraftPending[id])
for t=110,120,2 do debugPoll(b,t,true,false) end
assert(#fleet.records==initial+1)
-- A missing inbound aircraft is not credited.
local id2=string.rep('c',32)
assert(StasiDebug.submit(debugSession,id2,'aircraft','Su-25T',1,'')=='queued')
assert(debugPoll(b,122,true,false))
local second=debugFlights[created[2].name];second.destroyed=true
debugPoll(b,124,true,false)
assert(outcomes[id2]=='lost' and #fleet.records==initial+1)
-- Cargo transports use terrain and wind to plan an ordinary descending route.
b.getRunways=function()return {{Name=4,course=0,position={x=0,y=800,z=0},length=2500,width=50}}end
atmosphere={getWind=function()return {x=-5,y=0,z=0}end}
local default22=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false))
assert(default22.runway=='22' and default22.gate.x>0)
supplierOptions.runway='automatic' -- retain independent wind-policy fixtures below
land.getHeight=function(p)if p.y<-30000 then return 2300 else return 800 end end
supplierOptions.liveries={["c-130"]={"Fictional Cargo"},["f-16c_50"]={"Civilian Demo"}}
local ok=startSupplier(b,{id=string.rep('d',32),quantity=1,kind='C-130',cargo={1,0,0,0},action='supplier'},126)
assert(ok)
local fast=created[#created]
assert(fast.units[1].livery_id=='Fictional Cargo')
assert(fast.units[1].callsign.name=='Enfield31' and fast.units[1].onboard_num=='003' and fast.route.routeRelativeTOT)
assert(created[1].units[1].livery_id==nil)
assert(fast.units[1].name:match("^Freight Expectations 003$"))
assert(fast.name==fast.units[1].name.." Flight")
assert(debugFlights[fast.name].unitName==fast.units[1].name)
do
    local p=fast.route.points
    local last=#p
    assert(last>=5 and last<=6 and p[last].type=='Land')
    assert(p[1].alt==p[2].alt and p[1].alt>=2900)
    assert(p[1].speed_locked and p[1].ETA_locked and p[1].ETA==0 and not p[last].speed_locked)
    local slow,gate=p[last-2],p[last-1]
    assert(math.abs(-1250-gate.x-8*1852)<0.001 and gate.x-slow.x>=2*1852 and math.abs(gate.y)<0.01)
    local function leg(x1,y1,x2,y2)return math.sqrt((x2-x1)^2+(y2-y1)^2)end
    local newDistance=0
    for i=2,last do
        newDistance=newDistance+leg(p[i-1].x,p[i-1].y,p[i].x,p[i].y)
        if i<last then
            assert(p[i-1].alt>=p[i].alt and p[i].speed_locked)
            local a,c,d=p[i-1],p[i],p[i+1]
            local ax,az=c.x-a.x,c.y-a.y
            local bx,bz=d.x-c.x,d.y-c.y
            assert((ax*bx+az*bz)/math.sqrt((ax*ax+az*az)*(bx*bx+bz*bz))>=math.cos(math.pi/4)-0.00001)
            assert(p[i].speed==(i==last-1 and 125 or 300))
        end
    end
    local oldDistance=leg(p[1].x,p[1].y,-27250,0)+27250
    assert(newDistance<oldDistance)
    assert(fast.units[1].alt==p[1].alt and fast.units[1].speed==300 and p[1].speed==300 and p[last].speed==85)
end
assert(not startSupplier(b,{id=string.rep('f',32),quantity=1,kind='IL-78M',action='supplier'},127))
atmosphere.getWind=function()return {x=5,y=0,z=0}end
local other=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false))
assert(other.gate.x>0 and #other.cruise>=1)
assert(other.start.y>=other.transit.y and other.transit.y>=other.slow.y and other.slow.y>=other.gate.y)
local compact=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},true))
assert(math.abs(compact.gate.x-1250-8*1852)<0.001 and compact.slow.x-compact.gate.x>=2*1852)
-- Calm wind uses Rayak's observed preference; override predicts the other end.
b.getRunways=function()return {{Name=4,course=-math.rad(40),position={x=0,y=800,z=0},length=2500,width=50}}end
atmosphere.getWind=function()return {x=0,y=0,z=0}end
local calm=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false))
assert(calm.runway=="22" and #calm.cruise>=1)
supplierOptions.runway="04"
local forced=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false))
assert(forced.runway=="04" and #forced.cruise>=1)
supplierOptions.runway="04"
local diagnostic=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false,true,"22"))
assert(diagnostic.runway=="22" and diagnostic.source=="diagnostic" and #diagnostic.cruise>=1)
assert(supplierOptions.runway=="04")
local normal=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false,true))
assert(normal.runway=="04" and #normal.cruise>=1)
supplierOptions.runway="automatic"
local low=assert(supplierOptions.plan(b,{x=0,y=3800,z=-64000},false,true))
assert(low.runway==calm.runway and low.start.y<calm.start.y and low.gate.y<calm.gate.y)
assert(low.start.y==low.transit.y and low.transit.y>=low.gate.y)
assert(startSupplier(b,{id=string.rep('9',32),quantity=1,kind='F-16C_50',action='aircraft'},127))
local fighter=created[#created]
assert(fighter.units[1].livery_id=='Civilian Demo')
assert(fighter.units[1].speed==300 and fighter.units[1].callsign.name)
do
    local fp=fighter.route.points
    local fn=#fp
    assert(fn>=5 and fn<=6 and fp[fn].type=="Land" and fp[fn].airdromeId==32)
    assert(fp[1].alt==low.start.y and fp[2].alt==low.transit.y and fp[fn-2].alt==low.slow.y and fp[fn-1].alt==low.gate.y)
    for i=1,fn-1 do assert(fp[i].speed==(i==fn-1 and 125 or 300)) end
end
assert(fighter.units[1].name:match("^Stasi Ferry "))
debugFlights[fighter.name].finished=true
assert(not debugFlights[fast.name].origin)
debugFlights[fast.name].finished=true
supplierOptions.roundtrip=true
assert(startSupplier(b,{id=string.rep('e',32),quantity=1,kind='C-130',cargo={1,0,0,0},action='supplier'},128))
local rt=created[#created]
assert(rt.units[1].name~=fast.units[1].name and rt.name~=fast.name)
local rn=#rt.route.points
assert(rn>=6 and rn<=7 and rt.route.points[rn-1].type=='LandReFuAr')
assert(rt.route.points[rn-3].speed==300 and rt.route.points[rn-2].speed==125)
assert(debugFlights[rt.name].origin)
-- Active transport slots continue beyond three without reusing an active slot.
local occupied={}
for i=1,5 do
    local n="mock-flight-"..i
    debugFlights[n]={slot=i,finished=false}
    occupied[n]=true
end
assert(supplierSlot()>=6)
for n in pairs(occupied) do debugFlights[n]=nil end
-- Diagnostic groups do not touch normal flight/order records.
local n=0;for _ in pairs(debugFlights) do n=n+1 end
local originalCount=#fleet.records
local case=landingTests.cases[5]
assert(startSupplier(b,{id='diagnostic',action='aircraft',quantity=1,kind=case.types[1],testCase=case},130))
local mixed=created[#created]
assert(#mixed.units==4 and mixed.units[2].type=='FA-18C_hornet' and mixed.units[3].type=='MiG-29A' and mixed.units[4].type=='F-15C')
assert(mixed.units[1].name~=mixed.units[2].name and mixed.units[1].y~=mixed.units[2].y)
assert(mixed.route.points[1].task.params.tasks[4].params.action.params.value==1)
assert(landingTests.active[5].count==4 and #fleet.records==originalCount and outcomes.diagnostic==nil)
local after=0;for _ in pairs(debugFlights) do after=after+1 end
assert(n==after)
assert(landingTests.event({place={getName=function()return 'Rayak'end}},mixed.units[2].name,true,false))
assert(landingTests.active[5].expected[mixed.units[2].name].runwayEvent)
assert(not landingTests.event({},'ordinary aircraft',true,false))
-- Exercise the observer's real lexical reference to onArrivalField,
-- native type verification, per-unit ground observation, cleanup and isolation.
local native={}
for i,data in ipairs(mixed.units) do
    local idx,record=i,data
    native[i]={getName=function()return record.name end,getTypeName=function()return record.type end,
        isExist=function()return true end,getPlayerName=function()end,getID=function()return 100+idx end,
        getPoint=function()return {x=0,y=800,z=0}end,getVelocity=function()return {x=0,z=0}end,
        getLife=function()return 100 end,inAir=function()return false end}
end
local present=true
Group.getByName=function(name)
    if name==mixed.name and present then
        return {isExist=function()return true end,getID=function()return 10 end,getUnits=function()return native end,
            destroy=function()present=false end}
    end
end
assert(landingTests.poll(b,200,true,false,landingTests.active[5]))
assert(landingTests.active[5].result and landingTests.active[5].stopped==200)
assert(landingTests.poll(b,220,true,false,landingTests.active[5]) and not present)
assert(landingTests.poll(b,222,true,false,landingTests.active[5]) and landingTests.active[5].phase=='complete')
assert(#fleet.records==originalCount and outcomes.diagnostic==nil)
-- Five independent groups can coexist, with distinct group identities.
landingTests.active={};local n0=#created
for i=1,landingTests.fighterCount do
    local case=landingTests.cases[i]
    assert(startSupplier(b,{id='diagnostic',action='aircraft',quantity=1,kind=case.types[1],testCase=case,testIndex=i},300+i*2))
end
local total=0
for i=1,5 do
    assert(landingTests.active[i].phase=='inbound')
    total=total+landingTests.active[i].count
end
assert(total==11 and #created==n0+5)
assert(#fleet.records==originalCount and outcomes.diagnostic==nil)
landingTests.publish()
-- One transport pair, same native landing option but wider spacing.
landingTests.active={}
for key,i in pairs(landingTests.transportCases) do
    local case=landingTests.cases[i]
    assert(case.transport and #case.types==2 and case.mode==1)
    assert(startSupplier(b,{id='diagnostic',action='aircraft',quantity=1,kind=case.types[1],testCase=case,testIndex=i},400+i))
    local pair=created[#created]
    assert(#pair.units==2 and pair.units[1].type==case.types[1] and pair.units[2].type==case.types[2])
    local dx,dz=pair.units[1].x-pair.units[2].x,pair.units[1].y-pair.units[2].y
    assert(dx*dx+dz*dz>=200^2-0.01)
    assert(pair.route.points[1].task.params.tasks[4].params.action.params.value==1)
    assert(landingTests.active[i].lowProfile==false)
    assert(#fleet.records==originalCount and outcomes.diagnostic==nil)
end
-- Real module compilation and atomic rollback without native DCS calls.
landingTests.active=nil
local moduleSource=assert(moduleFixture)
local oldModule=arrivalModule
local m,why=landingTests.compileModule(moduleSource);assert(m,why)
assert(m.revision=="arrival-4" and m.schema==2 and m.approachSpeed==125)
assert(not landingTests.compileModule("return {schema=99}"))
assert(not landingTests.compileModule("this is invalid lua"))
local revised=moduleSource:gsub('revision="arrival%-4"','revision="arrival-5"'):gsub('approachSpeed=125','approachSpeed=115')
landingTests.reloadPending={id=string.rep('1',32),kind="Arrival",source=revised}
assert(landingTests.applyReload() and arrivalModule.revision=="arrival-5" and arrivalModule.approachSpeed==115)
assert(previousArrivalModule==oldModule)
landingTests.reloadPending={id=string.rep('2',32),kind="Arrival",source="return {}"}
assert(landingTests.applyReload() and arrivalModule.revision=="arrival-5")
landingTests.reloadPending={id=string.rep('3',32),kind="Rollback",source=""}
assert(landingTests.applyReload() and arrivalModule==oldModule and #fleet.records==originalCount)
-- Cancellation handles active, failed and not-yet-spawned cases, including
-- airborne AI and an owned blocker; it never searches arbitrary groups.
local name="Stasi Landing Test cancellation"
local unitName=name.." 1"
local blockerName="Stasi Runway Blocker cancellation"
local present={ [name]=true,[blockerName]=true, unrelated=true }
local destroyed={}
local occupied=false
Group.getByName=function(n)
    if not present[n] then return nil end
    local unit={isExist=function()return true end,getName=function()return n.." 1"end,
        getPlayerName=function()return occupied and "Player" or nil end,getID=function()return 123 end}
    return {isExist=function()return true end,getID=function()return 99 end,getUnits=function()return {unit}end,
        destroy=function()present[n]=false;destroyed[#destroyed+1]=n end}
end
landingTests.active={[1]={name=name,phase="review",expected={[unitName]={id=123}},started=0}}
landingTests.blocker={name=blockerName,unit=blockerName.." 1",started=0,unitId=123}
landingTests.requested=2
assert(landingTests.beginCancel() and not landingTests.requested and landingTests.cancelling)
occupied=true
landingTests.cancelPoll(100,true,false)
assert(present[name] and #destroyed==0 and landingTests.active[1].phase=="review")
occupied=false
assert(landingTests.beginCancel())
for now=102,120,2 do if landingTests.cancelling then landingTests.cancelPoll(now,true,false) end end
assert(landingTests.cancelled and not landingTests.active and not landingTests.blocker)
assert(#destroyed==2 and present.unrelated and #fleet.records==originalCount)
-- Native direction is determined by runway geometry and rolling velocity,
-- never by the requested approach. Ignore stationary or off-runway units.
local runwayBase={getPoint=function()return {x=0,y=800,z=0}end,
    getRunways=function()return {{position={x=0,y=800,z=0},course=0,length=2500,width=50}}end}
local roll={x=0,y=800,z=0}
local a=assert(landingTests.detectDirection(runwayBase,roll,{x=80,z=0}))
local z=assert(landingTests.detectDirection(runwayBase,roll,{x=-80,z=0}))
assert(a.label=="04" and z.label=="22")
assert(not landingTests.detectDirection(runwayBase,roll,{x=0,z=0}))
assert(not landingTests.detectDirection(runwayBase,{x=0,y=800,z=500},{x=80,z=0}))
local observed={}
assert(landingTests.recordDirection(runwayBase,observed,"Mock ferry","F-16C_50","04",roll,{x=-80,z=0},"touch"))
assert(observed.actualRunway=="22" and landingTests.currentDirection(runwayBase,timer.getTime())=="22")
assert(not landingTests.recordDirection(runwayBase,observed,"Mock ferry","F-16C_50","04",roll,{x=-80,z=0},"rollout"))
assert(landingTests.runwayCounts["22"]==1)
landingTests.runwayReport(runwayBase,timer.getTime())
-- Purchasing batches share the native group but not the order ledger.
do
    debugFlights={};debugQueue={};aircraftPending={}
    landingTests.active=nil;landingTests.requested=nil
    timer.getTime=function()return 1000 end
    Group.getByName=function()return nil end
    local first,second=string.rep('a1',16),string.rep('b2',16)
    local before=#created
    assert(StasiDebug.submit(debugSession,first,'aircraft','F-16C_50',1,'batch')=='queued')
    assert(StasiDebug.submit(debugSession,second,'aircraft','FA-18C_hornet',1,'batch')=='queued')
    assert(aircraftCount()==2 and #supplierOptions.collectFerries(debugQueue[1])==1)
    debugPoll(b,1010,true,false)
    assert(#created==before and #debugQueue==2)
    debugPoll(b,1030,true,false)
    assert(#created==before+1 and #debugQueue==0)
    local shared=created[#created]
    assert(#shared.units==2 and shared.units[1].type=='F-16C_50' and shared.units[2].type=='FA-18C_hornet')
    local lead=debugFlights[shared.name]
    local wing=debugFlights[shared.units[2].name]
    assert(lead.grouped and wing.grouped and lead.id==first and wing.id==second and lead.slot==wing.slot)
    assert(lead.name==wing.name and lead.unitName~=wing.unitName and aircraftCount()==2)
    local present,wingAirborne=true,true
    local pos={x=5,y=800,z=5}
    local wingPos={x=50,y=800,z=50}
    local function unit(f,id,p,isAirborne)
        return {isExist=function()return present end,getName=function()return f.unitName end,
            getID=function()return id end,getTypeName=function()return f.kind end,getPlayerName=function()end,
            getLife=function()return 100 end,inAir=isAirborne,
            getPoint=function()return p end,getVelocity=function()return {x=0,y=0,z=0}end,
            destroy=function()error("individual retirement destroys shared route")end}
    end
    local leadUnit=unit(lead,501,pos,function()return false end)
    local wingUnit=unit(wing,502,wingPos,function()return wingAirborne end)
    local group={isExist=function()return present end,getID=function()return 500 end,
        getUnits=function()return present and {wingUnit,leadUnit} or {} end,
        destroy=function()present=false end}
    assert(supplierOptions.flightUnit(group,lead)==leadUnit and supplierOptions.flightUnit(group,wing)==wingUnit)
    Group.getByName=function(n)if n==shared.name and present then return group end end
    lead.landed=true;lead.runwayObserved=true;lead.stopped=1090;lead.standId=7;lead.anchor=pos
    arrivalStand=function(_,u)if u==leadUnit then return 7,pos,"stand 7" else return 8,wingPos,"stand 8" end end
    local stock=#fleet.records
    trackFlight(b,1110,true,false)
    assert(present and lead.state=='parked' and not wing.finished and #fleet.records==stock)
    assert(supplierOptions.flightUnit(group,wing)==wingUnit)
    wingAirborne=false;wing.landed=true;wing.runwayObserved=true
    trackFlight(b,1112,true,false)
    assert(present and not lead.finished and not wing.finished)
    trackFlight(b,1150,true,false)
    assert(not present and lead.state=='retiring' and wing.state=='retiring' and #fleet.records==stock)
    trackFlight(b,1152,true,false)
    trackFlight(b,1154,true,false)
    assert(lead.finished and wing.finished and outcomes[first]=='complete' and outcomes[second]=='complete')
    assert(#fleet.records==stock+2)
end
-- Cargo and aircraft orders have separate compatible batches.
do
    debugQueue={};debugFlights={}
    local a={id=string.rep('c1',16),kind="IL-76MD",action="supplier",quantity=1,cargo={1,0,0,0},batchAt=1200}
    local c={id=string.rep('c2',16),kind="IL-76MD",action="supplier",quantity=1,cargo={0,1,0,0},batchAt=1201}
    local d={id=string.rep('c3',16),kind="IL-76MD",action="supplier",quantity=1,cargo={0,0,1,0},batchAt=1202}
    debugQueue={a,c,d}
    assert(supplierOptions.groupLimit(a)==2 and supplierOptions.compatibleFerry(a,c))
    assert(not supplierOptions.compatibleFerry(a,{kind="IL-76MD",action="aircraft",batchAt=1201}))
    assert(not supplierOptions.compatibleFerry(a,{kind="C-130",action="supplier",cargo=c.cargo,batchAt=1201}))
    a.batchOrders=supplierOptions.collectFerries(a)
    assert(#a.batchOrders==1 and a.batchOrders[1]==c)
    assert(startSupplier(b,a,1202))
    local shared=created[#created]
    assert(#shared.units==2 and #a.dispatchedOrders==2)
    local lead,wing=debugFlights[shared.name],debugFlights[shared.units[2].name]
    assert(lead.cargo==a.cargo and wing.cargo==c.cargo and lead.id~=wing.id)
    assert(lead.grouped and wing.grouped and lead.mode==1 and wing.mode==1)
    local action=shared.route.points[1].task.params.tasks[4].params.action
    assert(action.id=="Option" and action.params.name==36 and action.params.value==1)
end
print('PASS: aircraft handoff, routes, cancellation, runway direction and grouped purchases')
]]
local f=assert(io.open('rebuild/lua/foundation.lua','r'));local src=f:read('*a');f:close()
local moduleFixture=assert(src:match("%-%- STASI_ARRIVAL_MODULE_BEGIN\n(.-)%-%- STASI_ARRIVAL_MODULE_END"))
assert((loadstring or load)(header..'\nlocal moduleFixture='..string.format('%q',moduleFixture)..'\n'..src..'\n'..test))()
