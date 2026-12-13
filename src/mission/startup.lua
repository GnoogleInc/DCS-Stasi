local function finish(ok,reason)
    TheatreCommander.staged=false
    if not ok or not Anti.ready then
        PersistenceManager.enabled=false
        Anti.startFailed=true
        env.error('[AS30] Startup failed '..tostring(reason))
        trigger.action.outText('Antistasi startup failed. Check dcs.log. '..tostring(reason),90)
    else env.info('[AS30] Startup complete') end
end
local co=coroutine and coroutine.create and coroutine.resume and coroutine.yield and coroutine.status and coroutine.create(TheatreCommander.startMission)
local nextText=0
local function step(_,now)
    if not co then finish(pcall(TheatreCommander.startMission)) return end
    TheatreCommander.staged=true
    local ok,label=coroutine.resume(co)
    if not ok or coroutine.status(co)=='dead' then finish(ok,label) return end
    if now>=nextText then
        trigger.action.outText('Antistasi loading | '..tostring(label)..' | Please wait before joining',2)
        nextText=now+1
    end
    return now+0.05
end
env.info('[AS30] Waiting for unpause')
AS_TRACE.schedule("crossfire:27689",step,{},timer.getTime()+0.5)
