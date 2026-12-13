-- Native warehouse-backed dynamic slots. DCS creates all player aircraft.
-- No mission-side addGroup, addStaticObject, destroy, forced slot changes or stock writes.
local started=timer.getTime()
local types={"A-10A","AH-64D_BLK_II","C-130J-30","MiG-21Bis","Su-25T"}
local function status(event)
    local b=Airbase.getByName("Rayak")
    assert(b and b:getID()==32 and b:getCoalition()==coalition.side.BLUE,"Rayak unavailable")
    local w=assert(b:getWarehouse(),"warehouse unavailable")
    local counts={}
    for _,t in ipairs(types) do
        local n=w:getItemCount(t)
        assert(type(n)=="number" and n>=0 and n==math.floor(n),"invalid native aircraft count")
        counts[#counts+1]=t.."="..n
    end
    local players=coalition.getPlayers(coalition.side.BLUE)
    assert(type(players)=="table","roster unavailable")
    local occupied=0
    for _,u in pairs(players) do
        local t=u:getTypeName()
        for _,kind in ipairs(types) do if t==kind then occupied=occupied+1;break end end
    end
    local line=string.format("[STASI-03c] elapsed=%.1f %s Rayak | %s | occupied=%d",
        timer.getTime()-started,event,table.concat(counts," "),occupied)
    env.info(line)
    return line
end
local function checked(event,show)
    local ok,line=pcall(status,event)
    if not ok then env.warning("[STASI-03c] observation unavailable: "..tostring(line));return end
    if show then trigger.action.outText(line,12) end
end
missionCommands.addCommandForCoalition(coalition.side.BLUE,"Stasi | Native fleet stock",nil,function()checked("status",true)end)
timer.scheduleFunction(function(_,now)checked("heartbeat",false);return now+15 end,{},started+2)
env.info("[STASI-03c] ready; choose native dynamic slot at Rayak, hot or cold")
