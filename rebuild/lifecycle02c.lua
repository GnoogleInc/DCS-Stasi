-- Diagnostic only: fixed Foundation 02 slot; never creates or destroys a DCS object.
local life=Life.new("Rayak")
local SLOT="Rayak AS-004"
local started=timer.getTime()
local lastReport,absent= nil,0
local function log(message)
    env.info(string.format("[STASI-02c] elapsed=%.1f %s AS-004 state=%s generation=%d",
        timer.getTime()-started,message,life.state,life.generation))
end
local function report(message)
    log(message)
    trigger.action.outText("Stasi 02c | "..message.." | AS-004: "..life.state,8)
end
local function readRoster()
    local players=coalition.getPlayers(coalition.side.BLUE)
    if type(players)~="table" then return false end
    local found
    for _,u in pairs(players) do
        if u:getName()==SLOT then
            if found or u:getTypeName()~="Su-25T" then return false end
            local id,pilot=u:getID(),u:getPlayerName()
            if type(id)~="number" or type(pilot)~="string" or pilot=="" then return false end
            local airborne,p,v=u:inAir(),u:getPoint(),u:getVelocity()
            if type(airborne)~="boolean" or not p or not v then return false end
            -- Conservative: only the original verified stand is eligible in this diagnostic.
            local dx,dz=p.x+130183.76,p.z-4225.82
            local stopped=v.x*v.x+v.y*v.y+v.z*v.z<1
            found={id=id,pilot=pilot,parked=not airborne and stopped and dx*dx+dz*dz<=25^2}
        end
    end
    return true,found
end
local function tick(_,now)
    local ok,valid,obs=pcall(readRoster)
    local result=Life.observe(life,ok and valid,obs)
    if result~=lastReport and result~="observed" and result~="idle" and result~="grace" then
        report(result)
    end
    lastReport=result
    if result=="pending" and ok and valid and not obs then
        local probe,u=pcall(Unit.getByName,SLOT)
        -- Require two separate successful nil lookups; never recover a surviving AI entity.
        if probe and u==nil then absent=absent+1 else absent=0 end
        if absent>=2 and Life.recover(life,life.id,true) then report("HQ stock recovery (diagnostic)") end
    else absent=0 end
    return now+2
end
local losses={}
for _,name in ipairs({"S_EVENT_DEAD","S_EVENT_CRASH","S_EVENT_EJECTION","S_EVENT_PILOT_DEAD","S_EVENT_UNIT_LOST"}) do
    local id=world.event[name];if id then losses[id]=true end
end
world.addEventHandler({onEvent=function(_,e)
    if not losses[e.id] or not e.initiator then return end
    local ok,name,id=pcall(function()return e.initiator:getName(),e.initiator:getID() end)
    if ok and name==SLOT and Life.loss(life,id) then report("confirmed loss") end
end})
missionCommands.addCommand("Stasi 02c | Aircraft status",nil,function()report("status") end)
timer.scheduleFunction(tick,{},started+2)
report("ready; fixed slot only")
