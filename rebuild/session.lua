-- One fixed multiplayer slot. Keep native handles inside each roster read.
local campaign = Campaign.new(config)
local frame = "AS-004"
local slot = "Rayak AS-004"
local aircraft = assert(campaign.fleet[frame])
assert(aircraft.model == "Su-25T")
local owner, missing, failed = nil, 0, false
local started = timer.getTime()
local function log(message)
    env.info(string.format("[STASI-02] elapsed=%.1f %s %s",
        timer.getTime()-started, message, Campaign.summary(campaign)))
end
local function status(message)
    trigger.action.outText("DCS-Stasi | Foundation 02 | "..message.."\n"..Campaign.summary(campaign),12)
end
local function describe()
    status(frame..(owner and " checked out" or " available"))
end

local function roster()
    local players = coalition.getPlayers(coalition.side.BLUE)
    if type(players) ~= "table" then return false end
    local found
    for _,unit in pairs(players) do
        local name = unit:getName()
        if not name then return false end
        if name == slot then
            local pilot,id = unit:getPlayerName(),unit:getID()
            if found or not id or not pilot or pilot == "" or unit:getTypeName() ~= aircraft.model then
                return false
            end
            found = {pilot=pilot,id=id}
        end
    end
    return true,found
end

local function change(kind, who)
    local revision, reason = Campaign.apply(campaign,{
        kind=kind, pilot=who.pilot, airframe=frame, expected=campaign.revision,
        id="slot-"..tostring(campaign.revision+1)
    })
    if not revision then log("rejected "..reason); return false end
    if kind=="checkout" then owner=who else owner=nil end
    missing=0
    log(kind.." "..frame.." unit="..tostring(who.id))
    return true
end

local function reconcile()
    local ok,valid,current = pcall(roster)
    if not ok or not valid then
        if not failed then log("roster unavailable") end
        failed=true
        missing=0
        return
    end
    if failed then log("roster recovered"); failed=false end
    if owner then
        if current and current.id==owner.id and current.pilot==owner.pilot then
            missing=0
            return
        end
        -- Ignore a single transient disappearance or stale roster during loading.
        missing=missing+1
        if missing<2 or not change("return",owner) then return end
        status(frame.." returned")
    end
    if current and change("checkout",current) then describe() end
end

missionCommands.addCommand("DCS-Stasi | Fleet status",nil,describe)
local heartbeat=started+15
local function tick(_, now)
    local ok=pcall(reconcile)
    if not ok then log("session update failed") end
    if now>=heartbeat then
        log("heartbeat")
        heartbeat=now+15
    end
    return math.min(now+2,heartbeat)
end
timer.scheduleFunction(tick,{},started+2)
log("ready")
describe()
