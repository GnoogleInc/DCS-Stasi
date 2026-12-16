-- Crossfire's identifiers are Lua field names, not necessarily DCS names.
function territoryCapture.resolveAirbase(s)
    local expected=garrison.airbases[s.id]
    if not expected then return nil end
    local direct=Airbase.getByName(expected)
    if direct then return direct end
    local function normalize(name)
        return name:lower():gsub("[^%w]","")
    end
    local key=normalize(expected)
    local matches,near={},{}
    for _,b in pairs(world.getAirbases() or {}) do
        local ok,name,p,category=pcall(function()return b:getName(),b:getPoint(),b:getDesc().category end)
        if ok and category==Airbase.Category.AIRDROME and type(name)=="string" and point(p) and distance(p,s)<=math.max(s.radius or 3000,3000)^2 then
            near[#near+1]=b
            if normalize(name)==key or normalize(name)==normalize(s.name) then matches[#matches+1]=b end
        end
    end
    local b=#matches==1 and matches[1] or (#matches==0 and #near==1 and near[1] or nil)
    if b then
        local name=b:getName()
        -- Reject aliasing another campaign airfield.
        for id,other in pairs(garrison.airbases) do
            if id~=s.id and other==name then return nil end
        end
        garrison.airbases[s.id]=name
        log("airbase resolved "..s.id.." "..expected.." -> "..name)
    end
    return b
end
function territoryCapture.native(s,side)
    if s.kind~="airbase" then return true end
    local b=territoryCapture.resolveAirbase(s)
    if not b then return false,"native airfield name unresolved" end
    b:autoCapture(false)
    if b:getCoalition()~=side then b:setCoalition(side) end
    if b:getCoalition()~=side then return false,"native coalition readback mismatch" end
    return true
end
function territoryCapture.syncNative(now,startup)
    local attempts=territoryCapture.startupAttempts
    for pass=1,(startup and 2 or 1) do
        for _,s in ipairs(territoryMap.sites) do
            if s.kind=="airbase" and s.openingOwner=="red" and not territoryCapture.nativeReady[s.id] and now>=(territoryCapture.retry[s.id] or 0) and
                (not startup or (pass==1 and not attempts[s.id]) or (pass==2 and s.owner=="blue")) then
                local side=s.owner=="blue" and BLUE or s.owner=="red" and coalition.side.RED or coalition.side.NEUTRAL
                local ok,verified,why=pcall(territoryCapture.native,s,side)
                if attempts then attempts[s.id]=true end
                if ok and verified then territoryCapture.nativeReady[s.id]=true
                else
                    territoryCapture.retry[s.id]=now+60
                    warn("airbase ownership sync deferred "..s.name..": "..tostring(ok and why or verified))
                end
                return true
            end
        end
    end
    return false
end
