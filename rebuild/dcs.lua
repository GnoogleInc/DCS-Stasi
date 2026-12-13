-- Minimal observer baseline. No external I/O, persistence, spawns or stock writes.
local campaign = Campaign.new(config)
local function status()
    trigger.action.outText("DCS-Stasi | Foundation 01a | Observer test\n"..Campaign.summary(campaign), 12)
end
missionCommands.addCommand("DCS-Stasi | Foundation status", nil, status)
local started = timer.getTime()
local function tick(_, now)
    env.info(string.format("[STASI-01a] elapsed=%.1f %s",now-started,Campaign.summary(campaign)))
    return now + 15
end
timer.scheduleFunction(tick, {}, started+15)
status()
