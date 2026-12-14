-- Catalogue-driven DCS warehouse entries; wire order supplied by host.
local depot={items=__ITEMS__,mass=__MASS__,ready=false,blocked=false,last=-100}
depot.candidates=__CANDIDATES__
function depot.parse(raw,carrier)
    if type(raw)~="string" or #raw>4096 or raw:find("[^%d:]") then return nil end
    local result,weight={},0
    for field in (raw..":"):gmatch("(.-):") do
        if field=="" or #field>7 or #result>=#depot.items then return nil end
        local n=tonumber(field)
        if not n or n>1000000 then return nil end
        result[#result+1]=n
        weight=weight+depot.mass[#result]*n
    end
    if #result~=#depot.items then return nil end
    if carrier and weight>(carrier=="C-130" and 18000 or carrier=="IL-76MD" and 40000 or 0) then return nil end
    return result
end
-- Only use resource identifiers advertised by this simulator installation.
-- Keep unsupported desired stock in the checkpoint, not as available stock.
function depot.initSupport(w)
    local map=assert(Warehouse.getResourceMap(),"native resource map unavailable")
    assert(type(map)=="table","invalid resource map")
    depot.support={}
    depot.managed={}
    depot.free={}
    depot.freeWarned={}
    local mask={}
    for i,item in ipairs(depot.items) do
        depot.managed[item]=true
        local ok,n=false,nil
        if map[item]~=nil then ok,n=pcall(function() return w:getItemCount(item) end) end
        depot.support[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n)
        mask[i]=depot.support[i] and "1" or "0"
    end
    depot.mask=table.concat(mask)
    -- Only resource-map categories and explicitly selected reusable pods.
    -- Never classify arbitrary loaded rocket/bomb containers as free.
    local function utility(item)
        if item:match('^weapons%.droptanks%.') or item:match('^weapons%.countermeasures%.') or item:match('^weapons%.shells%.') then return true end
        local name=item:match('^weapons%.containers%.(.+)
        if not name then return false end
        name=name:lower():gsub('[^%w]','')
        if name:find('rocket') or name:find('missile') or name:find('bomb') or name:find('gunpod') or name:find('cannon') or name:find('lau') or name:find('ub16') or name:find('ub32') then return false end
        local families={'anaaq','analq','anasq','anavq','analt','litening','sniper','atflir','tgp','targetingpod','ecmpod','reconpod','smokegenerator','smokepod','acmipod','tacpod','travelpod','l081','sps141','sorbtsiya','khibiny','sap518','sap14','l175','l005','fantasmagoria','fantasmagory','mercury','phimat','barracuda','damocles','talios','sapsan','elintpod','reccepod','reconnaissancepod','navigationpod','jammingpod','datalinkpod','trainingpod','instrumentationpod','cargopod','baggagepod','luggagepod','buddyrefuel','refuelingpod','refuelingadapter','emptyadapter','emptypylon','emptyrack','emptymount','emptypod','smoke','acmi','tacts','tarp','tars','atis','sppod'}
        for _,prefix in ipairs(families) do if name:sub(1,#prefix)==prefix then return true end end
        return false
    end
    for item in pairs(map) do
        if type(item)=='string' and not depot.managed[item] and utility(item) then depot.free[#depot.free+1]=item end
    end
    table.sort(depot.free)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse utilities "..debugSession.." "..#depot.free.." renewable resource types")
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.prepareWarehouse(w)
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local weapons=assert(inventory.weapon,"weapon category unavailable")
    assert(type(weapons)=="table","invalid weapon category")
    -- Unpriced inherited expendables must not bypass finite campaign stock.
    for item in pairs(weapons) do
        if type(item)=="string" and not depot.managed[item] and
            (item:match("^weapons%.missiles%.") or item:match("^weapons%.bombs%.") or item:match("^weapons%.nurs%.")) then
            local count=w:getItemCount(item)
            if count>0 then
                w:setItem(item,0)
                assert(w:getItemCount(item)==0,"unpriced ammo reset failed "..item)
            end
        end
    end
end
function depot.service(w)
    -- Renewable reserve, not the native global unlimited-munitions flag.
    for _,item in ipairs(depot.free or {}) do
        local ok=pcall(function()
            local n=w:getItemCount(item)
            local target=(item:match('^weapons%.shells%.') or item:match('^weapons%.countermeasures%.')) and 100000 or 1000
            if type(n)=="number" and n>=0 and n<target then
                w:setItem(item,target)
                assert(w:getItemCount(item)==target,"servicing read-back mismatch")
            end
        end)
        if not ok and not depot.freeWarned[item] then
            depot.freeWarned[item]=true
            warn("free servicing unavailable "..item)
        end
    end
end
function depot.serviceAll(now)
    if now<(depot.nextUtilitySweep or 0) then return end
    depot.nextUtilitySweep=now+2
    if not depot.utilityBases or now>=(depot.nextUtilityRefresh or 0) then
        -- Preserve the cursor so large maps do not starve later warehouses.
        depot.nextUtilityRefresh=now+300
        local ok,list=pcall(world.getAirbases)
        if ok and type(list)=="table" then depot.utilityBases=list;depot.utilityIndex=depot.utilityIndex or 0 end
    end
    local bases=depot.utilityBases
    if not bases or #bases==0 then return end
    for _=1,math.min(1,#bases) do
        depot.utilityIndex=(depot.utilityIndex or 0)%#bases+1
        local base=bases[depot.utilityIndex]
        pcall(function()
            local w=base:getWarehouse()
            if w then depot.service(w) end
        end)
    end
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            depot.prepareWarehouse(w)
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        if now>=(depot.nextService or 0) then
            depot.service(w);depot.nextService=now+60
        end
        -- The headquarters is serviced immediately. The theatre-wide
        -- utility sweep must not delay verified initial slot publication.
        if depot.startupPublished then depot.serviceAll(now) end
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if ok then depot.syncSecondary(now) end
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
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- Captured friendly airfields retain independent native ammunition balances.
depot.secondary={}
function depot.parseSnapshot(raw,captured)
    local main,tail=raw:match("^([^|]+)(.*)$")
    local supplies=main and depot.parse(main)
    if not supplies then return nil end
    local sites={}
    if tail~="" then
        if tail:sub(1,1)~="|" or tail:sub(-1)=="|" or tail:find("||",1,true) then return nil end
        for row in tail:gmatch("[^|]+") do
            local key,wire=row:match("^(%d+):(.+)$")
            local id=tonumber(key)
            local site=id and territoryCapture.byId[id]
            local stock=wire and depot.parse(wire)
            if not site or site.kind~="airbase" or not captured[id] or tostring(id)~=key or sites[id] or not stock then return nil end
            sites[id]={stock=stock,ready=false}
        end
    end
    return supplies,sites
end
function depot.snapshot()
    local parts={table.concat(depot.stock or depot.desired,":")}
    local ids={}
    for id,entry in pairs(depot.secondary) do
        if entry.stock then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do parts[#parts+1]=id..":"..table.concat(depot.secondary[id].stock,":") end
    return table.concat(parts,"|")
end
function depot.syncSecondary(now)
    for id in pairs(territoryCapture.captured) do
        local site=territoryCapture.byId[id]
        if site and site.kind=="airbase" then
            local entry=depot.secondary[id] or {}
            depot.secondary[id]=entry
            local ok,err=pcall(function()
                local b=assert(Airbase.getByName(garrison.airbases[id]),"airbase unavailable")
                assert(b:getCoalition()==BLUE,"not friendly")
                local w=assert(b:getWarehouse(),"warehouse unavailable")
                if not entry.ready then depot.prepareWarehouse(w) end
                if not entry.ready and entry.stock then
                    for i,n in ipairs(entry.stock) do
                        if depot.support[i] then
                            w:setItem(depot.items[i],n)
                            assert(w:getItemCount(depot.items[i])==n,"secondary restore mismatch")
                        end
                    end
                end
                local stock={}
                for i,item in ipairs(depot.items) do
                    if depot.support[i] then
                        local n=w:getItemCount(item)
                        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid secondary count")
                        stock[i]=n
                    else stock[i]=entry.stock and entry.stock[i] or 0 end
                end
                entry.stock=stock
                entry.ready=true
                if now>=(entry.nextService or 0) then
                    depot.service(w);entry.nextService=now+60
                end
                log("depot site "..debugSession.." "..id.." "..table.concat(stock,":").."|"..depot.mask)
            end)
            if not ok then
                log("depot site "..debugSession.." "..id.." blocked")
                if not entry.warned then warn("secondary warehouse "..id.." "..tostring(err));entry.warned=true end
            else entry.warned=nil end
        end
    end
end
) or item:match('^weapons%.pods%.(.+)
        if not name then return false end
        name=name:lower():gsub('[^%w]','')
        if name:find('rocket') or name:find('missile') or name:find('bomb') or name:find('gunpod') or name:find('cannon') or name:find('lau') or name:find('ub16') or name:find('ub32') then return false end
        local families={'anaaq','analq','anasq','anavq','analt','litening','sniper','atflir','tgp','targetingpod','ecmpod','reconpod','smokegenerator','smokepod','acmipod','tacpod','travelpod','l081','sps141','sorbtsiya'}
        for _,prefix in ipairs(families) do if name:sub(1,#prefix)==prefix then return true end end
        return false
    end
    for item in pairs(map) do
        if type(item)=='string' and not depot.managed[item] and utility(item) then depot.free[#depot.free+1]=item end
    end
    table.sort(depot.free)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.prepareWarehouse(w)
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local weapons=assert(inventory.weapon,"weapon category unavailable")
    assert(type(weapons)=="table","invalid weapon category")
    -- Unpriced inherited expendables must not bypass finite campaign stock.
    for item in pairs(weapons) do
        if type(item)=="string" and not depot.managed[item] and
            (item:match("^weapons%.missiles%.") or item:match("^weapons%.bombs%.") or item:match("^weapons%.nurs%.")) then
            local count=w:getItemCount(item)
            if count>0 then
                w:setItem(item,0)
                assert(w:getItemCount(item)==0,"unpriced ammo reset failed "..item)
            end
        end
    end
end
function depot.service(w)
    -- Renewable reserve, not the native global unlimited-munitions flag.
    for _,item in ipairs(depot.free or {}) do
        local ok=pcall(function()
            local n=w:getItemCount(item)
            local target=(item:match('^weapons%.shells%.') or item:match('^weapons%.countermeasures%.')) and 100000 or 1000
            if type(n)=="number" and n>=0 and n<target then
                w:setItem(item,target)
                assert(w:getItemCount(item)==target,"servicing read-back mismatch")
            end
        end)
        if not ok and not depot.freeWarned[item] then
            depot.freeWarned[item]=true
            warn("free servicing unavailable "..item)
        end
    end
end
function depot.serviceAll(now)
    if now<(depot.nextUtilitySweep or 0) then return end
    depot.nextUtilitySweep=now+2
    if not depot.utilityBases or now>=(depot.nextUtilityRefresh or 0) then
        -- Preserve the cursor so large maps do not starve later warehouses.
        depot.nextUtilityRefresh=now+300
        local ok,list=pcall(world.getAirbases)
        if ok and type(list)=="table" then depot.utilityBases=list;depot.utilityIndex=depot.utilityIndex or 0 end
    end
    local bases=depot.utilityBases
    if not bases or #bases==0 then return end
    for _=1,math.min(1,#bases) do
        depot.utilityIndex=(depot.utilityIndex or 0)%#bases+1
        local base=bases[depot.utilityIndex]
        pcall(function()
            local w=base:getWarehouse()
            if w then depot.service(w) end
        end)
    end
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            depot.prepareWarehouse(w)
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        if now>=(depot.nextService or 0) then
            depot.service(w);depot.nextService=now+60
        end
        -- The headquarters is serviced immediately. The theatre-wide
        -- utility sweep must not delay verified initial slot publication.
        if depot.startupPublished then depot.serviceAll(now) end
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if ok then depot.syncSecondary(now) end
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
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- Captured friendly airfields retain independent native ammunition balances.
depot.secondary={}
function depot.parseSnapshot(raw,captured)
    local main,tail=raw:match("^([^|]+)(.*)$")
    local supplies=main and depot.parse(main)
    if not supplies then return nil end
    local sites={}
    if tail~="" then
        if tail:sub(1,1)~="|" or tail:sub(-1)=="|" or tail:find("||",1,true) then return nil end
        for row in tail:gmatch("[^|]+") do
            local key,wire=row:match("^(%d+):(.+)$")
            local id=tonumber(key)
            local site=id and territoryCapture.byId[id]
            local stock=wire and depot.parse(wire)
            if not site or site.kind~="airbase" or not captured[id] or tostring(id)~=key or sites[id] or not stock then return nil end
            sites[id]={stock=stock,ready=false}
        end
    end
    return supplies,sites
end
function depot.snapshot()
    local parts={table.concat(depot.stock or depot.desired,":")}
    local ids={}
    for id,entry in pairs(depot.secondary) do
        if entry.stock then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do parts[#parts+1]=id..":"..table.concat(depot.secondary[id].stock,":") end
    return table.concat(parts,"|")
end
function depot.syncSecondary(now)
    for id in pairs(territoryCapture.captured) do
        local site=territoryCapture.byId[id]
        if site and site.kind=="airbase" then
            local entry=depot.secondary[id] or {}
            depot.secondary[id]=entry
            local ok,err=pcall(function()
                local b=assert(Airbase.getByName(garrison.airbases[id]),"airbase unavailable")
                assert(b:getCoalition()==BLUE,"not friendly")
                local w=assert(b:getWarehouse(),"warehouse unavailable")
                if not entry.ready then depot.prepareWarehouse(w) end
                if not entry.ready and entry.stock then
                    for i,n in ipairs(entry.stock) do
                        if depot.support[i] then
                            w:setItem(depot.items[i],n)
                            assert(w:getItemCount(depot.items[i])==n,"secondary restore mismatch")
                        end
                    end
                end
                local stock={}
                for i,item in ipairs(depot.items) do
                    if depot.support[i] then
                        local n=w:getItemCount(item)
                        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid secondary count")
                        stock[i]=n
                    else stock[i]=entry.stock and entry.stock[i] or 0 end
                end
                entry.stock=stock
                entry.ready=true
                if now>=(entry.nextService or 0) then
                    depot.service(w);entry.nextService=now+60
                end
                log("depot site "..debugSession.." "..id.." "..table.concat(stock,":").."|"..depot.mask)
            end)
            if not ok then
                log("depot site "..debugSession.." "..id.." blocked")
                if not entry.warned then warn("secondary warehouse "..id.." "..tostring(err));entry.warned=true end
            else entry.warned=nil end
        end
    end
end
) or item:match('^weapons%.adapters%.(.+)
        if not name then return false end
        name=name:lower():gsub('[^%w]','')
        if name:find('rocket') or name:find('missile') or name:find('bomb') or name:find('gunpod') or name:find('cannon') or name:find('lau') or name:find('ub16') or name:find('ub32') then return false end
        local families={'anaaq','analq','anasq','anavq','analt','litening','sniper','atflir','tgp','targetingpod','ecmpod','reconpod','smokegenerator','smokepod','acmipod','tacpod','travelpod','l081','sps141','sorbtsiya'}
        for _,prefix in ipairs(families) do if name:sub(1,#prefix)==prefix then return true end end
        return false
    end
    for item in pairs(map) do
        if type(item)=='string' and not depot.managed[item] and utility(item) then depot.free[#depot.free+1]=item end
    end
    table.sort(depot.free)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.prepareWarehouse(w)
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local weapons=assert(inventory.weapon,"weapon category unavailable")
    assert(type(weapons)=="table","invalid weapon category")
    -- Unpriced inherited expendables must not bypass finite campaign stock.
    for item in pairs(weapons) do
        if type(item)=="string" and not depot.managed[item] and
            (item:match("^weapons%.missiles%.") or item:match("^weapons%.bombs%.") or item:match("^weapons%.nurs%.")) then
            local count=w:getItemCount(item)
            if count>0 then
                w:setItem(item,0)
                assert(w:getItemCount(item)==0,"unpriced ammo reset failed "..item)
            end
        end
    end
end
function depot.service(w)
    -- Renewable reserve, not the native global unlimited-munitions flag.
    for _,item in ipairs(depot.free or {}) do
        local ok=pcall(function()
            local n=w:getItemCount(item)
            local target=(item:match('^weapons%.shells%.') or item:match('^weapons%.countermeasures%.')) and 100000 or 1000
            if type(n)=="number" and n>=0 and n<target then
                w:setItem(item,target)
                assert(w:getItemCount(item)==target,"servicing read-back mismatch")
            end
        end)
        if not ok and not depot.freeWarned[item] then
            depot.freeWarned[item]=true
            warn("free servicing unavailable "..item)
        end
    end
end
function depot.serviceAll(now)
    if now<(depot.nextUtilitySweep or 0) then return end
    depot.nextUtilitySweep=now+2
    if not depot.utilityBases or now>=(depot.nextUtilityRefresh or 0) then
        -- Preserve the cursor so large maps do not starve later warehouses.
        depot.nextUtilityRefresh=now+300
        local ok,list=pcall(world.getAirbases)
        if ok and type(list)=="table" then depot.utilityBases=list;depot.utilityIndex=depot.utilityIndex or 0 end
    end
    local bases=depot.utilityBases
    if not bases or #bases==0 then return end
    for _=1,math.min(1,#bases) do
        depot.utilityIndex=(depot.utilityIndex or 0)%#bases+1
        local base=bases[depot.utilityIndex]
        pcall(function()
            local w=base:getWarehouse()
            if w then depot.service(w) end
        end)
    end
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            depot.prepareWarehouse(w)
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        if now>=(depot.nextService or 0) then
            depot.service(w);depot.nextService=now+60
        end
        -- The headquarters is serviced immediately. The theatre-wide
        -- utility sweep must not delay verified initial slot publication.
        if depot.startupPublished then depot.serviceAll(now) end
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if ok then depot.syncSecondary(now) end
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
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- Captured friendly airfields retain independent native ammunition balances.
depot.secondary={}
function depot.parseSnapshot(raw,captured)
    local main,tail=raw:match("^([^|]+)(.*)$")
    local supplies=main and depot.parse(main)
    if not supplies then return nil end
    local sites={}
    if tail~="" then
        if tail:sub(1,1)~="|" or tail:sub(-1)=="|" or tail:find("||",1,true) then return nil end
        for row in tail:gmatch("[^|]+") do
            local key,wire=row:match("^(%d+):(.+)$")
            local id=tonumber(key)
            local site=id and territoryCapture.byId[id]
            local stock=wire and depot.parse(wire)
            if not site or site.kind~="airbase" or not captured[id] or tostring(id)~=key or sites[id] or not stock then return nil end
            sites[id]={stock=stock,ready=false}
        end
    end
    return supplies,sites
end
function depot.snapshot()
    local parts={table.concat(depot.stock or depot.desired,":")}
    local ids={}
    for id,entry in pairs(depot.secondary) do
        if entry.stock then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do parts[#parts+1]=id..":"..table.concat(depot.secondary[id].stock,":") end
    return table.concat(parts,"|")
end
function depot.syncSecondary(now)
    for id in pairs(territoryCapture.captured) do
        local site=territoryCapture.byId[id]
        if site and site.kind=="airbase" then
            local entry=depot.secondary[id] or {}
            depot.secondary[id]=entry
            local ok,err=pcall(function()
                local b=assert(Airbase.getByName(garrison.airbases[id]),"airbase unavailable")
                assert(b:getCoalition()==BLUE,"not friendly")
                local w=assert(b:getWarehouse(),"warehouse unavailable")
                if not entry.ready then depot.prepareWarehouse(w) end
                if not entry.ready and entry.stock then
                    for i,n in ipairs(entry.stock) do
                        if depot.support[i] then
                            w:setItem(depot.items[i],n)
                            assert(w:getItemCount(depot.items[i])==n,"secondary restore mismatch")
                        end
                    end
                end
                local stock={}
                for i,item in ipairs(depot.items) do
                    if depot.support[i] then
                        local n=w:getItemCount(item)
                        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid secondary count")
                        stock[i]=n
                    else stock[i]=entry.stock and entry.stock[i] or 0 end
                end
                entry.stock=stock
                entry.ready=true
                if now>=(entry.nextService or 0) then
                    depot.service(w);entry.nextService=now+60
                end
                log("depot site "..debugSession.." "..id.." "..table.concat(stock,":").."|"..depot.mask)
            end)
            if not ok then
                log("depot site "..debugSession.." "..id.." blocked")
                if not entry.warned then warn("secondary warehouse "..id.." "..tostring(err));entry.warned=true end
            else entry.warned=nil end
        end
    end
end
) or item:match('^weapons%.pylons%.(.+)
        if not name then return false end
        name=name:lower():gsub('[^%w]','')
        if name:find('rocket') or name:find('missile') or name:find('bomb') or name:find('gunpod') or name:find('cannon') or name:find('lau') or name:find('ub16') or name:find('ub32') then return false end
        local families={'anaaq','analq','anasq','anavq','analt','litening','sniper','atflir','tgp','targetingpod','ecmpod','reconpod','smokegenerator','smokepod','acmipod','tacpod','travelpod','l081','sps141','sorbtsiya'}
        for _,prefix in ipairs(families) do if name:sub(1,#prefix)==prefix then return true end end
        return false
    end
    for item in pairs(map) do
        if type(item)=='string' and not depot.managed[item] and utility(item) then depot.free[#depot.free+1]=item end
    end
    table.sort(depot.free)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.prepareWarehouse(w)
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local weapons=assert(inventory.weapon,"weapon category unavailable")
    assert(type(weapons)=="table","invalid weapon category")
    -- Unpriced inherited expendables must not bypass finite campaign stock.
    for item in pairs(weapons) do
        if type(item)=="string" and not depot.managed[item] and
            (item:match("^weapons%.missiles%.") or item:match("^weapons%.bombs%.") or item:match("^weapons%.nurs%.")) then
            local count=w:getItemCount(item)
            if count>0 then
                w:setItem(item,0)
                assert(w:getItemCount(item)==0,"unpriced ammo reset failed "..item)
            end
        end
    end
end
function depot.service(w)
    -- Renewable reserve, not the native global unlimited-munitions flag.
    for _,item in ipairs(depot.free or {}) do
        local ok=pcall(function()
            local n=w:getItemCount(item)
            local target=(item:match('^weapons%.shells%.') or item:match('^weapons%.countermeasures%.')) and 100000 or 1000
            if type(n)=="number" and n>=0 and n<target then
                w:setItem(item,target)
                assert(w:getItemCount(item)==target,"servicing read-back mismatch")
            end
        end)
        if not ok and not depot.freeWarned[item] then
            depot.freeWarned[item]=true
            warn("free servicing unavailable "..item)
        end
    end
end
function depot.serviceAll(now)
    if now<(depot.nextUtilitySweep or 0) then return end
    depot.nextUtilitySweep=now+2
    if not depot.utilityBases or now>=(depot.nextUtilityRefresh or 0) then
        -- Preserve the cursor so large maps do not starve later warehouses.
        depot.nextUtilityRefresh=now+300
        local ok,list=pcall(world.getAirbases)
        if ok and type(list)=="table" then depot.utilityBases=list;depot.utilityIndex=depot.utilityIndex or 0 end
    end
    local bases=depot.utilityBases
    if not bases or #bases==0 then return end
    for _=1,math.min(1,#bases) do
        depot.utilityIndex=(depot.utilityIndex or 0)%#bases+1
        local base=bases[depot.utilityIndex]
        pcall(function()
            local w=base:getWarehouse()
            if w then depot.service(w) end
        end)
    end
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            depot.prepareWarehouse(w)
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        if now>=(depot.nextService or 0) then
            depot.service(w);depot.nextService=now+60
        end
        -- The headquarters is serviced immediately. The theatre-wide
        -- utility sweep must not delay verified initial slot publication.
        if depot.startupPublished then depot.serviceAll(now) end
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if ok then depot.syncSecondary(now) end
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
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- Captured friendly airfields retain independent native ammunition balances.
depot.secondary={}
function depot.parseSnapshot(raw,captured)
    local main,tail=raw:match("^([^|]+)(.*)$")
    local supplies=main and depot.parse(main)
    if not supplies then return nil end
    local sites={}
    if tail~="" then
        if tail:sub(1,1)~="|" or tail:sub(-1)=="|" or tail:find("||",1,true) then return nil end
        for row in tail:gmatch("[^|]+") do
            local key,wire=row:match("^(%d+):(.+)$")
            local id=tonumber(key)
            local site=id and territoryCapture.byId[id]
            local stock=wire and depot.parse(wire)
            if not site or site.kind~="airbase" or not captured[id] or tostring(id)~=key or sites[id] or not stock then return nil end
            sites[id]={stock=stock,ready=false}
        end
    end
    return supplies,sites
end
function depot.snapshot()
    local parts={table.concat(depot.stock or depot.desired,":")}
    local ids={}
    for id,entry in pairs(depot.secondary) do
        if entry.stock then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do parts[#parts+1]=id..":"..table.concat(depot.secondary[id].stock,":") end
    return table.concat(parts,"|")
end
function depot.syncSecondary(now)
    for id in pairs(territoryCapture.captured) do
        local site=territoryCapture.byId[id]
        if site and site.kind=="airbase" then
            local entry=depot.secondary[id] or {}
            depot.secondary[id]=entry
            local ok,err=pcall(function()
                local b=assert(Airbase.getByName(garrison.airbases[id]),"airbase unavailable")
                assert(b:getCoalition()==BLUE,"not friendly")
                local w=assert(b:getWarehouse(),"warehouse unavailable")
                if not entry.ready then depot.prepareWarehouse(w) end
                if not entry.ready and entry.stock then
                    for i,n in ipairs(entry.stock) do
                        if depot.support[i] then
                            w:setItem(depot.items[i],n)
                            assert(w:getItemCount(depot.items[i])==n,"secondary restore mismatch")
                        end
                    end
                end
                local stock={}
                for i,item in ipairs(depot.items) do
                    if depot.support[i] then
                        local n=w:getItemCount(item)
                        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid secondary count")
                        stock[i]=n
                    else stock[i]=entry.stock and entry.stock[i] or 0 end
                end
                entry.stock=stock
                entry.ready=true
                if now>=(entry.nextService or 0) then
                    depot.service(w);entry.nextService=now+60
                end
                log("depot site "..debugSession.." "..id.." "..table.concat(stock,":").."|"..depot.mask)
            end)
            if not ok then
                log("depot site "..debugSession.." "..id.." blocked")
                if not entry.warned then warn("secondary warehouse "..id.." "..tostring(err));entry.warned=true end
            else entry.warned=nil end
        end
    end
end
)
        if not name then return false end
        name=name:lower():gsub('[^%w]','')
        if name:find('rocket') or name:find('missile') or name:find('bomb') or name:find('gunpod') or name:find('cannon') or name:find('lau') or name:find('ub16') or name:find('ub32') then return false end
        local families={'anaaq','analq','anasq','anavq','analt','litening','sniper','atflir','tgp','targetingpod','ecmpod','reconpod','smokegenerator','smokepod','acmipod','tacpod','travelpod','l081','sps141','sorbtsiya'}
        for _,prefix in ipairs(families) do if name:sub(1,#prefix)==prefix then return true end end
        return false
    end
    for item in pairs(map) do
        if type(item)=='string' and not depot.managed[item] and utility(item) then depot.free[#depot.free+1]=item end
    end
    table.sort(depot.free)
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local ok,n=pcall(function() return w:getItemCount(item) end)
            states[i]=ok and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) and "readable" or "unreadable"
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
function depot.prepareWarehouse(w)
    local inventory=assert(w:getInventory(),"native inventory unavailable")
    local weapons=assert(inventory.weapon,"weapon category unavailable")
    assert(type(weapons)=="table","invalid weapon category")
    -- Unpriced inherited expendables must not bypass finite campaign stock.
    for item in pairs(weapons) do
        if type(item)=="string" and not depot.managed[item] and
            (item:match("^weapons%.missiles%.") or item:match("^weapons%.bombs%.") or item:match("^weapons%.nurs%.")) then
            local count=w:getItemCount(item)
            if count>0 then
                w:setItem(item,0)
                assert(w:getItemCount(item)==0,"unpriced ammo reset failed "..item)
            end
        end
    end
end
function depot.service(w)
    -- Renewable reserve, not the native global unlimited-munitions flag.
    for _,item in ipairs(depot.free or {}) do
        local ok=pcall(function()
            local n=w:getItemCount(item)
            local target=(item:match('^weapons%.shells%.') or item:match('^weapons%.countermeasures%.')) and 100000 or 1000
            if type(n)=="number" and n>=0 and n<target then
                w:setItem(item,target)
                assert(w:getItemCount(item)==target,"servicing read-back mismatch")
            end
        end)
        if not ok and not depot.freeWarned[item] then
            depot.freeWarned[item]=true
            warn("free servicing unavailable "..item)
        end
    end
end
function depot.serviceAll(now)
    if now<(depot.nextUtilitySweep or 0) then return end
    depot.nextUtilitySweep=now+2
    if not depot.utilityBases or now>=(depot.nextUtilityRefresh or 0) then
        -- Preserve the cursor so large maps do not starve later warehouses.
        depot.nextUtilityRefresh=now+300
        local ok,list=pcall(world.getAirbases)
        if ok and type(list)=="table" then depot.utilityBases=list;depot.utilityIndex=depot.utilityIndex or 0 end
    end
    local bases=depot.utilityBases
    if not bases or #bases==0 then return end
    for _=1,math.min(1,#bases) do
        depot.utilityIndex=(depot.utilityIndex or 0)%#bases+1
        local base=bases[depot.utilityIndex]
        pcall(function()
            local w=base:getWarehouse()
            if w then depot.service(w) end
        end)
    end
end
function depot.read(w)
    local stock={}
    for i,item in ipairs(depot.items) do
        if depot.support[i] then
            local n=w:getItemCount(item)
            assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid warehouse count "..item)
            stock[i]=n
        else
            stock[i]=(depot.stock or depot.desired)[i]
        end
    end
    return stock
end
function depot.sync(b,now,force)
    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end
    depot.last=now
    local ok,err=pcall(function()
        local w=assert(b:getWarehouse())
        if not depot.support then depot.initSupport(w) end
        local current=depot.read(w)
        if not depot.ready then
            depot.prepareWarehouse(w)
            for i,n in ipairs(depot.desired) do
                if depot.support[i] and current[i]~=n then
                    w:setItem(depot.items[i],n)
                    assert(w:getItemCount(depot.items[i])==n,"restore read-back mismatch "..depot.items[i])
                end
            end
            current=depot.read(w)
            depot.ready=true
        end
        depot.stock=current
        if now>=(depot.nextService or 0) then
            depot.service(w);depot.nextService=now+60
        end
        -- The headquarters is serviced immediately. The theatre-wide
        -- utility sweep must not delay verified initial slot publication.
        if depot.startupPublished then depot.serviceAll(now) end
        log("depot "..debugSession.." "..table.concat(current,":").."|"..depot.mask)
    end)
    if ok then depot.syncSecondary(now) end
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
        -- Preflight the entire manifest before any additive write.
        for i,n in ipairs(f.cargo) do
            assert(n==0 or (depot.support[i] and before[i]+n<=1000000),"unavailable or full warehouse item "..depot.items[i])
        end
        for i,n in ipairs(f.cargo) do
            if n>0 then
                w:addItem(depot.items[i],n)
                assert(w:getItemCount(depot.items[i])==before[i]+n,"delivery read-back mismatch "..depot.items[i])
            end
        end
    end)
    depot.sync(b,now,true)
    if not ok then warn("warehouse receipt under review "..f.id.." "..tostring(err)) end
    return ok and not depot.blocked
end

-- Captured friendly airfields retain independent native ammunition balances.
depot.secondary={}
function depot.parseSnapshot(raw,captured)
    local main,tail=raw:match("^([^|]+)(.*)$")
    local supplies=main and depot.parse(main)
    if not supplies then return nil end
    local sites={}
    if tail~="" then
        if tail:sub(1,1)~="|" or tail:sub(-1)=="|" or tail:find("||",1,true) then return nil end
        for row in tail:gmatch("[^|]+") do
            local key,wire=row:match("^(%d+):(.+)$")
            local id=tonumber(key)
            local site=id and territoryCapture.byId[id]
            local stock=wire and depot.parse(wire)
            if not site or site.kind~="airbase" or not captured[id] or tostring(id)~=key or sites[id] or not stock then return nil end
            sites[id]={stock=stock,ready=false}
        end
    end
    return supplies,sites
end
function depot.snapshot()
    local parts={table.concat(depot.stock or depot.desired,":")}
    local ids={}
    for id,entry in pairs(depot.secondary) do
        if entry.stock then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do parts[#parts+1]=id..":"..table.concat(depot.secondary[id].stock,":") end
    return table.concat(parts,"|")
end
function depot.syncSecondary(now)
    for id in pairs(territoryCapture.captured) do
        local site=territoryCapture.byId[id]
        if site and site.kind=="airbase" then
            local entry=depot.secondary[id] or {}
            depot.secondary[id]=entry
            local ok,err=pcall(function()
                local b=assert(Airbase.getByName(garrison.airbases[id]),"airbase unavailable")
                assert(b:getCoalition()==BLUE,"not friendly")
                local w=assert(b:getWarehouse(),"warehouse unavailable")
                if not entry.ready then depot.prepareWarehouse(w) end
                if not entry.ready and entry.stock then
                    for i,n in ipairs(entry.stock) do
                        if depot.support[i] then
                            w:setItem(depot.items[i],n)
                            assert(w:getItemCount(depot.items[i])==n,"secondary restore mismatch")
                        end
                    end
                end
                local stock={}
                for i,item in ipairs(depot.items) do
                    if depot.support[i] then
                        local n=w:getItemCount(item)
                        assert(type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n),"invalid secondary count")
                        stock[i]=n
                    else stock[i]=entry.stock and entry.stock[i] or 0 end
                end
                entry.stock=stock
                entry.ready=true
                if now>=(entry.nextService or 0) then
                    depot.service(w);entry.nextService=now+60
                end
                log("depot site "..debugSession.." "..id.." "..table.concat(stock,":").."|"..depot.mask)
            end)
            if not ok then
                log("depot site "..debugSession.." "..id.." blocked")
                if not entry.warned then warn("secondary warehouse "..id.." "..tostring(err));entry.warned=true end
            else entry.warned=nil end
        end
    end
end
