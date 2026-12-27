-- Stasi local debug bridge. Only forwards whitelisted data to the mission queue.
-- No browser-provided Lua or paths. One explicit local arrival-module reload.
local lfs=require("lfs")
local path=lfs.writedir().."StasiDebug/request.txt"
local lastId=nil
local groundBudgetApplied=nil
local playerBudgetApplied=nil
local enemyManifestApplied=nil
local retryId,attempts=nil,0
local lastPoll,lastPulse=-10,-10
local callbacks={}
local startupStage="loading"
local startupPoll=-10
local restoreAccepted=nil
local restoreReportAt=-10
local restoreLastResult=nil
local enemyReportAt=-10
local enemyLastResult=nil
local startupSession="none"
local gatePath=lfs.writedir().."StasiDebug/startup.state"
local reportPath=lfs.writedir().."StasiDebug/startup-report.txt"
local startupChallenge=""
local startupGeneration=0
local function resetChallenge()
    startupGeneration=startupGeneration+1
    startupChallenge=string.format("%x%x%04x%04x",os.time(),startupGeneration,math.random(0,65535),math.random(0,65535))
end
resetChallenge()
local startupMessages={
    loading="Stage 1/5: Host: enter BLUE Observer and unpause to start loading. Aircraft and command slots locked.",
    restore="Stage 2/5: Restoring campaign, fleet, territory and supply ledger. Slots locked.",
    hq="Stage 3/5: Waiting for Blue HQ airfield. Check dcs.log for HQ name, ID or coalition. Slots locked.",
    warehouse="Stage 3/5: Preparing unlimited ammunition. Slots locked.",
    budget="Stage 3/5: Waiting for Commander to confirm the weapons budget. Slots locked.",
    warehouse_error="Loading blocked: native warehouse verification failed. Host: inspect dcs.log and Commander. Slots locked.",
    enemy="Stage 4/5: Synchronising enemy campaign and native airfield ownership. Slots locked.",
    secondary="Stage 4/5: Preparing captured airbases. Slots locked.",
    slots="Stage 5/5: Verifying aircraft warehouse and clearing premature aircraft slots. Blue Observer is permitted.",
    ready="Campaign READY - slots unlocked. Select an available aircraft and spawn."
}
local function writeGate()
    local f=io.open(gatePath,"wb")
    if f then f:write(startupSession.."|"..startupStage);f:close() end
end
local function sendStage(id)
    local message="[STASI] "..startupMessages[startupStage]
    if id then return pcall(net.send_chat_to,message,id,1) end
    local ok,ids=pcall(net.get_player_list)
    if ok and type(ids)=="table" then
        local sent={}
        for _,player in pairs(ids) do
            if type(player)=="number" then
                sendStage(player);sent[player]=true
            end
        end
        if not sent[1] then sendStage(1) end
    else
        pcall(net.send_chat,message,true);sendStage(1)
    end
end
local function announce(stage,session)
    if not startupMessages[stage] then return end
    local changed=stage~=startupStage or session~=startupSession
    startupStage=stage;startupSession=session
    writeGate()
    if changed then
        if log then log.write("STASI_DEBUG",log.INFO,"Startup gate: "..session.." "..stage) end
        sendStage()
    end
end
-- A listen server may not start its model clock until a role is entered.
-- Permit only the existing non-unit Blue Observer role, not commander,
-- JTAC, dynamic aircraft or other unit slots. No fleet identity is claimed.
local function startupSlotAllowed(side,slot)
    return side==0 or slot=="" or (side==2 and type(slot)=="string" and slot:match("^observer_blue_%d+$")~=nil)
end
local forcing={}
local function eject(id)
    if forcing[id] then return false end
    local ok,side=pcall(net.get_player_info,id,"side")
    local slotOK,slot=pcall(net.get_player_info,id,"slot")
    if not ok or type(side)~="number" or not slotOK or slot==nil then
        local checked,info=pcall(net.get_player_info,id)
        if checked and type(info)=="table" then
            side=info.side;slot=info.slot
        end
    end
    if type(side)~="number" then return false end
    if startupSlotAllowed(side,slot) then return true end
    forcing[id]=true
    local success,result=pcall(net.force_player_slot,id,0,"")
    forcing[id]=nil
    if log then log.write("STASI_DEBUG",log.INFO,"Startup spectator enforcement id="..id.." result="..tostring(success and result)) end
    sendStage(id)
    -- Wait for a subsequent census to verify spectator state.
    return false
end
local function enforceSpectators()
    local ok,ids=pcall(net.get_player_list)
    if not ok or type(ids)~="table" then return false end
    local clear=true
    for _,id in pairs(ids) do
        if type(id)=="number" and not eject(id) then clear=false end
    end
    return clear
end
function callbacks.onMissionLoadBegin()
    startupStage="loading";startupSession="none";startupPoll=-10
    forcing={};resetChallenge();writeGate()
    lastPoll=-10;lastPulse=-10;lastId=nil;retryId=nil;attempts=0
    restoreAccepted=nil;restoreReportAt=-10;restoreLastResult=nil
    enemyReportAt=-10;enemyLastResult=nil
    enemyManifestApplied=nil;groundBudgetApplied=nil;playerBudgetApplied=nil
end
function callbacks.onSimulationStart()
    startupPoll=-10
    if DCS.isServer() then writeGate();sendStage();enforceSpectators() end
end
function callbacks.onSimulationStop()
    startupStage="loading";startupSession="none";writeGate()
end
function callbacks.onPlayerConnect(id)
    if DCS.isServer() then sendStage(id) end
end
function callbacks.onPlayerTryChangeSlot(id,side,slot)
    if DCS.isServer() and startupStage~="ready" and not startupSlotAllowed(side,slot) then
        sendStage(id);return false
    end
    -- nil leaves normal DCS/other hook slot restrictions intact.
end
function callbacks.onPlayerChangeSlot(id)
    if DCS.isServer() and startupStage~="ready" then eject(id) end
end
local function pollStartup(now,clear)
    if startupStage=="ready" or (now-startupPoll<2 and now>=startupPoll) then return end
    startupPoll=now
    -- Do not invoke mission Lua before DCS has started its model clock.
    -- Keep the observer exemption and hook pulse active during this period.
    if DCS.getModelTime then
        local ok,modelTime=pcall(DCS.getModelTime)
        if not ok or type(modelTime)~="number" or modelTime<=1 then
            writeGate();return
        end
    end
    local code=string.format("if StasiDebug and StasiDebug.startupReport then return StasiDebug.startupReport(%q) end return 'none|loading'",startupChallenge)
    local dispatch="if StasiDebug then "..code.." end if a_do_script then return a_do_script("..string.format("%q",code)..") end return 'none|loading'"
    local ok,report=pcall(net.dostring_in,"mission",dispatch)
    local session,stage
    if ok and type(report)=="string" then session,stage=report:match("^([a-f0-9]+)|([a-z_]+)$") end
    if not session or #session~=32 or not startupMessages[stage] then
        local f=io.open(reportPath,"rb")
        if f then
            local raw=f:read(160);f:close()
            local s,t,c=(raw or ""):match("^([a-f0-9]+)|([a-z_]+)|([a-f0-9]+)$")
            if s and #s==32 and c==startupChallenge and startupMessages[t] then session,stage=s,t end
        end
    end
    if session and #session==32 and startupMessages[stage] then
        if stage=="ready" and not clear then stage="slots" end
        announce(stage,session);return
    end
    -- A missing or invalid report must never unlock the gate.
    writeGate()
end
local function enforceUnaffordable()
    if startupStage~="ready" then return end
    local code=string.format("if StasiDebug and StasiDebug.unaffordablePlayers then return StasiDebug.unaffordablePlayers(%q) end return ''",startupSession)
    local dispatch="if StasiDebug then "..code.." end if a_do_script then return a_do_script("..string.format("%q",code)..") end return ''"
    local ok,raw=pcall(net.dostring_in,"mission",dispatch)
    if not ok or type(raw)~="string" or #raw>32768 then return end
    local denied={}
    for token in raw:gmatch("[^|]+") do
        if #token%2==0 and token:match("^[a-f0-9]+$") then
            denied[(token:gsub("..",function(h)return string.char(tonumber(h,16))end))]=true
        end
    end
    if not next(denied) then return end
    local listed,ids=pcall(net.get_player_list)
    if not listed or type(ids)~="table" then return end
    -- The mission reports display names. Never eject a different crew member
    -- or pilot when a name is ambiguous in the current Blue roster.
    local candidates={}
    for _,id in pairs(ids) do
        local checked,info=pcall(net.get_player_info,id)
        if not checked or type(info)~="table" then return end
        if info.side==2 and denied[info.name] and not startupSlotAllowed(info.side,info.slot) then
            if candidates[info.name]==nil then candidates[info.name]=id else candidates[info.name]=false end
        end
    end
    for name,id in pairs(candidates) do
        if id then
            local checked,info=pcall(net.get_player_info,id)
            if checked and type(info)=="table" and info.name==name and info.side==2 and not startupSlotAllowed(info.side,info.slot) then
                pcall(net.send_chat_to,"[STASI] Loadout exceeds faction funds. Choose a cheaper loadout.",id,1)
                pcall(net.force_player_slot,id,0,"")
            end
        end
    end
end
function callbacks.onSimulationFrame()
    if not DCS.isServer() then return end
    local now=DCS.getRealTime()
    if now-lastPoll<0.5 and now>=lastPoll then return end
    lastPoll=now
    if startupStage~="ready" then
        local clear=enforceSpectators()
        pollStartup(now,clear)
    end
    if now-lastPulse>=5 or now<lastPulse then
        lastPulse=now
        local pulse=io.open(lfs.writedir().."StasiDebug/hook.pulse","wb")
        if pulse then pulse:write("host");pulse:close() end
    end
    if DCS.getModelTime then
        local ok,modelTime=pcall(DCS.getModelTime)
        if not ok or type(modelTime)~="number" or modelTime<=1 then return end
    end
    local function reportRestore(result)
        if result~=restoreLastResult or now-restoreReportAt>=10 then
            restoreReportAt=now;restoreLastResult=result
            if log then log.write("STASI_DEBUG",log.INFO,"Restore bridge: "..result) end
        end
    end
    local resume=io.open(lfs.writedir().."StasiDebug/restore.txt","rb")
    if resume then
        local packet=resume:read(1048576);resume:close()
        if not packet or #packet>=1048576 or not packet:match("^[%w _/%-%.:;|~@!]+$") then
            reportRestore("invalid restore file")
            return
        end
        if packet~=restoreAccepted then
            local call=string.format("if StasiDebug and StasiDebug.restore then return StasiDebug.restore(%q) end return 'unavailable'",packet)
            local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
            local ok,result=pcall(net.dostring_in,"mission",dispatch)
            local stage=ok and type(result)=="string" and result or "no scalar reply"
            reportRestore(stage)
            if ok and result=="loaded" then restoreAccepted=packet
            else return end
        end
        -- A confirmed restore can synchronise the enemy manifest in this
        -- same frame; do not wait for the host log reader to remove the file.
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
    local playerBudget=io.open(lfs.writedir().."StasiDebug/player-budget.txt","rb")
    if playerBudget then
        local raw=playerBudget:read(192);playerBudget:close()
        local session,cash,debt,discount,allowance,committed,refundCommitted=(raw or ""):match("^([a-f0-9]+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)$")
        cash,debt,discount,allowance,committed,refundCommitted=tonumber(cash),tonumber(debt),tonumber(discount),tonumber(allowance),tonumber(committed),tonumber(refundCommitted)
        if raw~=playerBudgetApplied and session and #session==32 and cash and cash<1e12 and debt and debt<1e12 and allowance and allowance<=cash and committed and committed<1e12 and refundCommitted and refundCommitted<=committed and (discount==0 or (discount>=10 and discount<=20 and discount%2==0)) then
            local code=string.format("if StasiDebug and StasiDebug.playerEconomy then return StasiDebug.playerEconomy(%q,%.0f,%.0f,%d,%.0f,%.0f,%.0f) end return 'unavailable'",session,cash,debt,discount,allowance,committed,refundCommitted)
            local dispatch="if StasiDebug then "..code.." end if a_do_script then return a_do_script("..string.format("%q",code)..") end return 'unavailable'"
            local ok,result=pcall(net.dostring_in,"mission",dispatch)
            if ok and result=="accepted" then playerBudgetApplied=raw end
        end
    end
    enforceUnaffordable()
    local enemy=io.open(lfs.writedir().."StasiDebug/enemy-aircraft.txt","rb")
    if enemy then
        local raw=enemy:read(131072);enemy:close()
        if raw and #raw<131072 and raw~=enemyManifestApplied then
            local session,wire=raw:match("^([a-f0-9]+)|([%w _/%-%.:|~,]+)$")
            if session and #session==32 then
                local call=string.format("if StasiDebug and StasiDebug.enemyAircraft then return StasiDebug.enemyAircraft(%q,%q) end return 'unavailable'",session,wire)
                local dispatch="if StasiDebug then "..call.." end if a_do_script then return a_do_script("..string.format("%q",call)..") end return 'unavailable'"
                local ok,result=pcall(net.dostring_in,"mission",dispatch)
                if ok and result=="accepted" then enemyManifestApplied=raw end
                local stage=ok and type(result)=="string" and result or "no scalar reply"
                if stage~=enemyLastResult or now-enemyReportAt>=10 then
                    enemyLastResult=stage;enemyReportAt=now
                    if log then log.write("STASI_DEBUG",log.INFO,"Enemy manifest bridge: "..stage) end
                end
            end
        end
    end
    -- Ordinary orders cannot reach the mission before slot admission.
    if resume or startupStage~="ready" then return end
    -- The local desktop writes this only after persisting the matching checkpoint.
    local shutdownPath=lfs.writedir().."StasiDebug/shutdown.txt"
    local stop=io.open(shutdownPath,"rb")
    if stop then
        local session=stop:read(33);stop:close()
        if session and #session==32 and session==startupSession and DCS.exitProcess then
            if os.remove(shutdownPath) then
                pcall(DCS.exitProcess)
                return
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
    local cargo=line:match("|([PMRCWFZA][%w_:%-;]+)\n$") or line:match("|(%d+:[%d:]+)\n$") or line:match("|(batch)\n$") or ""
    if cargo~="" then line=line:sub(1,-#cargo-3).."\n" end
    local session,id,action,kind,qty=line:match("^([a-f0-9]+)|([a-f0-9]+)|([a-z_]+)|([%w _/%-%.]+)|(%d+)\n$")
    qty=tonumber(qty)
    if not session or #session~=32 or #id~=32 or #kind>80 or not qty or qty<1 or qty>10 or
        (action~="add" and action~="remove" and action~="receipt" and action~="supplier" and action~="supplies" and action~="aircraft" and action~="airfield" and action~="reload" and action~="recover" and action~="repair" and action~="place" and action~="move" and action~="relocate" and action~="capture" and action~="capture_route" and action~="fire_order" and action~="resupply" and action~="zone_edit") then return end
    if (action=="supplier" or action=="aircraft") and qty~=1 then return end
    if action=="supplies" and (qty~=1 or cargo~="" or not kind:match("^Supplies%-%d+$")) then return end
    if cargo=="batch" and action~="aircraft" then return end
    if action=="landing_tests" and (not ({All=true,AllNormal=true,AllSilent=true,OccupiedNormal=true,OccupiedSilent=true,PairC130J=true,PairC130=true,PairIL76=true,PairC17=true})[kind] or qty~=1 or cargo~="") then return end
    if action=="airfield" and (not ({Normal=true,Silent=true,RapidOn=true,RapidOff=true,Runway04=true,Runway22=true,Runway13=true,Runway31=true,RunwayAuto=true,AlignOn=true,AlignOff=true})[kind] or qty~=1 or cargo~="") then return end
    if action=="reload" and ((kind~="Arrival" and kind~="Rollback") or qty~=1 or cargo~="") then return end
    if action=="recover" or action=="repair" then
        local ident=kind:match("^g?(%d+)$")
        if qty~=1 or cargo~="" or not ident or #ident>4 or tonumber(ident)<1 or tonumber(ident)>2400 then return end
    end
    if (action=="place" or action=="move" or action=="relocate" or action=="capture" or action=="capture_route" or action=="fire_order" or action=="resupply" or action=="zone_edit") and (kind~="Map" or qty~=1 or #cargo>3000 or cargo:sub(1,1)~=(action=="place" and "P" or action=="move" and "M" or action=="relocate" and "R" or action=="capture" and "C" or action=="capture_route" and "W" or action=="resupply" and "A" or action=="zone_edit" and "Z" or "F")) then return end
    if id==lastId then return end
    if retryId~=id then retryId=id;attempts=0 end
    attempts=attempts+1
    local code
    if action=="place" or action=="move" or action=="relocate" or action=="capture" or action=="capture_route" or action=="fire_order" or action=="resupply" or action=="zone_edit" then
        code=string.format("if StasiDebug and StasiDebug.commanderGround then return StasiDebug.commanderGround(%q,%q,%q,%q) end return 'unavailable'",session,id,action,cargo)
    elseif action=="recover" or action=="repair" then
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
    local allowed={applied=true,rejected=true,queued=true,duplicate=true,limit=true,unavailable=true,invalid=true,["wrong session"]=true}
    local stage=ok and allowed[result] and result or "no reply"
    local receipt=io.open(lfs.writedir().."StasiDebug/forward.txt","wb")
    if receipt then receipt:write(session,"|",id,"|",stage);receipt:close() end
    if log then log.write("STASI_DEBUG",log.INFO,"Forward id="..id.." attempt="..attempts.." stage="..stage) end
    -- Retry only the identical session/id. The mission deduplicates before enqueue.
    if ok and (result=="applied" or result=="rejected" or result=="queued" or result=="duplicate" or result=="limit") then
        lastId=id
        return
    end
    if log then log.write("STASI_DEBUG",log.WARNING,"Forward id="..id.." attempt="..attempts.." result="..tostring(result)) end
    if attempts>=3 or result=="wrong session" or result=="invalid" then lastId=id end
end
DCS.setUserCallbacks(callbacks)

