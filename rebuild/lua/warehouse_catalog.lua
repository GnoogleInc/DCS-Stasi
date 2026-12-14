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
function depot.audit(w)
    if depot.audited then return end
    depot.audited=true
    local ok,map=pcall(function() return w:getResourceMap() end)
    if not ok or type(map)~="table" then
        log("warehouse candidates "..debugSession.." unavailable")
        return
    end
    local states={}
    for i,item in ipairs(depot.candidates) do
        if map[item]==nil then states[i]="missing"
        else
            local read,n=pcall(function() return w:getItemCount(item) end)
            if read and type(n)=="number" and n>=0 and n<=1000000 and n==math.floor(n) then
                states[i]="readable"
            else states[i]="unreadable" end
        end
    end
    log("warehouse candidates "..debugSession.." "..table.concat(states,":"))
end
