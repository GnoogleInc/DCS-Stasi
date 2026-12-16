-- Approximate ownership boundaries for the fictional campaign map.
territoryMap.frontEdges=__FRONT_EDGES__
territoryMap.frontDrawn={}
territoryMap.frontNext=0
function territoryMap.frontKind(a,b)
    if not a or not b or a.owner==b.owner then return nil end
    if (a.owner=="blue" and b.owner=="red") or (a.owner=="red" and b.owner=="blue") then return "front" end
    if a.owner=="neutral" or b.owner=="neutral" then return "neutral" end
end
function territoryMap.frontPoll(now)
    if now<territoryMap.frontNext then return end
    territoryMap.frontNext=now+5
    if territoryMap.publishBounds then territoryMap.publishBounds(now) end
    -- Retry missing or stale zone markup without blocking the rest of the map.
    if territoryMap.started and territoryMap.index>#territoryMap.sites then
        local retried=0
        for _,site in ipairs(territoryMap.sites) do
            if not site.marked or site.markedOwner~=site.owner then
                pcall(territoryMap.mark,site);retried=retried+1
                if retried>=8 then break end
            end
        end
    end
    local changed=0
    for i,e in ipairs(territoryMap.frontEdges) do
        local kind=territoryMap.frontKind(territoryCapture.byId[e[1]],territoryCapture.byId[e[2]])
        local prior=territoryMap.frontDrawn[i]
        if prior~=kind then
            local id=850000+i
            local ok=true
            if prior then
                ok=pcall(trigger.action.removeMark,id)
                if ok then territoryMap.frontDrawn[i]=nil end
            end
            if ok and kind then
                local color=kind=="front" and {1,0.57,0.15,0.95} or {0.65,0.7,0.75,0.55}
                ok=pcall(trigger.action.lineToAll,BLUE,id,{x=e[3],y=0,z=e[4]},
                    {x=e[5],y=0,z=e[6]},color,kind=="front" and 1 or 2,true,"")
                if ok then territoryMap.frontDrawn[i]=kind end
            end
            if not ok and now>=(territoryMap.frontWarn or 0) then
                territoryMap.frontWarn=now+60;warn("campaign frontier markup unavailable")
            end
            changed=changed+1
            if changed>=32 then territoryMap.frontNext=now+1;return end
        end
    end
end

