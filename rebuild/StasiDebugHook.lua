-- Stasi local debug bridge. Only forwards whitelisted data to the mission queue.
-- No browser-provided Lua or paths. One explicit local arrival-module reload.
local lfs=require("lfs")
local path=lfs.writedir().."StasiDebug/request.txt"
local lastId=nil
local defeatApplied=nil
local groundBudgetApplied=nil
local enemyManifestApplied=nil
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
    local resume=io.open(lfs.writedir().."StasiDebug/restore.txt","rb")
    if resume then
        local packet=resume:read(131072);resume:close()
        if packet and #packet<131072 and packet:match("^[%w _/%-%.:;|~]+$") then
            local call=string.format("if StasiDebug and StasiDebug.restore then return StasiDebug.restore(%q) end return 'unavailable'",packet)
            local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
            pcall(net.dostring_in,"mission",dispatch)
        end
        return
    end
    -- A verified terminal save takes priority over any queued request.
    local defeat=io.open(lfs.writedir().."StasiDebug/defeat.txt","rb")
    if defeat then
        local raw=defeat:read(64);defeat:close()
        local session,seconds=(raw or ""):match("^([a-f0-9]+)|(%d+)$")
        seconds=tonumber(seconds)
        if raw==defeatApplied then return end
        if session and #session==32 and seconds and seconds<1000000000 then
            local call=string.format("if StasiDebug and StasiDebug.defeat then return StasiDebug.defeat(%q,%d) end return 'unavailable'",session,seconds)
            local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
            local ok,result=pcall(net.dostring_in,"mission",dispatch)
            if ok and result=="defeated" then defeatApplied=raw end
        end
        return
    end
    local budget=io.open(lfs.writedir().."StasiDebug/ground-budget.txt","rb")
    if budget then
        local raw=budget:read(64);budget:close()
        local session,credit=(raw or ""):match("^([a-f0-9]+)|(%d+)$")
        credit=tonumber(credit)
        if raw~=groundBudgetApplied and session and #session==32 and credit and credit<=1000000000 then
            local code=string.format("if StasiDebug and StasiDebug.groundBudget then return StasiDebug.groundBudget(%q,%d) end return 'unavailable'",session,credit)
            local dispatch="if StasiDebug then "..code.." end if a_do_script then return a_do_script("..string.format("%q",code)..") end return 'unavailable'"
            local ok,result=pcall(net.dostring_in,"mission",dispatch)
            if ok and result=="accepted" then groundBudgetApplied=raw end
        end
    end
    local enemy=io.open(lfs.writedir().."StasiDebug/enemy-aircraft.txt","rb")
    if enemy then
        local raw=enemy:read(131072);enemy:close()
        if raw and #raw<131072 and raw~=enemyManifestApplied then
            local session,wire=raw:match("^([a-f0-9]+)|([%w _/%-%.:|~]+)$")
            if session and #session==32 then
                local call=string.format("if StasiDebug and StasiDebug.enemyAircraft then return StasiDebug.enemyAircraft(%q,%q) end return 'unavailable'",session,wire)
                local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
                local ok,result=pcall(net.dostring_in,"mission",dispatch)
                if ok and result=="accepted" then enemyManifestApplied=raw end
            end
        end
    end
    local save=io.open(lfs.writedir().."StasiDebug/save-now.txt","rb")
    if save then
        local line=save:read(66);save:close()
        local session,id=(line or ""):match("^(%x+)|(%x+)$")
        if session and #session==32 and #id==32 then
            local call=string.format("if StasiDebug and StasiDebug.saveNow then return StasiDebug.saveNow(%q,%q) end return 'unavailable'",session,id)
            local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
            pcall(net.dostring_in,"mission",dispatch)
        end
    end
    local f=io.open(path,"rb")
    if not f then return end
    local line=f:read(4096);f:close()
    if not line or #line>=4096 then return end
    local cargo=line:match("|(%d+:[%d:]+)\n$") or line:match("|(batch)\n$") or ""
    if cargo~="" then line=line:sub(1,-#cargo-3).."\n" end
    local session,id,action,kind,qty=line:match("^([a-f0-9]+)|([a-f0-9]+)|([a-z_]+)|([%w _/%-%.]+)|(%d+)\n$")
    qty=tonumber(qty)
    if not session or #session~=32 or #id~=32 or #kind>80 or not qty or qty<1 or qty>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier" and action~="aircraft" and action~="airfield" and action~="reload" and action~="recover" and action~="repair") then return end
    if (action=="supplier" or action=="aircraft") and qty~=1 then return end
    if cargo=="batch" and action~="aircraft" then return end
    if action=="landing_tests" and (not ({All=true,AllNormal=true,AllSilent=true,OccupiedNormal=true,OccupiedSilent=true,PairC130J=true,PairC130=true,PairIL76=true,PairC17=true})[kind] or qty~=1 or cargo~="") then return end
    if action=="airfield" and (not ({Normal=true,Silent=true,RapidOn=true,RapidOff=true,Runway04=true,Runway22=true,RunwayAuto=true,AlignOn=true,AlignOff=true})[kind] or qty~=1 or cargo~="") then return end
    if action=="reload" and ((kind~="Arrival" and kind~="Rollback") or qty~=1 or cargo~="") then return end
    if action=="recover" or action=="repair" then
        local ident=kind:match("^g?(%d+)$")
        if qty~=1 or cargo~="" or not ident or #ident>3 or tonumber(ident)<1 or tonumber(ident)>300 then return end
    end
    if id==lastId then return end
    if retryId~=id then retryId=id;attempts=0 end
    attempts=attempts+1
    local code
    if action=="recover" or action=="repair" then
        code=string.format("if StasiDebug and StasiDebug.recoverFromMap then return StasiDebug.recoverFromMap(%q,%q,%q,%q) end return 'unavailable'",session,id,kind,action)
    elseif action=="reload" then
        local source=""
        if kind=="Arrival" then
            local moduleFile=io.open(lfs.writedir().."StasiDebug/arrival-reload.txt","rb")
            if not moduleFile then return end
            local packet=moduleFile:read(16451);moduleFile:close()
            local prefix=session.."|"..id.."\n"
            if not packet or packet:sub(1,#prefix)~=prefix then return end
            source=packet:sub(#prefix+1)
            if #source==0 or #source>16384 or source:byte(1)==27 then return end
        end
        code=string.format("if StasiDebug and StasiDebug.reloadArrival then return StasiDebug.reloadArrival(%q,%q,%q,%q) end return 'unavailable'",session,id,kind,source)
    else
        code=string.format("if StasiDebug then return StasiDebug.submit(%q,%q,%q,%q,%d,%q) end return 'unavailable'",session,id,action,kind,qty,cargo)
    end
    -- The trigger environment may be separate from the mission script globals.
    -- Run exactly one path and only return a scalar across the DCS boundary.
    local dispatch="if StasiDebug then "..code.." end "..
        "if a_do_script then return a_do_script("..string.format("%q",code)..") end return 'unavailable'"
    local ok,result=pcall(net.dostring_in,"mission",dispatch)
    local allowed={queued=true,duplicate=true,limit=true,unavailable=true,invalid=true,["wrong session"]=true}
    local stage=ok and allowed[result] and result or "no reply"
    local receipt=io.open(lfs.writedir().."StasiDebug/forward.txt","wb")
    if receipt then receipt:write(session,"|",id,"|",stage);receipt:close() end
    if log then log.write("STASI_DEBUG",log.INFO,"Forward id="..id.." attempt="..attempts.." stage="..stage) end
    -- Retry only the identical session/id. The mission deduplicates before enqueue.
    if ok and (result=="queued" or result=="duplicate" or result=="limit") then
        lastId=id
        return
    end
    if log then log.write("STASI_DEBUG",log.WARNING,"Forward id="..id.." attempt="..attempts.." result="..tostring(result)) end
    if attempts>=3 or result=="wrong session" or result=="invalid" then lastId=id end
end
DCS.setUserCallbacks(callbacks)
