-- Game currency only. Never uses native warehouse quantities.
local playerEconomy={balance=nil,allowance=nil,committed=0,debt=0,discount=0,total=0,units={},next=0}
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
function StasiDebug.playerEconomy(session,balance,debt,discount,allowance,committed)
    if not ready or session~=debugSession or type(balance)~="number" or balance<0 or balance>=1e12
        or type(debt)~="number" or debt<0 or debt>=1e12 or (discount~=0 and discount~=10)
        or type(allowance)~="number" or allowance<0 or allowance>balance
        or type(committed)~="number" or committed<playerEconomy.committed or committed>playerEconomy.total then return "invalid" end
    playerEconomy.balance=balance;playerEconomy.debt=debt;playerEconomy.discount=discount
    playerEconomy.allowance=allowance;playerEconomy.committed=committed
    StasiDebug.playerBudgetReady=true
    return "accepted"
end
function playerEconomy.available()
    return math.max(0,(playerEconomy.allowance or 0)-(playerEconomy.total-playerEconomy.committed))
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
        if row and row.rejected and name and row.rejected==name then
            result[name]=true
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
function playerEconomy.observe(u,now)
    local player=u:getPlayerName()
    if not player or not spec(u:getTypeName()) then return end
    local ammo=u:getAmmo()
    local id=key(u)
    local old=playerEconomy.units[id] or {counts={},charged=0}
    if old.rejected and old.rejected==player then old.seen=now;return end
    old.rejected=nil
    -- Some empty aircraft report nil rather than a populated ammunition
    -- table. Two observations avoid treating a single transient as a reload.
    if ammo==nil then
        old.emptyReads=(old.emptyReads or 0)+1
        ammo={}
    elseif type(ammo)=="table" then old.emptyReads=0
    else return end
    local current={}
    local value,charge,estimated,unknown=0,0,false,false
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
    if playerEconomy.balance==nil then return end
    for k,row in pairs(current) do
        charge=charge+math.max(0,row.n-(old.counts[k] or 0))*row.price
    end
    if charge>playerEconomy.available() then
        old.rejected=player;old.seen=now;playerEconomy.units[id]=old
        log("player loadout rejected "..debugSession.." required="..charge.." available="..playerEconomy.available())
        local reason="Loadout unaffordable: "..playerEconomy.money(charge).." required; "..playerEconomy.money(playerEconomy.available()).." available. Returning to spectators."
        if trigger.action.outTextForUnit then trigger.action.outTextForUnit(u:getID(),reason,10,true)
        else trigger.action.outTextForGroup(u:getGroup():getID(),reason,10,true) end
        return
    end
    if old.emptyReads~=1 then
        old.counts={}
        for k,row in pairs(current) do old.counts[k]=row.n end
    end
    old.charged=old.charged+charge
    old.seen=now
    playerEconomy.units[id]=old
    if charge>0 then
        playerEconomy.total=playerEconomy.total+charge
        log("player weapon charges "..debugSession.." "..string.format("%.0f",playerEconomy.total))
        checkpointRequested=true
    end
    local message="Faction funds: "..playerEconomy.money(math.max(0,playerEconomy.balance-(playerEconomy.total-playerEconomy.committed)))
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
        log("player weapon charges "..debugSession.." "..string.format("%.0f",playerEconomy.total))
    end
    local ok,list=pcall(coalition.getPlayers,BLUE)
    if not ok or type(list)~="table" then return end
    local seen={}
    for _,u in pairs(list) do
        local good,id=pcall(key,u)
        if good and not seen[id] then seen[id]=true;pcall(playerEconomy.observe,u,now) end
    end
    -- Keep disconnected aircraft briefly to avoid charging a multicrew or
    -- quick reconnect twice, but discard dead/stale unit records.
    for id,row in pairs(playerEconomy.units) do
        if not seen[id] then row.rejected=nil end
        if now-row.seen>120 then playerEconomy.units[id]=nil end
    end
end
