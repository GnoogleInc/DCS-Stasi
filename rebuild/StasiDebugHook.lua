-- Stasi local debug bridge. Only forwards whitelisted data to the mission queue.
-- No arbitrary Lua, no sockets, no MissionScripting.lua changes.
local lfs=require("lfs")
local path=lfs.writedir().."StasiDebug/request.txt"
local lastId=nil
local lastPoll=-10
local callbacks={}
function callbacks.onSimulationFrame()
    if not DCS.isServer() then return end
    local now=DCS.getRealTime()
    if now-lastPoll<0.5 and now>=lastPoll then return end
    lastPoll=now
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
    lastId=id
    local code=string.format("if StasiDebug then return StasiDebug.submit(%q,%q,%q,%q,%d) end",session,id,action,kind,qty)
    local ok,result=pcall(net.dostring_in,"mission",code)
    if not ok and log then log.write("STASI_DEBUG",log.WARNING,"Debug forwarding failed: "..tostring(result)) end
end
DCS.setUserCallbacks(callbacks)
