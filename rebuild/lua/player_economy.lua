-- Game currency only. Never uses native warehouse quantities.
local playerEconomy={balance=nil,allowance=nil,committed=0,refunded=0,refundCommitted=0,debt=0,discount=0,total=0,units={},next=0}
do
    local exact,aliases={},{}
    local function normalize(s) return type(s)=="string" and s:lower():gsub("[^%w]","") or "" end
    local function alias(k,p)
        k=normalize(k)
        if k=="" then return end
        if aliases[k]==nil then aliases[k]=p elseif aliases[k]~=p then aliases[k]=false end
    end
    for _,r in ipairs(__PRICES__) do
        exact[r[1]]=r[3]
        alias(r[1]:match("^weapons%.[^.]+%.(.+)$"),r[3])
        alias(r[2],r[3])
    end
    function playerEconomy.price(d)
        local name=d.typeName or ""
        local category=d.category
        if category==0 or name:match("^weapons%.shells%.") then return 0,false end
        local amount=exact[name] or aliases[normalize(name)] or aliases[normalize(d.displayName)]
        if not amount then
            amount=category==1 and 2000 or category==2 and 15 or category==3 and 1000 or nil
            if not amount then return nil,true end
            return math.max(1,math.floor(amount*(100-playerEconomy.discount)/100)),true
        end
        return math.max(1,math.floor(amount*(100-playerEconomy.discount)/100)),false
    end
end
function StasiDebug.playerEconomy(session,balance,debt,discount,allowance,committed,refundCommitted)
    if not ready or session~=debugSession or type(balance)~="number" or balance<0 or balance>=1e12
        or type(debt)~="number" or debt<0 or debt>=1e12 or (discount~=0 and (type(discount)~="number" or discount<10 or discount>20 or discount%2~=0))
        or type(allowance)~="number" or allowance<0 or allowance>balance
        or type(committed)~="number" or committed<playerEconomy.committed or committed>playerEconomy.total
        or type(refundCommitted)~="number" or refundCommitted<playerEconomy.refundCommitted or refundCommitted>playerEconomy.refunded then return "invalid" end
    playerEconomy.balance=balance;playerEconomy.debt=debt;playerEconomy.discount=discount
    playerEconomy.allowance=allowance;playerEconomy.committed=committed;playerEconomy.refundCommitted=refundCommitted
    StasiDebug.playerBudgetReady=true
    return "accepted"
end
function playerEconomy.available()
    return math.max(0,(playerEconomy.allowance or 0)-math.max(0,playerEconomy.total-playerEconomy.committed-(playerEconomy.refunded-playerEconomy.refundCommitted)))
end
-- Hook queries current mission state before moving a rejected pilot to
-- spectators. Do not identify a person from stale log lines.
function StasiDebug.unaffordablePlayers(session)
    if session~=debugSession then return "" end
    local found=false
    for _,row in pairs(playerEconomy.units) do if row.rejected then found=true;break end end
    if not found then return "" end
    local result={}
    local ok,list=pcall(coalition.getPlayers,BLUE)
    if not ok or type(list)~="table" then return "" end
    for _,u in pairs(list) do
        local good,id,name=pcall(function()return key(u),u:getPlayerName()end)
        local row=good and playerEconomy.units[id]
        -- The hook can run between a budget update and the next poll.
        -- Authorise removal only for the same, still unaffordable live order.
        if row and row.rejected==name and name and row.confirmed then
            local valid,charge=pcall(function()
                local ammo=u:getAmmo()
                if type(ammo)~="table" then return nil end
                return playerEconomy.increment(row,playerEconomy.readAmmo(u,ammo))
            end)
            if valid and charge==row.required and charge>playerEconomy.available() then
                result[name]=true
            else
                row.rejected=nil;row.confirmed=nil
            end
        end
    end
    local encoded={}
    for name in pairs(result) do
        encoded[#encoded+1]=(name:gsub(".",function(c)return string.format("%02x",string.byte(c))end))
    end
    return table.concat(encoded,"|")
end
function playerEconomy.money(n)
    if n==nil then return "syncing..." end
    local s=tostring(math.floor(n))
    return "$"..s:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
end
-- Use the native counts, not display prices, for refundable paid stores.
function playerEconomy.readAmmo(u,ammo)
    local current={}
    local value,estimated,unknown=0,false,false
    for _,entry in pairs(ammo) do
        local d,n=entry.desc,entry.count
        if type(d)=="table" and type(n)=="number" and n>=0 and n==math.floor(n) then
            local k=d.typeName or d.displayName
            local price,approx=playerEconomy.price(d)
            if k and price~=nil then
                local row=current[k] or {n=0,price=price}
                row.n=row.n+n;current[k]=row
                value=value+n*price
                if n>0 and approx then estimated=true end
            elseif n>0 then unknown=true end
        end
    end
    return current,value,estimated,unknown
end
-- Consume the oldest paid units first; new units keep their actual purchase
-- price (including the discount in force when loaded).
function playerEconomy.updateLots(old,current,add)
    old.lots=old.lots or {}
    local keys={}
    for k in pairs(old.lots) do keys[k]=true end
    for k in pairs(current) do keys[k]=true end
    for k in pairs(keys) do
        local lots=old.lots[k] or {};local count=0
        for _,lot in ipairs(lots) do count=count+lot.n end
        local observed=current[k] and current[k].n or 0
        local remove=math.max(0,count-observed)
        while remove>0 and #lots>0 do
            local lot=lots[1];local n=math.min(remove,lot.n)
            lot.n=lot.n-n;remove=remove-n
            if lot.n==0 then table.remove(lots,1) end
        end
        if add and observed>count and current[k].price>0 then
            lots[#lots+1]={n=observed-count,price=current[k].price}
        end
        if #lots>0 then old.lots[k]=lots else old.lots[k]=nil end
    end
end
function playerEconomy.valueLots(old)
    local value=0
    for _,lots in pairs(old.lots or {}) do for _,lot in ipairs(lots) do value=value+lot.n*lot.price end end
    return value
end
function playerEconomy.increment(old,current)
    local charge=0
    for k,row in pairs(current) do
        charge=charge+math.max(0,row.n-(old.counts[k] or 0))*row.price
    end
    return charge
end
function playerEconomy.publish()
    log("player weapon ledger "..debugSession.." "..string.format("%.0f %.0f",playerEconomy.total,playerEconomy.refunded))
end
-- Called at player departure and immediately before a native parked return
-- is retired. Never credit unbilled extra stores, or a lost aircraft.
function Fleet.weaponSample(id,u,now)
    local old=playerEconomy.units[id]
    if not old then return end
    local ok,current=pcall(function()
        if key(u)~=id or not u:isExist() or u:getLife()<=0 or u:inAir() then return nil end
        local ammo=u:getAmmo()
        if type(ammo)~="table" then return nil end
        return playerEconomy.readAmmo(u,ammo)
    end)
    if ok and current then
        playerEconomy.updateLots(old,current,false)
        for k,n in pairs(old.counts) do old.counts[k]=math.min(n,current[k] and current[k].n or 0) end
        old.returnSample=playerEconomy.valueLots(old);old.seen=now
    end
end
function Fleet.weaponDiscard(id)
    playerEconomy.units[id]=nil
end
function Fleet.weaponReturn(id,now)
    local old=playerEconomy.units[id]
    if not old then return end
    -- A disappeared parked aircraft may not supply a leave-event readback.
    -- Use at most a fresh verified grounded observation from before release.
    local value=old.returnSample
    if value==nil and old.grounded and now-old.seen<=15 then value=playerEconomy.valueLots(old) end
    value=math.min(value or 0,playerEconomy.valueLots(old),old.charged)
    playerEconomy.units[id]=nil
    if value>0 then
        playerEconomy.refunded=playerEconomy.refunded+value
        playerEconomy.publish();checkpointRequested=true
        log("refunded returned player weapons "..debugSession.." "..string.format("%.0f",value))
    end
end
function playerEconomy.observe(u,now)
    local player=u:getPlayerName()
    if not player or not spec(u:getTypeName()) then return end
    local ammo=u:getAmmo()
    local id=key(u)
    local old=playerEconomy.units[id] or {counts={},charged=0,lots={}}
    old.returnSample=nil
    -- Two empty reads avoid a transient report being mistaken for a reload.
    if ammo==nil or (type(ammo)=="table" and next(ammo)==nil) then
        old.emptyReads=(old.emptyReads or 0)+1
        ammo={}
    elseif type(ammo)=="table" then old.emptyReads=0
    else return end
    local current,value,estimated,unknown=playerEconomy.readAmmo(u,ammo)
    if playerEconomy.balance==nil then return end
    local charge=playerEconomy.increment(old,current)
    local available=playerEconomy.available()
    if charge>available then
        old.grounded=false;old.seen=now;playerEconomy.units[id]=old
        if old.rejected~=player or old.required~=charge then
            old.rejected=player;old.required=charge;old.since=now;old.confirmed=false
            checkpointRequested=true
            local reason="Loadout needs "..playerEconomy.money(charge)..". Available: "..playerEconomy.money(available)..". Rechecking funds before returning to spectators."
            if trigger.action.outTextForUnit then trigger.action.outTextForUnit(u:getID(),reason,6,true)
            else trigger.action.outTextForGroup(u:getGroup():getID(),reason,6,true) end
        elseif not old.confirmed and now-old.since>=6 then
            old.confirmed=true
            log("player loadout rejected "..debugSession.." required="..charge.." available="..available)
        end
        return
    end
    old.rejected=nil;old.confirmed=nil;old.required=nil;old.since=nil
    if old.emptyReads~=1 then
        playerEconomy.updateLots(old,current,true)
        old.counts={}
        for k,row in pairs(current) do old.counts[k]=row.n end
    end
    old.charged=old.charged+charge
    old.seen=now
    local ok,air=pcall(function()return u:inAir() end)
    old.grounded=ok and air==false and old.emptyReads~=1
    playerEconomy.units[id]=old
    if charge>0 then
        playerEconomy.total=playerEconomy.total+charge
        playerEconomy.publish()
        checkpointRequested=true
    end
    -- Keep sampling for refunds, but only show a receipt on entry or a purchase.
    if old.receiptPlayer==player and charge==0 then return end
    old.receiptPlayer=player
    local message="Available funds: "..playerEconomy.money(playerEconomy.available())
        .."\nWeapons loaded: "..playerEconomy.money(value)..(estimated and " (estimated items)" or "")
        .."\nWeapons billed this aircraft: "..playerEconomy.money(old.charged)
    if playerEconomy.debt>0 then message=message.."\nUnpaid weapons: "..playerEconomy.money(playerEconomy.debt) end
    if unknown then message=message.."\nSome stores unpriced" end
    if trigger.action.outTextForUnit then
        trigger.action.outTextForUnit(u:getID(),message,5,true)
    else
        trigger.action.outTextForGroup(u:getGroup():getID(),message,5,true)
    end
end
function playerEconomy.poll(now)
    if now<playerEconomy.next then return end
    playerEconomy.next=now+2
    if playerEconomy.total>0 and now>=(playerEconomy.nextReplay or 0) then
        playerEconomy.nextReplay=now+15
        playerEconomy.publish()
    end
    local ok,list=pcall(coalition.getPlayers,BLUE)
    if not ok or type(list)~="table" then return end
    local seen={}
    for _,u in pairs(list) do
        local good,id=pcall(key,u)
        if good and id and not seen[id] then
            seen[id]=true
            local observed,err=pcall(playerEconomy.observe,u,now)
            if not observed and not playerEconomy.warned then
                playerEconomy.warned=true
                log("player weapon observation failed: "..tostring(err))
            end
        end
    end
    -- Keep disconnected aircraft briefly to avoid charging a multicrew or
    -- quick reconnect twice, but discard dead/stale unit records.
    for id,row in pairs(playerEconomy.units) do
        if not seen[id] then row.rejected=nil end
        if now-row.seen>120 and not (active and active[id]) then playerEconomy.units[id]=nil end
    end
end
