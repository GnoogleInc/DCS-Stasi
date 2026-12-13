-- Fleet 0.2. Only records in state.fleet are serialised.
do
local A=Anti
local blue=coalition.side.BLUE
local records,active,models,types={},{},{},{}
local dirty,ready=false,false
local function notify(s) trigger.action.outTextForCoalition(blue,'Fleet | '..s,10) end
local exists=AS_SHARED.exists
local distance=AS_SHARED.distanceSquared
local airfields={}
local function friendly(name)
    local z=airfields[name]
    if z and z.side==blue then
        local b=Airbase.getByName(name)
        if b and b:getCoalition()==blue then return b end
    end
end
local function nearby(u)
    if u:inAir() then return end
    local p=u:getPoint()
    local best,d=nil,4000^2
    for _,z in pairs(airfields) do
        if z.zone_type==ZoneTypes.AIRBASE and z.side==blue and z.airbase_name and z:isPointInsideZone(p) then
            local b=friendly(z.airbase_name)
            if b and distance(p,b:getPoint())<d then best,d=b,distance(p,b:getPoint()) end
        end
    end
    return best
end
local function change(r,status,note)
    r.status,r.note,r.available=status,note,false
    dirty=true
end
-- Native counts keep the dynamic menu open. Only records authorise checkout.
local inspected={}
local function publish(base,amount)
    local b=Airbase.getByName(base)
    local w=b and b:getCoalition()==blue and b:getWarehouse()
    if not w then return end
    if amount==0 then
        inspected[base]=nil
    elseif not inspected[base] and w.getInventory then
        local ok,inv=pcall(function() return AS_TRACE.method("crossfire:26534 getInventory",w,"getInventory") end)
        if ok and inv and type(inv.aircraft)=='table' then
            for kind in pairs(inv.aircraft) do
                if type(kind)=='string' then types[kind]=true end
            end
            inspected[base]=true
        end
    end
    for t in pairs(types) do
        -- Installed modules vary between hosts.
        pcall(function()
            if w:getItemCount(t)~=amount then AS_TRACE.method("crossfire:26545 setItem",w,"setItem",t,amount) end
        end)
    end
end
function A.clearSpawnMenu(base)
    if base then publish(base,0) end
end
local function sync()
    for name,z in pairs(airfields) do
        if z.side==blue then publish(name,16) end
    end
end
function A.snapshotCargo()
    if A.recordCargo then
        for id,f in pairs(active) do A.recordCargo(id,f.r) end
    end
end
local function lost(r,why)
    r.manifest=nil
    change(r,'lost',why)
    local o=r.purchase and A.state.orders[r.purchase]
    if o and o.status=='awaiting_ferry' then o.status='lost' o.reason=r.id..' lost before delivery' end
    r.pilot=nil
    notify(r.id..' lost ('..why..')')
end
local function proxyName(r) return 'AS-PARK-'..r.id end
local function checkModel(r)
    local m=models[proxyName(r)]
    local u=m and AS_NATIVE_IDENTITY.resolve(Unit,proxyName(r),m.unitId)
    if m and (not u or u:getLife()<=0) then
        models[proxyName(r)]=nil
        lost(r,'parked aircraft destroyed')
    end
end
-- Display the shared fleet on free stands. Native dynamic slots remain authoritative.
local rampCache={}
local function minimumRadius(t)
    local mode=(A.config.aircraft_parking or {})[t]
    if mode=='large' or t=='C-130J-30' or t=='Hercules' then return 28 end
    if t=='AH-64D_BLK_II' then return 11 end
    if t=='Su-25T' then return 12 end
    return mode=='helicopter' and 17 or 16
end
local exported={["A-10A"]=12.45,["A-10C"]=12.45,["A-10C_2"]=12.45,["A-20G"]=13.93,["A-50"]=37.66,["A6E"]=21.72,["AH-1W"]=9.03,["AH-64A"]=10.42,["AH-64D"]=10.42,["AH-64D_BLK_II"]=13.6,["AJS37"]=13.72,["AV8BNA"]=8.87,["An-26B"]=21.58,["An-30M"]=21.39,["B-1B"]=36.05,["B-52H"]=39.31,["Bf-109K-4"]=8.55,["C-101CC"]=8.68,["C-101EB"]=8.68,["C-130"]=27.22,["C-130J-30"]=27.9,["C-17A"]=43.34,["CH-47D"]=8.07,["CH-47Fbl1"]=8.34,["CH-53E"]=19.82,["Christen Eagle II"]=4.88,["E-2C"]=16.44,["E-3A"]=34.78,["F-100D"]=11.61,["F-104G"]=10.75,["F-117A"]=11.92,["F-14A"]=15.0,["F-14A-95-GR"]=15.71,["F-14B"]=15.71,["F-14BU"]=15.71,["F-15C"]=13.03,["F-15E"]=12.53,["F-15ESE"]=12.53,["F-16A"]=9.88,["F-16A MLU"]=9.88,["F-16C bl.50"]=9.88,["F-16C bl.52d"]=9.88,["F-16C_50"]=9.0,["F-4E"]=12.27,["F-4E-45MC"]=11.24,["F-5E"]=9.44,["F-5E-3"]=8.99,["F-5E-3_FC"]=8.99,["F-86F Sabre"]=10.12,["F-86F_FC"]=10.12,["F/A-18A"]=10.3,["F/A-18C"]=10.42,["F4U-1D"]=10.65,["F4U-1D_CW"]=10.65,["FA-18C_hornet"]=10.42,["FW-190A8"]=9.05,["FW-190D9"]=8.78,["Falcon_Gyrocopter"]=4.61,["H-6J"]=26.04,["Hawk"]=7.89,["I-16"]=6.53,["IL-76MD"]=37.66,["IL-78M"]=36.74,["J-11A"]=14.89,["JF-17"]=9.82,["KC-135"]=30.43,["KC130"]=35.21,["KC135MPRS"]=30.43,["KJ-2000"]=37.66,["Ka-27"]=9.21,["Ka-50"]=8.87,["Ka-50_3"]=8.87,["L-39C"]=8.19,["L-39ZA"]=9.44,["La-7"]=7.56,["M-2000C"]=8.54,["MB-339A"]=8.5,["MB-339APAN"]=8.5,["MQ-9 Reaper"]=12.7,["Mi-24P"]=12.64,["Mi-24V"]=12.46,["Mi-26"]=22.1,["Mi-8MT"]=18.27,["MiG-15bis"]=8.28,["MiG-15bis_FC"]=8.28,["MiG-19P"]=8.08,["MiG-21Bis"]=9.61,["MiG-23MLD"]=14.22,["MiG-25PD"]=15.78,["MiG-25RBT"]=15.78,["MiG-27K"]=12.05,["MiG-29 Fulcrum"]=11.15,["MiG-29A"]=11.22,["MiG-29G"]=11.22,["MiG-29S"]=11.22,["MiG-31"]=21.54,["Mirage 2000-5"]=9.45,["Mirage-F1AD"]=8.91,["Mirage-F1AZ"]=8.91,["Mirage-F1B"]=8.91,["Mirage-F1BD"]=8.91,["Mirage-F1BE"]=8.91,["Mirage-F1BQ"]=8.91,["Mirage-F1C"]=8.91,["Mirage-F1C-200"]=8.91,["Mirage-F1CE"]=8.91,["Mirage-F1CG"]=8.91,["Mirage-F1CH"]=8.91,["Mirage-F1CJ"]=8.91,["Mirage-F1CK"]=8.91,["Mirage-F1CR"]=8.91,["Mirage-F1CT"]=8.91,["Mirage-F1CZ"]=8.91,["Mirage-F1DDA"]=8.91,["Mirage-F1ED"]=8.91,["Mirage-F1EDA"]=8.91,["Mirage-F1EE"]=8.91,["Mirage-F1EH"]=8.91,["Mirage-F1EQ"]=8.91,["Mirage-F1JA"]=8.91,["Mirage-F1M-CE"]=8.91,["Mirage-F1M-EE"]=8.91,["MosquitoFBMkVI"]=12.68,["OH-58D"]=7.01,["OH58D"]=9.23,["P-47D-30"]=10.34,["P-47D-30bl1"]=10.34,["P-51D"]=9.01,["P-51D-30-NA"]=9.01,["RQ-1A Predator"]=8.8,["S-3B"]=18.33,["S-3B Tanker"]=19.18,["SA342L"]=8.88,["SA342M"]=8.88,["SA342Minigun"]=8.88,["SA342Mistral"]=8.88,["SH-3W"]=21.82,["SH-60B"]=13.4,["SpitfireLFMkIX"]=8.99,["SpitfireLFMkIXCW"]=8.99,["Su-17M4"]=12.27,["Su-24M"]=13.52,["Su-24MR"]=13.52,["Su-25"]=10.56,["Su-25T"]=10.56,["Su-25TM"]=10.56,["Su-27"]=14.89,["Su-30"]=15.75,["Su-33"]=15.05,["Su-34"]=15.94,["TF-51D"]=9.01,["Tornado GR3"]=11.19,["Tornado GR4"]=11.19,["Tornado IDS"]=11.19,["Tu-142"]=40.8,["Tu-160"]=39.42,["Tu-22M3"]=37.1,["UH-1H"]=9.0,["UH-60A"]=14.35,["WingLoong-I"]=9.08,["Yak-40"]=17.0,["Yak-52"]=7.86}
local sizes={}
local function radius(t)
    if sizes[t] then return sizes[t] end
    local minimum=minimumRadius(t)
    local ok,r=pcall(function()
        local b=Unit.getDescByName(t).box
        return math.sqrt(math.max(math.abs(b.max.x),math.abs(b.min.x))^2+math.max(math.abs(b.max.z),math.abs(b.min.z))^2)
    end)
    local observed=ok and r>0 and r or 0
    local measured=math.max(observed,exported[t] or 0)
    sizes[t]=measured>=3 and measured or minimum
    if (A.config.aircraft_parking or {})[t]=='helicopter' then sizes[t]=math.max(minimum,sizes[t]) end
    return sizes[t]
end
-- A DCS group can remain visible after destroy() until the next simulation step.
-- Detach the display from the stock ledger before asking DCS to retire it.
local retiring={}
local function cleanDisplay(name,m)
    local u=AS_NATIVE_IDENTITY.resolve(Unit,name,m.unitId)
    if not u then retiring[name]=nil return end
    if u.getPlayerName and u:getPlayerName() then return end
    local g=AS_NATIVE_IDENTITY.resolve(Group,name..'-GROUP',m.groupId)
    if g then AS_TRACE.method('parked proxy group cleanup',g,'destroy')
    else AS_TRACE.method('parked proxy unit cleanup',u,'destroy') end
    -- Do not dereference either native object after destroy.
    if not AS_NATIVE_IDENTITY.resolve(Unit,name,m.unitId) then retiring[name]=nil end
end
local function removeDisplay(m)
    local name=proxyName(m.r)
    if models[name]~=m then return end
    models[name]=nil
    retiring[name]=m
    m.r.stand,m.r.display=nil,'Reserve'
    dirty=true
    pcall(cleanDisplay,name,m)
end
local function cleanPending()
    for name,m in pairs(retiring) do
        local ok=pcall(cleanDisplay,name,m)
        if retiring[name] and not m.reported then
            m.reported=true
            env.info('[AS30] Delayed display cleanup '..name)
        end
    end
end
local function clearArrival(u)
    if not ready or not exists(u) or not u.getCategory or u:getCategory()~=Object.Category.UNIT or u:inAir() then return end
    local cat=u:getDesc().category
    if cat~=Unit.Category.AIRPLANE and cat~=Unit.Category.HELICOPTER then return end
    local p=u:getPoint()
    local rad=radius(u:getTypeName())
    local preferred,best=nil,math.huge
    for _,m in pairs(models) do
        local d=distance(p,m.pos)
        if d<(m.rad+rad+4)^2 then
            checkModel(m.r)
            if models[proxyName(m.r)] then
                if m.r.type==u:getTypeName() and d<best then preferred,best=m.r,d end
                removeDisplay(m)
            end
        end
    end
    return preferred
end
local function footprint(o)
    local desc=o.getDesc and o:getDesc()
    local box=desc and desc.box
    if box and box.min and box.max and box.min.x and box.min.z and box.max.x and box.max.z then
        local x=math.max(math.abs(box.min.x),math.abs(box.max.x))
        local z=math.max(math.abs(box.min.z),math.abs(box.max.z))
        return math.max(3,math.sqrt(x*x+z*z))
    end
    return 18
end
local function clearWorld(p,rad,ignore)
    local clear=true
    local cats=Object.Category
    local vol={id=world.VolumeType.SPHERE,params={point=p,radius=rad+65}}
    AS_TRACE.call("crossfire:26662 world.searchObjects",world.searchObjects,{cats.UNIT,cats.STATIC,cats.CARGO,cats.SCENERY},vol,function(o)
        if not exists(o) or (ignore and o.getName and o:getName()==ignore) then return true end
        local q=o:getPoint()
        if q and math.abs(p.y-q.y)<32 and distance(p,q)<(rad+footprint(o)+3)^2 then
            clear=false
            return false
        end
        return true
    end)
    return clear
end
local function spaced(p,rad,list)
    for _,m in pairs(list) do
        if distance(p,m.pos)<(rad+m.rad+4)^2 then return false end
    end
    return true
end
local function fits(s,mode)
    local k=s.Term_Type
    return k==104 or (mode=='helicopter' and k==40) or (mode=='plane' and k==72)
end
local function layout(base)
    local b=friendly(base)
    if not b then return end
    local rows={}
    for _,s in pairs(AS_TRACE.method("crossfire:26687 getParking",b,"getParking",true) or {}) do
        local p=s.vTerminalPos
        if p and p.x and p.y and p.z and s.Term_Index and s.TO_AC~=1 and s.TO_AC~=true and (s.Term_Type==40 or s.Term_Type==72 or s.Term_Type==104) then
            rows[#rows+1]=s
        end
    end
    table.sort(rows,function(a,b)
        if a.Term_Type~=b.Term_Type then return a.Term_Type<b.Term_Type end
        return a.Term_Index<b.Term_Index
    end)
    -- Reserve space for arrivals first, using stands with the least impact on neighbours.
    local keep={}
    local function choose(radius,large)
        local pick,score
        for _,s in ipairs(rows) do
            local p=s.vTerminalPos
            if (not large or s.Term_Type==104) and spaced(p,radius,models) and spaced(p,radius,keep) then
                local n=0
                for _,other in ipairs(rows) do
                    if other~=s and distance(p,other.vTerminalPos)<(radius+14.6)^2 then n=n+1 end
                end
                if (not score or n<score) and clearWorld(p,radius) then pick,score=p,n end
                if score==0 then break end
            end
        end
        if pick then keep[#keep+1]={pos=pick,rad=radius} end
    end
    choose(28,true)
    if #keep==0 or #rows>=6 then choose(radius('Su-25T'),false) end
    if #keep==0 then return end
    return {rows=rows,keep=keep,failed={}}
end
local retryAt={}
-- Request a native uncontrolled group and let DCS align it at the terminal.
local function stillFree(b,s)
    for _,v in pairs(AS_TRACE.method("crossfire:26722 getParking",b,"getParking",true) or {}) do
        if v.Term_Index==s.Term_Index and v.Term_Type==s.Term_Type and v.TO_AC~=true and v.TO_AC~=1 then return true end
    end
    return false
end
local function parkedIdentity(id)
    local serial=math.max(1,tonumber(string.match(id or '', '%d+$')) or 1)
    local names={'Enfield','Springfield','Uzi','Colt','Dodge','Ford','Chevy','Pontiac'}
    local call=math.floor((serial-1)/9)%#names+1
    local flight=(serial-1)%9+1
    return { [1]=call,[2]=flight,[3]=1,name=names[call]..flight..'1' }, string.format('%03d',(serial-1)%999+1)
end
local function allocate(r,b,s,mode,rad,plan)
    local callsign,tail=parkedIdentity(r.id)
    local name=proxyName(r)
    local p=s.vTerminalPos
    local cat=mode=='helicopter' and Group.Category.HELICOPTER or Group.Category.AIRPLANE
    local point={type='TakeOffParking',action='From Parking Area',airdromeId=b:getID(),
        x=p.x,y=p.z,alt=p.y,alt_type='BARO',speed=0,task={id='ComboTask',params={tasks={}}}}
    local data={name=name..'-GROUP',task='Nothing',uncontrolled=true,lateActivation=false,
        route={points={point}},units={{name=name,type=r.type,skill='High',parking=s.Term_Index,
            callsign=callsign,onboard_num=tail,
            x=p.x,y=p.z,alt=p.y,speed=0,payload={pylons={},fuel=0,flare=0,chaff=0,gun=0}}}}
    local g
    local ok,added=pcall(function()
        g=AS_TRACE.call("crossfire:26738 coalition.addGroup",coalition.addGroup,country.id.CJTF_BLUE,cat,data)
        if not exists(g) then return false end
        local u=g:getUnit(1)
        if not exists(u) or u:inAir() then return false end
        local q=u:getPoint()
        if not q or distance(p,q)>16 or not spaced(q,rad,plan.keep) or not spaced(q,rad,models)
            or not clearWorld(q,rad,name) then return false end
        models[name]={unitId=u:getID(),groupId=g:getID(),pos=q,r=r,rad=rad,recheck=true}
        r.stand,r.display=s.Term_Index,'On ramp'
        dirty=true
        return true
    end)
    if ok and added then return true end
    if exists(g) then AS_TRACE.method("crossfire:26751 destroy",g,"destroy") end
    if not ok then env.warning('Native stand '..s.Term_Index..' '..tostring(added)) end
    return false
end
local function park(r)
    if models[proxyName(r)] or retiring[proxyName(r)] then return end
    r.display,r.stand='Reserve',nil
    local b=friendly(r.base)
    if not b then return end
    if rampCache[r.base]==nil then rampCache[r.base]=layout(r.base) or false end
    local plan=rampCache[r.base]
    if not plan then return end
    local rad=radius(r.type)
    local mode=(A.config.aircraft_parking or {})[r.type] or 'plane'
    local candidates={}
    for _,s in ipairs(plan.rows) do
        local p=s.vTerminalPos
        if fits(s,mode) and not plan.failed[s.Term_Index] and spaced(p,rad,plan.keep) and spaced(p,rad,models) then
            local cost=0
            for _,v in ipairs(plan.rows) do
                local q=v.vTerminalPos
                if s~=v and distance(p,q)<(rad+14.6)^2 and spaced(q,10.6,plan.keep) and spaced(q,10.6,models) then cost=cost+1 end
            end
            candidates[#candidates+1]={s=s,cost=cost}
        end
    end
    table.sort(candidates,function(a,b)
        if a.cost~=b.cost then return a.cost<b.cost end
        return a.s.Term_Index<b.s.Term_Index
    end)
    local attempts=0
    for _,c in ipairs(candidates) do
        local s=c.s
        local key=r.base.."|"..r.type.."|"..s.Term_Index
        if (retryAt[key] or 0)<=timer.getTime() and clearWorld(s.vTerminalPos,rad) and stillFree(b,s) then
            if allocate(r,b,s,mode,rad,plan) then return end
            retryAt[key]=timer.getTime()+60
            plan.failed[s.Term_Index]=true
            attempts=attempts+1
            if attempts>=3 then return end
        end
    end
end
local function refreshRamp(now,refresh)
    local waiting={}
    for _,r in pairs(records) do
        if r.status=='parked' then
            checkModel(r)
            local m=models[proxyName(r)]
            if m and not friendly(r.base) then removeDisplay(m)
            elseif m and m.recheck then
                local ok,clear=pcall(function()
                    local u=AS_NATIVE_IDENTITY.resolve(Unit,proxyName(r),m.unitId)
                    if not u then return false end
                    local q=u:getPoint()
                    return not u:inAir() and distance(m.pos,q)<=16 and clearWorld(q,m.rad,proxyName(r))
                end)
                if ok and clear then m.recheck=nil else removeDisplay(m) end
            end
            if refresh and r.status=='parked' and not m then waiting[#waiting+1]=r end
        end
    end
    if #waiting==0 then return end
    table.sort(waiting,function(a,b)
        local x,y=radius(a.type),radius(b.type)
        if x==y then return a.id<b.id end
        return x>y
    end)
    rampCache={}
    for _,r in ipairs(waiting) do
        local ok,err=pcall(park,r)
        if not ok then
            rampCache[r.base]=false
            env.warning('Antistasi parking skipped '..r.id..' '..tostring(err))
        end
    end
end
local function restoreRamp()
    for _,r in pairs(records) do
        models[proxyName(r)]=nil
        local group=Group.getByName(proxyName(r)..'-GROUP')
        if exists(group) then AS_TRACE.method("crossfire:26830 destroy",group,"destroy") end
        if r.status=='parked' then r.stand,r.display=nil,'Reserve' end


    end
end
function A.placePurchase(o,base)
    local n=1
    while records[string.format('AS-%03d',n)] do n=n+1 end
    local id=string.format('AS-%03d',n)
    local r={id=id,type=o.sku,base=base,status='parked',owner='Blue',purchase=o.id,available=true}
    if not friendly(base) then return nil end
    r.display='Reserve'
    records[id]=r
    types[r.type]=true
    dirty=true
    return r
end
local refused={}
local function deny(u,reason)
    local id,name,now=u:getID(),u:getPlayerName(),timer.getTime()
    local last=refused[id]
    if last and last.name==name and now-last.time<1 then return end
    local show=not last or last.name~=name or now-last.shown>=10
    refused[id]={name=name,time=now,shown=show and now or last.shown}
    local msg='Fleet | Spawn refused. '..reason
    if show then trigger.action.outTextForUnit(id,msg,10) end
    local ok,moved=pcall(function()
        if not net or not net.force_player_slot then return false end
        local match
        for _,pid in pairs(net.get_player_list()) do
            local p=net.get_player_info(pid)
            if p and p.name==name and p.side==blue then
                if match then return false end
                match=pid
            end
        end
        if not match or not exists(u) or u:getPlayerName()~=name then return false end
        if show and net.send_chat_to then pcall(net.send_chat_to,msg,match) end
        return net.force_player_slot(match,0,'')
    end)
    if ok and moved then return end
    -- Do not destroy an occupied player unit when spectator transfer fails.
    if show and exists(u) then
        trigger.action.outTextForUnit(id,msg..' Select Spectators now. Automatic removal unavailable.',10)
        if env.warning then env.warning('Fleet could not move refused pilot to spectators') end
    end
end
local function priority(r)
    local o=r.purchase and A.state.orders[r.purchase]
    return (o and o.status=='awaiting_ferry' and '0' or '1')..(models[proxyName(r)] and '0' or '1')..r.id
end
local function claim(u,preferred,fromEvent)
    if not exists(u) or not u.getPlayerName or u:getCoalition()~=blue or not u:getPlayerName() then return end
    local category=u:getDesc().category
    if category~=Unit.Category.AIRPLANE and category~=Unit.Category.HELICOPTER then return end
    local id=u:getID()
    if active[id] then
        if A.attachCommander then pcall(A.attachCommander,u) end
        return
    end
    if fromEvent and (A.startFailed or not ready or (not A.sessionOnly and not PersistenceManager.enabled)) then return end
    if A.startFailed then return deny(u,'startup failed. Read the campaign message or use the standalone mission.') end
    if not ready then return end
    if not A.sessionOnly and not PersistenceManager.enabled then return deny(u,'campaign unavailable') end
    local b=nearby(u)
    local t=u:getTypeName()
    local pick
    if b then
        for _,r in pairs(records) do
            if r.type==t and r.base==b:getName() and r.status=='parked' then
                checkModel(r)
                if r.status=='parked' and (r==preferred or not pick or (pick~=preferred and priority(r)<priority(pick))) then pick=r end
            end
        end
    end
    -- Resolve genuine stock denials from the regular fleet poll, never the birth callback.
    if fromEvent and not pick then return end
    if not b then return deny(u,'choose a cold start at a friendly fleet airfield') end
    if not pick then return deny(u,'no available '..t..' at '..b:getName()..'. Check F10 Other > Commander > Shared fleet.') end
    refused[id]=nil
    local r=pick
    change(r,'reserved')
    local name=proxyName(r)
    local model=models[name]
    if model then removeDisplay(model) end
    r.stand,r.display,r.pilot=nil,nil,u:getPlayerName()
    active[id]={r=r,unitName=u:getName(),unitId=id}
    change(r,'occupied')
    if A.attachCommander then
        local ok,err=pcall(A.attachCommander,u)
        if not ok then env.error('Commander menu '..tostring(err)) end
    end
    if A.bindCargo then A.bindCargo(id,u,r) end
    notify(r.pilot..' checked out '..r.id..' at '..r.base)
end
local function activeUnit(f) return AS_NATIVE_IDENTITY.resolve(Unit,f.unitName,f.unitId) end
local function sample(f,now)
    local u,r=activeUnit(f),f.r
    if not exists(u) or u:getLife()<=0 then return false end
    if u:inAir() then
        r.hasFlown=true
        f.lift=f.lift or now

    else f.lift=nil end
    r.fuel=math.floor(u:getFuel()*100+0.5)
    r.health=math.floor(100*u:getLife()/math.max(1,u:getLife0())+0.5)
    local v=u:getVelocity()
    local b
    if not u:inAir() and v.x^2+v.z^2<0.25 then b=nearby(u) end
    local stand
    if b then
        for _,s in pairs(AS_TRACE.method("crossfire:26941 getParking",b,"getParking",false) or {}) do
            if s.Term_Type~=16 and distance(s.vTerminalPos,u:getPoint())<=25^2 then stand=s.Term_Index break end
        end
    end
    if not stand or f.stand~=stand or f.base~=b:getName() then
        f.since,f.safe,f.stand,f.base=now,nil,stand,b and b:getName()
    end
    if stand and not f.safe and now-f.since>=A.config.fleet.return_seconds then
        f.safe=f.base
        trigger.action.outTextForUnit(u:getID(),r.id..' parked at '..f.safe..'. Safe to leave slot.',12)
    end
    local status=u:inAir() and 'airborne' or (f.safe and 'ready to return' or 'occupied')
    if status~=r.status then change(r,status) end
    return true
end
local function release(id)
    local f=active[id]
    local r=f.r
    local u=activeUnit(f)
    if u and u:getPlayerName() then f.left=nil;return end
    if A.recordCargo then A.recordCargo(id,r) ctld.users[id]=nil end
    active[id]=nil
    if f.safe and friendly(f.safe) and (not u or u:getLife()>0) then
        if u then AS_TRACE.method('fleet release destroy',u,'destroy') end
        if activeUnit(f) then change(r,'held','Previous unit still present') return end
        r.base,r.stand,r.pilot=f.safe,f.stand,nil
        change(r,'parked')

        local o=r.purchase and A.state.orders[r.purchase]
        if o and o.status=='awaiting_ferry' then
            if r.base==blue_airbase.airbase_name and r.hasFlown then
                o.status='delivered'

                o.reason=r.id..' returned to HQ at '..r.base
            else o.reason=r.id..' at '..r.base..' | ferry to HQ' end
        end
        notify(r.id..' returned to '..r.base)
    else
        lost(r,'left without confirmed parking')
        if u then AS_TRACE.method("fleet lost release",u,"destroy") end
    end
end
local E=world.event
local function event(e)
    local u=e.initiator
    if not u then return end
    if e.id==E.S_EVENT_BIRTH or e.id==E.S_EVENT_PLAYER_ENTER_UNIT then
        if u.getName and (u:getName() or ''):match('^AS%-PARK%-') then return end
        local ok,preferred=pcall(clearArrival,u)
        if not ok then env.warning('Ramp cleanup pending '..tostring(preferred)) end
        return claim(u,ok and preferred or nil,true)
    end
    local death=e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_UNIT_LOST or e.id==E.S_EVENT_EJECTION
    if not death and e.id~=E.S_EVENT_PLAYER_LEAVE_UNIT and e.id~=E.S_EVENT_TAKEOFF then return end
    if death and u.getName then
        local m=models[u:getName()]
        if m and u.getID and u:getID()==m.unitId then models[proxyName(m.r)]=nil lost(m.r,'parked aircraft destroyed') return end
    end
    if not u.getID then return end
    local id=u:getID()
    local f=active[id]
    if not f or not u.getName or u:getName()~=f.unitName then return end
    if death then active[id]=nil lost(f.r,'aircraft loss or ejection')
    elseif e.id==E.S_EVENT_TAKEOFF then f.r.hasFlown=true f.safe,f.stand=nil,nil change(f.r,'airborne')
    else
        if exists(u) then sample(f,timer.getTime()) end
        f.left=timer.getTime()
    end
end
-- BEGIN AS31L FLEET AVAILABILITY
-- Called after the fleet tick has reconciled availability. Read-only: never
-- change warehouse counts, checkout permissions, player slots or saved data.
local function makeFleetAvailability(recordsProvider)
    local seen,nextPoll={},0
    local function messages()
        local byBase={}
        for _,r in pairs(recordsProvider() or {}) do
            if r.status=='parked' and r.available==true and type(r.base)=='string' and type(r.type)=='string' then
                local b=byBase[r.base] or {};byBase[r.base]=b
                b[r.type]=(b[r.type] or 0)+1
            end
        end
        local bases,lines={},{}
        for b in pairs(byBase) do bases[#bases+1]=b end
        table.sort(bases)
        for _,b in ipairs(bases) do
            local types={}
            for t in pairs(byBase[b]) do types[#types+1]=t end
            table.sort(types)
            local line='Fleet | '..b..': '
            for _,t in ipairs(types) do
                local entry=t..' x'..byBase[b][t]
                if #line+#entry+2>180 then
                    lines[#lines+1]=line
                    line='Fleet | '..b..': '
                end
                if line:sub(-2)~=': ' then line=line..', ' end
                line=line..entry
            end
            lines[#lines+1]=line
        end
        if #lines==0 then lines[1]='Fleet | No aircraft currently available. Wait for a return or delivery.' end
        table.insert(lines,1,'Fleet | Available BLUE aircraft (shared stock):')
        lines[#lines+1]='Fleet | Choose BLUE, matching airfield and aircraft, cold start. Updates stop once you select a slot.'
        return lines,table.concat(lines,'\n')
    end
    local function waiting(p)
        if type(p)~='table' then return false end
        if p.side==0 then return true end
        if p.side~=2 then return false end
        local slot=p.slot
        if slot==nil or slot=='' or slot==0 or slot=='0' then return true end
        return type(slot)=='string' and slot:lower():match('^observer')~=nil
    end
    return function(now)
        if now<nextPoll then return end
        nextPoll=now+4
        if not net or not net.get_player_list or not net.get_player_info or not net.send_chat_to then return end
        local ok,ids=AS_TRACE.pcall('fleet availability player list',net.get_player_list)
        if not ok or type(ids)~='table' then nextPoll=now+30 return end
        local present,lines,signature={}
        for _,pid in pairs(ids) do
            if type(pid)=='number' then
                present[pid]=true
                local got,p=AS_TRACE.pcall('fleet availability player info id='..pid,net.get_player_info,pid)
                if got and type(p)=='table' then
                    if waiting(p) then
                        local last=seen[pid]
                        if not last or last.name~=p.name then last={name=p.name};seen[pid]=last end
                        if not lines then lines,signature=messages() end
                        local due=not last.at or now-last.at>=45 or (last.signature~=signature and now-last.at>=8)
                        if due and now>=(last.retry or 0) then
                            local sent=true
                            for _,line in ipairs(lines) do
                                local good,result=AS_TRACE.pcall('fleet availability chat id='..pid,net.send_chat_to,line,pid)
                                if not good or result==false then sent=false break end
                            end
                            if sent then last.at,last.signature,last.retry=now,signature,nil
                            else last.retry=now+30 end
                        end
                    else seen[pid]=nil end
                end
            end
        end
        for pid in pairs(seen) do if not present[pid] then seen[pid]=nil end end
    end
end
-- END AS31L FLEET AVAILABILITY

local fleetAvailability=makeFleetAvailability(function() return records end)
local lastSync=-30
local function tick(now)
    cleanPending()
    for id,v in pairs(refused) do if now-v.time>12 then refused[id]=nil end end
    for _,u in pairs(coalition.getPlayers(blue) or {}) do claim(u) end
    for id,f in pairs(active) do
        local u=activeUnit(f)
        if not u then
            if f.left then release(id) else active[id]=nil lost(f.r,'unit disappeared') end
        elseif not sample(f,now) then active[id]=nil lost(f.r,'destroyed')
        elseif u:getPlayerName() then f.left=nil
        else
            f.left=f.left or now
            if now-f.left>=3 then release(id) end
        end
    end
    refreshRamp(now,dirty or now-lastSync>=15)
    for _,r in pairs(records) do
        local available=r.status=='parked' and friendly(r.base)~=nil
        if r.available~=available then r.available=available dirty=true end
    end
    if dirty or now-lastSync>=15 then
        local ok,err=pcall(sync)
        if not ok then env.error('Fleet stock '..tostring(err)) end
        lastSync=now
    end
    if dirty then A.savePending=true dirty=false end
    if not A.saveFailed then A.flush() end
    if A.ready and not A.startFailed and not MISSION_ENDED then
        AS_TRACE.pcall("fleet availability refresh",fleetAvailability,now)
    end
end
function A.startFleet(restored)
    for _,z in ipairs(zones) do
        if z.zone_type==ZoneTypes.AIRBASE and z.airbase_name then airfields[z.airbase_name]=z end
    end
    if not restored then
        local list={}
        for t in pairs(A.config.starting_aircraft) do list[#list+1]=t end
        table.sort(list)
        local n=0
        for _,t in ipairs(list) do
            for i=1,A.config.starting_aircraft[t] do
                n=n+1
                local id=string.format('AS-%03d',n)
                records[id]={id=id,type=t,base=blue_airbase.airbase_name,status='parked',owner='Blue'}
            end
        end
        A.state.fleet=records
    else
        records=A.state.fleet
        for _,r in pairs(records) do
            if r.status~='parked' and r.status~='lost' and r.status~='held' then
                change(r,'held','Interrupted sortie')
                local o=r.purchase and A.state.orders[r.purchase]
                if o and o.status=='awaiting_ferry' then o.status='held' o.reason=r.id..' interrupted' end
            end
            r.pilot=nil
        end
    end
    for _,t in ipairs(A.spawnTypes or {}) do types[t]=true end
    for t in pairs(A.config.aircraft_prices or {}) do types[t]=true end
    for t in pairs(A.config.starting_aircraft) do types[t]=true end
    for _,r in pairs(records) do types[r.type]=true r.display=nil end
    A.config.fleet.show_parked=true
    local ok,err=pcall(restoreRamp)
    if not ok then env.warning('Antistasi ramp cleanup '..tostring(err)) end
    ready,dirty=true,true
    sync()
    missionCommands.addCommandForCoalition(blue,'Shared fleet',nil,function()
        local lines={}
        for _,r in pairs(records) do
            local status=r.status
            if status=='parked' then status=friendly(r.base) and (r.display or 'Reserve') or 'inaccessible' end
            lines[#lines+1]=r.id..'  '..r.type..'  '..r.base..'  '..status
        end
        table.sort(lines)
        trigger.action.outTextForCoalition(blue,table.concat(lines,'\n'),20)
    end)
    AS_TRACE.schedule("crossfire:27083",function(_,now)
        local ok,err=pcall(tick,now)
        if not ok then env.error('Fleet tick '..tostring(err)) end
        return now+2
    end,{},timer.getTime()+1)
end
AS_TRACE.event("crossfire:27089",{onEvent=function(_,e)
    local ok,err=pcall(event,e)
    if not ok then env.error('Fleet event '..tostring(err)) end
end})
end

Anti.spawnTypes={"A-10A","A-10C","A-10C_2","A-20G","A-29B","A-4E-C","A-50","A6E","AH-1W","AH-64A","AH-64D","AH-64D_BLK_II","AJS37","AV8BNA","An-26B","An-30M","B-1B","B-52H","Bf-109K-4","C-101CC","C-101EB","C-130","C-130J-30","C-17A","CH-47D","CH-47Fbl1","CH-53E","CHAP_TigerUHT","Christen Eagle II","E-2C","E-3A","F-100D","F-117A","F-14A","F-14A-135-GR","F-14A-135-GR-Early","F-14A-95-GR","F-14B","F-14BU","F-15C","F-15E","F-15ESE","F-16A","F-16A MLU","F-16C bl.50","F-16C bl.52d","F-16C_50","F-4E","F-4E-45MC","F-5E","F-5E-3","F-5E-3_FC","F-86F Sabre","F-86F_FC","F/A-18A","F/A-18C","F4U-1D","F4U-1D_CW","FA-18C_hornet","FW-190A8","FW-190D9","Falcon_Gyrocopter","H-6J","Hawk","Hercules","I-16","IL-76MD","IL-78M","J-11A","JF-17","KC-135","KC130","KC135MPRS","KJ-2000","Ka-27","Ka-50","Ka-50_3","L-39C","L-39ZA","La-7","M-2000C","MB-339A","MB-339APAN","MQ-9 Reaper","Mi-24P","Mi-24V","Mi-26","Mi-28N","Mi-8MT","MiG-15bis","MiG-15bis_FC","MiG-19P","MiG-21Bis","MiG-23MLD","MiG-25PD","MiG-25RBT","MiG-27K","MiG-29 Fulcrum","MiG-29A","MiG-29G","MiG-29S","MiG-31","Mirage 2000-5","Mirage-F1AD","Mirage-F1AZ","Mirage-F1B","Mirage-F1BD","Mirage-F1BE","Mirage-F1BQ","Mirage-F1C","Mirage-F1C-200","Mirage-F1CE","Mirage-F1CG","Mirage-F1CH","Mirage-F1CJ","Mirage-F1CK","Mirage-F1CR","Mirage-F1CT","Mirage-F1CZ","Mirage-F1DDA","Mirage-F1ED","Mirage-F1EDA","Mirage-F1EE","Mirage-F1EH","Mirage-F1EQ","Mirage-F1JA","Mirage-F1M-CE","Mirage-F1M-EE","MosquitoFBMkVI","OH-58D","OH58D","OV-10A","P-47D-30","P-47D-30bl1","P-47D-40","P-51D","P-51D-30-NA","QF-4E","RQ-1A Predator","S-3B","S-3B Tanker","SA342L","SA342M","SA342Minigun","SA342Mistral","SH-3W","SH-60B","SpitfireLFMkIX","SpitfireLFMkIXCW","Su-17M4","Su-24M","Su-24MR","Su-25","Su-25T","Su-25TM","Su-27","Su-30","Su-33","Su-34","T-45","TF-51D","Tornado GR4","Tornado IDS","Tu-142","Tu-160","Tu-22M3","Tu-95MS","UH-1H","UH-60A","UH-60L","WingLoong-I","Yak-40","Yak-52"}
