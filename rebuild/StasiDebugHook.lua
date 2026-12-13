-- Stasi local debug bridge. Only forwards whitelisted data to the mission queue.
-- No arbitrary Lua, no sockets, no MissionScripting.lua changes.
local lfs=require("lfs")
local path=lfs.writedir().."StasiDebug/request.txt"
local lastId=nil
local retryId,attempts=nil,0
local lastPoll,lastPulse=-10,-10
local callbacks={}
function callbacks.onSimulationFrame()
    if not DCS.isServer() then return end
    local now=DCS.getRealTime()
    if now-lastPoll<0.5 and now>=lastPoll then return end
    lastPoll=now
    if now-lastPulse>=5 or now<lastPulse then
        lastPulse=now
        local pulse=io.open(lfs.writedir().."StasiDebug/hook.pulse","wb")
        if pulse then pulse:write("host");pulse:close() end
    end
    local f=io.open(path,"rb")
    if not f then return end
    local line=f:read(512);f:close()
    if not line then return end
    local session,id,action,kind,qty=line:match("^([a-f0-9]+)|([a-f0-9]+)|([a-z_]+)|([%w _/%-%.]+)|(%d+)\n$")
    qty=tonumber(qty)
    if not session or #session~=32 or #id~=32 or #kind>80 or not qty or qty<1 or qty>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier") then return end
    if action=="supplier" and qty~=1 then return end
    if id==lastId then return end
    if retryId~=id then retryId=id;attempts=0 end
    attempts=attempts+1
    local code=string.format("if StasiDebug then return StasiDebug.submit(%q,%q,%q,%q,%d) end return 'unavailable'",session,id,action,kind,qty)
    local ok,result=pcall(net.dostring_in,"mission",code)
    -- Retry only the identical session/id. The mission deduplicates before enqueue.
    if ok and (result=="queued" or result=="duplicate" or result=="limit") then
        lastId=id
        return
    end
    if log then log.write("STASI_DEBUG",log.WARNING,"Forward id="..id.." attempt="..attempts.." result="..tostring(result)) end
    if attempts>=3 or result=="wrong session" or result=="invalid" then lastId=id end
end
DCS.setUserCallbacks(callbacks)
