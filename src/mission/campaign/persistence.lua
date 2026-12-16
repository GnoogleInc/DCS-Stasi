Anti.quick=true
do
local A=Anti
local key='AntistasiSyria23'
local function copy(x,seen)
    local t=type(x)
    if t=='number' then if x==x and math.abs(x)<math.huge then return x end return end
    if t=='string' or t=='boolean' then return x end
    if t~='table' or seen[x] then return end
    seen[x]=true
    local r={}
    for k,v in pairs(x) do
        if type(k)=='number' or type(k)=='string' then r[k]=copy(v,seen) end
    end
    seen[x]=nil
    return r
end
local links={'linked_groups','linked_statics','linked_farp','linked_ammo_depot','linked_comms_tower'}
local function capture()
    assert(A.ready,'Campaign is still starting')
    local pm=PersistenceManager
    local previous,enabled=pm.data,pm.enabled
    pm.enabled=true
    local ok,err=pcall(pm.fetchState,pm)
    local d=pm.data
    pm.data,pm.enabled=previous,enabled
    if not ok then error(err) end
    for _,z in ipairs(zones) do
        local row=assert(d.zones[z.name])
        for _,k in ipairs(links) do row[k]=z[k] end
    end
    d.ctldSeq=ctld.nextGroupId
    d.nativeVersion=1
    d.revision=(A.nativeRevision or 0)+1
    d.xp=ExperienceManager and ExperienceManager.user_data
    d.settings=A.config
    local out=copy(d,{})
    assert(out.antistasi and out.antistasi.fleet and out.zones[out.antistasi.hq],'Incomplete campaign')
    return out
end
-- Recovery journal for hosted games. Native saves remain independent.
local function quote(s)
    return '"'..s:gsub('[%z\1-\31\\"]',function(c)
        if c=='"' or c=='\\' then return '\\'..c end
        return string.format('\\u%04x',c:byte())
    end)..'"'
end
local function encode(x)
    local t=type(x)
    if t=='string' then return quote(x) end
    if t=='boolean' then return tostring(x) end
    if t=='number' then return (string.format('%.17g',x):gsub(',','.')) end
    assert(t=='table','bad value')
    local n,last,array=0,0,true
    for k in pairs(x) do
        n=n+1
        if type(k)~='number' or k<1 or k%1~=0 then array=false
        else last=math.max(last,k) end
    end
    local list={}
    if array and n>0 and last==n then
        for i=1,n do list[i]=encode(x[i]) end
        return '['..table.concat(list,',')..']'
    end
    for k,v in pairs(x) do list[#list+1]=quote(tostring(k))..':'..encode(v) end
    return '{'..table.concat(list,',')..'}'
end
local function compact(inv)
    if not inv then return end
    for k,items in pairs(inv) do
        if type(items)=='table' then
            for id,n in pairs(items) do if n==0 then items[id]=nil end end
        end
    end
end
-- Read-only projection for the local dashboard. Orders use the same ledger as F10.
local marketJSON,marketSource
local bridgeSession,revision,mapAt,mapJson=nil,0,-100,nil
local placementAt,placementRows=-100,nil
function A.commanderLive(session)
    if MISSION_ENDED or type(session)~='string' or not session:match('^%x+$') then return '' end
    if not A.ready or A.startFailed then
        local msg=A.startFailed and 'Campaign startup failed. Check dcs.log.' or (A.loadingStage or 'Waiting for unpause')
        return encode({bridge=30,antistasi={campaign=session},loading=true,status=msg,missionTime=math.floor(timer.getTime())})
    end
    bridgeSession=session
    local now=timer.getTime()
    local s=A.state
    local data={campaign=session}
    for _,key in ipairs({'cash','hq','orders','fleet','parts','earned','depots','recovered','moving','treasury','income','haulers','commandVersion'}) do
        data[key]=s[key]
    end
    local sites={}
    for _,z in ipairs(zones) do
        local shape=z.zone
        local p=shape and shape.point
        local vertices={}
        for _,v in ipairs(shape and shape.vertices or {}) do
            if type(v.x)=='number' and type(v.z)=='number' then vertices[#vertices+1]={x=v.x,z=v.z} end
        end
        sites[z.name]={side=z.side,zone_type=z.zone_type,level=z.level,airbase_name=z.airbase_name,
            map_point=p and {x=p.x,z=p.z},shape=shape and shape.type,radius=shape and shape.radius,
            vertices=#vertices>0 and vertices or nil}
    end
    local assets={}
    for _,a in ipairs(ctld.placed_assets or {}) do
        if a.coalition==coalition.side.BLUE then
            local row={asset_name=a.asset_name,type=a.type,unit_name=a.unit_name,group_name=a.group_name,coalition=a.coalition}
            local ok,pos=pcall(function()
                local obj=(a.unit_name and Unit.getByName(a.unit_name)) or (a.unit_name and StaticObject.getByName(a.unit_name))
                if obj and obj:isExist() then return obj:getPoint() end
            end)
            if ok and pos and type(pos.x)=='number' and type(pos.z)=='number' then row.x,row.z=pos.x,pos.z end
            assets[#assets+1]=row
        end
    end
    if now-placementAt>=60 then
        local ok,rows=AS_TRACE.pcall('bridge native placement map',A.exportAirbaseMap)
        if ok and type(rows)=='table' then placementRows=rows end
        placementAt=now
    end
    if now-mapAt>=12 then
        local ok,rows=AS_TRACE.pcall("bridge liveMap",A.liveMap)
        if ok and type(rows)=='table' then
            local good,v=pcall(function() return next(rows) and encode(copy(rows,{})) or '[]' end)
            mapJson=good and v or 'null'
        else mapJson='null' end
        mapAt=now
    end
    revision=revision+1
    local payload=encode(copy({bridge=30,antistasi=data,revision=revision,scenario={red_airbase=scenario.red_airbase},
        zones=sites,placed_assets=assets,placementMap=placementRows,placementAge=math.floor(now-placementAt),missionTime=math.floor(now),journal=A.journalStatus,feedAge=math.floor(now-mapAt),
        groundStreaming=AS_GROUND_STREAM and AS_GROUND_STREAM.summary(),
        economy=A.config and {catalog=A.config.catalog,aircraft_prices=A.config.aircraft_prices,export_prices=A.config.export_prices or {},cash_reserve=A.config.cash_reserve or 0}},{}))
    return payload:sub(1,-2)..',"units":'..(mapJson or 'null')..'}'
end
-- The direct bridge and the live campaign share one Lua state.
function A.commanderMarketJSON()
    if not A.ready then return nil end
    local goods=A.market()
    if not marketJSON or marketSource~=goods then marketJSON=encode(goods);marketSource=goods end
    return marketJSON
end
local reportAt=0
function A.health(now)
    if now<reportAt or not A.ready then return end
    reportAt=now+12
    local s=A.state
    local count=0
    for _,r in pairs(s.fleet or {}) do if r.display=='On ramp' and r.status=='parked' then count=count+1 end end
    env.info(string.format('AS30LIVE|%d|%d|%d|%d',math.floor(now),s.cash,s.income.sites,count))
end

local accepted={freight=true,purchase=true,move=true,haul=true,hold=true,resume=true,recall=true,label=true,stop_route=true,export=true,cancel_export=true}
function A.commanderOrder(session,id,wire)
    if not A.ready or MISSION_ENDED or session~=bridgeSession or type(id)~='string' or #id~=32 or not id:match('^%x+$') then return 'stale' end
    local s=A.state
    if s.orders[id] then return 'recorded' end
    if type(wire)~='string' or #wire>16000 then return 'invalid' end
    local fields={action=true,sku=true,quantity=true,target=true,origin=true,truck=true,job=true,roundTrip=true,repeatRoute=true,targetStock=true,keepStock=true,label=true,basket=true,transport=true}
    local q,consumed={},0
    for name,hex in wire:gmatch('(%a+)=([0-9a-f]*);') do
        if not fields[name] or q[name]~=nil or #hex%2~=0 then return 'invalid' end
        consumed=consumed+#name+#hex+2
        q[name]=hex:gsub('..',function(n) return string.char(tonumber(n,16)) end)
    end
    if consumed~=#wire then return 'invalid' end
    q.quantity=tonumber(q.quantity)
    q.roundTrip=q.roundTrip=='true'
    q.repeatRoute=q.repeatRoute=='true'
    q.targetStock=tonumber(q.targetStock)
    q.keepStock=tonumber(q.keepStock)
    local n=q.quantity
    if not q.sku or not n or n<0 or (n>(q.action=='freight' and 40000 or 100)) or n~=math.floor(n) or (q.action and not accepted[q.action]) then return 'invalid' end
    local o={id=id,sku=q.sku,quantity=n,status='rejected',source='web'}
    s.orders[id]=o
    local ok,err=pcall(A.runOrder,o,q,true)
    if not ok then
        o.reason='Could not finish order. Check campaign status.'
        env.warning('Commander request '..id..' '..tostring(err))
    end
    return 'recorded'
end

local function journal(now)
    local d=capture()
    d.crashVersion=25
    d.xp=nil
    d.elapsed=math.floor(now)
    for _,z in pairs(d.zones) do
        z.linked_groups,z.linked_statics,z.map_point=nil,nil,nil
        -- Crash recovery regenerates garrisons from survivor counts; native saves retain exact dormant templates.
        z.streamGround,z.regularNames=nil,nil
        compact(z.farp_warehouse_inventory)
    end
    for _,w in pairs(d.warehouses) do compact(w) end
    for _,r in pairs(d.antistasi.fleet) do
        r.pilot=nil
        if r.status=='occupied' or r.status=='reserved' or r.status=='airborne' or r.status=='ready to return' then
            r.status,r.note='parked','Recovered after interruption'
        end
    end
    local data=encode(d):gsub('[%%\128-\255]',function(c) return string.format('%%%02X',c:byte()) end)
    assert(#data<8000000,'Checkpoint too large')
    local a,b=1,0
    for i=1,#data do
        a=(a+data:byte(i))%65521
        b=(b+a)%65521
    end
    local count=math.ceil(#data/720)
    local token=string.format('%d-%d-%d',d.elapsed,a,b)
    return {data=data,token=token,count=count,index=1}
end
function A.startJournal()
    if A.journalStarted then return end
    A.journalStarted=true
    local pending
    local start=timer.getTime()
    A.journalStatus='Crash log: first checkpoint due in 240 seconds, then every 5 minutes.'
    local function step(_,now)
        if not A.ready or MISSION_ENDED then return end
        if not pending then
            pending=AS_TRACE.call("recovery journal build",journal,now)
            pending.next=now+300
        end
        local p=pending
        for i=p.index,math.min(p.count,p.index+19) do
            env.info('AS25|'..p.token..'|'..i..'|'..p.count..'|'..p.data:sub((i-1)*720+1,i*720)..'|END',false)
            p.index=i+1
        end
        if p.index<=p.count then return now+0.15 end
        env.info('AS25|'..p.token..'|DONE|'..p.count..'|END',false)
        A.journalStatus='Crash log: checkpoint sent at mission minute '..math.floor((now-start)/60)..'. Keep dcs.log after a crash.'
        pending=nil
        return math.max(now+1,p.next)
    end
    AS_TRACE.schedule("crossfire:27388",function(_,now)
        local ok,n=pcall(step,nil,now)
        if ok then return n end
        pending=nil
        A.journalStatus='Crash checkpoint failed. Host: use Esc > Save Mission.'
        trigger.action.outText(A.journalStatus,20)
        env.error('Antistasi crash journal '..tostring(n))
        return now+300
    end,{},start+240)
end

function A.checkCheckpoint()
    if not A.registered then return A.saveStatus end
    local ok,d=pcall(capture)
    if not ok then
        env.error('Campaign check failed '..tostring(d))
        return 'Checkpoint check failed. Keep your previous file and check dcs.log.'
    end
    local busy=0
    for _,r in pairs(d.antistasi.fleet) do
        if r.status~='lost' and r.status~='parked' and r.status~='held' then busy=busy+1 end
    end
    return 'Campaign data prepared. No file written.\n'..(busy>0 and (busy..' aircraft still checked out. Park safely and leave slots before saving.\n') or '')..A.saveStatus
end
function A.nativeStart()
    A.registered=false
    A.sessionOnly=true
    A.config=A.sessionConfig
    local pm=PersistenceManager
    pm.enabled=false
    if not world.getPersistenceData or not world.setPersistenceHandler then
        A.saveStatus='Native save API unavailable. Session only.'
        return false
    end
    local saved=world.getPersistenceData(key)
    if saved~=nil then
        assert(type(saved)=='table' and saved.nativeVersion==1 and saved.antistasi and saved.antistasi.fleet and saved.zones and saved.zones[saved.antistasi.hq], 'Invalid checkpoint. Reopen the previous mission copy.')
        if saved.crashVersion==25 then
            assert(saved.scenario and saved.scenario.theater=='Syria' and saved.warehouses and saved.stats,'Incomplete crash recovery')
            trigger.action.outText('Recovering campaign checkpoint. Interrupted player flights return to their last base.',45)
        end
        pm.data=saved
        A.nativeRevision=saved.revision
        A.config=saved.settings or A.sessionConfig
        if saved.xp and ExperienceManager then ExperienceManager.user_data=saved.xp end
    end
    local ok,result=pcall(world.setPersistenceHandler,key,function()
        local success,d=pcall(capture)
        if success then A.nativeRevision=d.revision return d end
        env.error('Campaign checkpoint failed: '..tostring(d))
        A.saveStatus='Checkpoint failed. Keep your previous file.'
        pcall(trigger.action.outText,A.saveStatus,60)
        return {nativeVersion=-1}
    end)
    A.registered=ok and result~=false
    A.saveStatus=A.registered and 'Host: Esc > Save Mission. Host the saved copy to continue.' or 'Checkpoint registration failed. Session only.'
    return saved~=nil
end
function A.restoreNative()
    local pm=PersistenceManager
    pm.enabled=true
    local restore=pm.data.crashVersion==25 and pm.restoreJournal or pm.restoreState
    local ok,result=pcall(restore,pm)
    pm.enabled=false
    if not ok then error(result) end
    return result
end
end

do
local A=Anti
local mc=missionCommands
local blue=coalition.side.BLUE
local function keys(t)
    local r={}
    for k in pairs(t or {}) do r[#r+1]=k end
    table.sort(r)
    return r
end
local function places(air)
    local r={}
    for _,z in ipairs(zones) do
        if z.side==blue and (not air or (z.zone_type==ZoneTypes.AIRBASE and z.airbase_name)) then r[z.name]=true end
    end
    return keys(r)
end
local function submit(q)
    local s=A.state
    if q.origin and q.action~='haul' and q.origin~=s.hq then return 'HQ changed. Choose again.' end
    s.radioSeq=(s.radioSeq or 0)+1
    local id=string.format('F10-%06d',s.radioSeq)
    local o={id=id,sku=q.sku or '?',quantity=q.quantity or 1,status='rejected',radioSeq=s.radioSeq}
    s.orders[id]=o
    A.runOrder(o,q,true)
    return id..'  '..o.status..'  '..(o.reason or o.sku)..'  |  $'..s.cash
end
local function attach(gid)
    local root,version=nil,0
    local home
    local function say(msg) trigger.action.outTextForGroup(gid,msg,20) end
    local function show(title,list,page)
        page=page or 1
        if root then mc.removeItemForGroup(gid,root) end
        root=mc.addSubMenuForGroup(gid,'Commander')
        version=version+1
        local current=version
        local function add(label,fn)
            mc.addCommandForGroup(gid,label,root,function()
                if current~=version then return end
                local ok,err=pcall(fn)
                if not ok then env.error('Commander '..tostring(err)) say('Command failed. Check orders before retrying.') end
            end)
        end
        local first=(page-1)*6+1
        for i=first,math.min(first+5,#list) do add(list[i][1],list[i][2]) end
        if page>1 then add('Previous',function() show(title,list,page-1) end) end
        if first+5<#list then add('Next',function() show(title,list,page+1) end) end
        if title then add('Main menu',home) say(title..(#list==0 and ' | None available' or '')) end
        return add
    end
    local function menu(title,list)
        show(title,list)
    end
    local function choose(title,items,handler,label)
        local list={}
        for _,key in ipairs(items) do
            local k=key
            list[#list+1]={label and label(k) or tostring(k),function() handler(k) end}
        end
        menu(title,list)
    end
    local function confirm(text,q)
        menu(text,{{'Confirm '..text,function()
            home()
            say(submit(q))
        end}})
    end
    local function status()
        local s=A.state
        local lines={'HQ '..s.hq..' | $'..s.cash..' | Available $'..A.availableCash(),
            A.incomeText(),
            s.moving and 'HQ transfer in progress' or 'HQ operational',A.saveStatus,A.journalStatus}
        for _,k in ipairs(keys(s.parts)) do lines[#lines+1]=k..' x '..s.parts[k] end
        say(table.concat(lines,'\n'))
    end
    local function fleet()
        local totals={}
        for _,r in pairs(A.state.fleet) do
            local location=r.status
            if r.status=='parked' then location=r.available and (r.display or 'Reserve') or 'Inaccessible' end
            local label=r.base..' / '..r.type..' / '..location
            totals[label]=(totals[label] or 0)+1
        end
        local list={}
        for _,k in ipairs(keys(totals)) do list[#list+1]=totals[k]..' x '..k end
        say(table.concat(list,'\n'))
    end
    local function finance()
        local entries=A.state.treasury.entries
        local lines={'Balance $'..A.state.cash}
        for i=#entries,math.max(1,#entries-9),-1 do
            local e=entries[i]
            lines[#lines+1]=e.kind..' '..e.value..' | $'..e.balance
        end
        say(table.concat(lines,'\n'))
    end
    local function orders()
        local s=A.state
        local ids=keys(s.orders)
        table.sort(ids,function(a,b) return (s.orders[a].radioSeq or 0)>(s.orders[b].radioSeq or 0) end)
        choose('Order history',ids,function(id)
            local o=s.orders[id]
            say(id..' '..(o.sku or '')..' x '..(o.quantity or 1)..' | '..o.status..'\n'..(o.reason or '')..' '..(o.destination or o.target or ''))
            if o.action=='export' and not o.loaded and not o.released then
                confirm('Cancel '..id,{action='cancel_export',job=id})
            end
        end,function(id) local o=s.orders[id] return id..' '..(o.sku or '')..' '..o.status end)
    end
    local function cargo(export)
        local c=A.config
        local prices=export and c.export_prices or c.catalog
        choose(export and 'Export from HQ' or 'Order supplies for HQ',keys(prices),function(k)
            local item=c.catalog[k]
            local amounts={}
            for _,n in ipairs({1,2,5,10,20,50,100}) do if n*item.mass<=18000 then amounts[#amounts+1]=n end end
            local function label(n) return item.label..' x '..n..' $'..n*(export and prices[k] or item.price) end
            choose('Choose quantity',amounts,function(n)
                confirm(label(n),{sku=k,quantity=n,origin=A.state.hq,action=export and 'export' or nil})
            end,label)
        end,function(k) return c.catalog[k].label..' $'..(export and prices[k] or c.catalog[k].price) end)
    end
    local function field(move)
        local options={}
        for _,name in ipairs(places(true)) do
            if name~=A.state.hq and name~=scenario.red_airbase then options[#options+1]=name end
        end
        if #options==0 then say('Requires a second friendly airfield. Rayak is initially your only one.') return end
        choose(move and 'New HQ' or 'Aircraft collection base',options,function(name)
            local h=A.state.hq
            if move then confirm('Move HQ to '..name,{action='move',origin=h,target=name}) return end
            local prices=A.config.aircraft_prices
            local function label(k) return k..' $'..prices[k] end
            choose('Collect at '..name,keys(prices),function(k)
                confirm(label(k)..' at '..name,{action='purchase',origin=h,target=name,sku=k,quantity=1})
            end,label)
        end)
    end
    local function trucks()
        local rows=A.state.haulers
        choose('Registered trucks',keys(rows),function(id)
            local row=rows[id]
            local job=A.running[id]
            if job then
                local actions={}
                local function option(action,target)
                    actions[#actions+1]={action,function() confirm(action..' '..id,{action=action,job=job.id,truck=id,target=target}) end}
                end
                if job.repeatRoute then option('stop_route') end
                if job.status=='driving' then option('hold') end
                if job.status=='held' then option('resume',job.target) end
                if not job.returning and job.status~='waiting' then option('recall') end
                menu(id..' '..job.status,actions)
                return
            end
            if not row.base or not row.stopped then say('Stop at a friendly depot first.') return end
            local src=row.base
            local stock=A.state.depots[src] or {}
            local items={'empty'}
            for k,c in pairs(A.config.catalog) do if c.kind=='part' and (stock[c.item] or 0)>0 and c.mass<=4000 then items[#items+1]=k end end
            choose('Load at '..src,items,function(k)
                choose('Destination',places(false),function(dest)
                    if src==dest then say('Choose a different depot.') return end
                    local item=A.config.catalog[k]
                    local qty={}
                    if item then
                        for n=1,math.min(12,stock[item.item],math.floor(4000/item.mass)) do qty[#qty+1]=n end
                    else qty={0} end
                    choose('Load quantity',qty,function(n)
                        local modes={'One way','Round trip'}
                        if n>0 then modes[3]='Repeat to stock '..n end
                        choose('Trip type',modes,function(mode)
                            confirm(id..' '..k..' x '..n..' to '..dest,{action='haul',truck=id,origin=src,target=dest,sku=k,quantity=n,roundTrip=mode~=modes[1],repeatRoute=mode==modes[3],targetStock=n,keepStock=0})
                        end)
                    end)
                end)
            end)
        end,function(id) return id..' '..(rows[id].base or 'en route') end)
    end
    home=function()
        local add=show(nil,{})
        add('HQ and save status',status)
        add('Shared fleet',fleet)
        add('Orders',orders)
        add('Buy supplies',function() cargo(false) end)
        add('Buy aircraft',function() field(false) end)
        add('Trucks',trucks)
        add('Export',function() cargo(true) end)
        add('Move HQ',function() field(true) end)
        add('Treasury',finance)
        add('Check before saving',function() say(A.checkCheckpoint()) end)
    end
    home()
    say('Commander ready | Radio > F10 Other > Commander')
end
local attached={}
function A.attachCommander(u)
    local g=u:getGroup()
    if not g then return end
    local gid=g:getID()
    if attached[gid]==u:getID() then return end
    attach(gid)
    attached[gid]=u:getID()
end
end

